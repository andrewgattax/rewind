# 00 — Overview

- **Stato:** approvata
- **Fonte:** [`PROJECT_BRIEF.md`](../../PROJECT_BRIEF.md) §1, §2, §15
- **Decisioni:** [0001](../decisions/0001-decisioni-iniziali-brief.md), [0002](../decisions/0002-funzioni-social-fuori-v1.md), [0003](../decisions/0003-nome-progetto-rewind.md), [0004](../decisions/0004-scope-v1-solo-windows.md), [0005](../decisions/0005-scala-server-pochi-utenti.md), [0006](../decisions/0006-tracce-audio-separate-opzionali.md)

## 1. Scopo

**Rewind** è un'alternativa self-hosted a Medal.tv e NVIDIA ShadowPlay per registrare clip dei giochi:

- tiene sempre in memoria gli ultimi secondi dello schermo e, alla pressione di una hotkey, li salva come clip;
- non richiede abbonamenti né servizi cloud di terzi: le clip restano sul PC e, se l'utente lo vuole, sul suo NAS;
- pesa sulle prestazioni del gioco quanto ShadowPlay, grazie a cattura ed encoding interamente su GPU;
- non tocca in alcun modo i processi di gioco, così da non disturbare gli anti-cheat.

Questa spec fissa la visione, il vocabolario comune, cosa entra nella v1 e cosa no. I dettagli di ogni componente stanno nelle spec successive (indice in [`README.md`](README.md)).

## 2. Componenti

| Componente | Cos'è | Dove gira | Spec |
|---|---|---|---|
| **Rewind Desktop** | App Tauri 2: interfaccia, tray, libreria locale, sync, rilevamento del gioco | PC dell'utente | 05 |
| **Rewind Recorder** | Processo che cattura schermo e audio, codifica e tiene il replay buffer | PC dell'utente, accanto al gioco | 02, 03 |
| **Rewind Server** | Binario Go in un container Docker: account, upload, archivio, elaborazione, API | NAS | 07, 08, 10 |
| **Rewind Web** | Web app SvelteKit statica servita dal server | Browser | 11 |

Rewind Desktop e Rewind Recorder sono installati insieme da un unico installer. Il rapporto tra i due (processi separati o un solo processo) è deciso nella spec 01 (Q1).

## 3. Scenari d'uso principali

1. **Salvare un momento.** L'utente gioca con Rewind attivo. Succede qualcosa di interessante, preme la hotkey: entro pochi istanti sente un suono di conferma e la clip con gli ultimi N secondi è salvata su disco, già taggata con il gioco giusto.
2. **Rivedere e sistemare.** Più tardi apre la libreria, guarda la clip, la rinomina, la taglia, la segna come preferita. Se ha attivato le tracce separate, può ascoltare gioco e microfono ciascuno con il proprio volume.
3. **Archiviare sul NAS.** La clip viene caricata sul server, automaticamente o su richiesta. L'upload riprende da dove si era interrotto se la rete cade.
4. **Condividere.** L'utente rende pubblica la clip e incolla il link su Discord: l'embed si riproduce direttamente nella chat, con l'audio di gioco e microfono insieme.
5. **Ritrovare altrove.** Da un browser, o dall'app su un altro PC, l'utente vede le sue clip sul server e le scarica. Può sfogliare i profili degli altri utenti della stessa istanza e guardarne le clip pubbliche.

## 4. Glossario

| Termine | Significato |
|---|---|
| **Clip** | Video MP4 salvato dall'utente, con una traccia video e una traccia audio (due se sono attive le tracce separate), più i suoi metadati (titolo, gioco, tag, preferita, trim, visibilità). |
| **Replay buffer** | Memoria circolare nel recorder con gli ultimi N secondi di video e audio già codificati. Salvare una clip significa scriverne una porzione su file senza ricodificare. |
| **GOP / keyframe** | Gruppo di frame che inizia con un fotogramma indipendente (keyframe). Una clip può iniziare solo su un keyframe; GOP corti (1–2 s) rendono il punto di inizio preciso. |
| **Encoder hardware** | Blocco dedicato della GPU che comprime il video (NVENC su NVIDIA, AMF su AMD, QSV su Intel, VAAPI su Linux, VideoToolbox su macOS). |
| **Zero-copy** | I frame restano in memoria GPU dalla cattura all'encoder, senza mai essere copiati nella RAM della CPU. |
| **Sorgente di sistema (loopback)** | Ciò che il PC riproduce sul dispositivo di uscita scelto (gioco, chat vocale, ecc.). |
| **Sorgente microfono** | Il microfono scelto, con guadagno e noise gate. |
| **Traccia unica** | Modalità audio di default: il recorder mixa le due sorgenti in una sola traccia, riproducibile ovunque. |
| **Tracce separate** | Modalità audio opzionale, disattivata di default: traccia 1 con la sorgente di sistema, traccia 2 con il microfono, per regolarle o isolarle dopo (ADR 0006). |
| **Noise gate** | Filtro che silenzia il microfono finché il livello resta sotto una soglia. |
| **Versione share** | Solo per le clip con tracce separate: copia generata dal server con le due tracce mixate in una, perché i browser riproducono solo la prima traccia. Usata da web app, embed e download semplice. Le clip a traccia unica non ne hanno bisogno. |
| **Originale** | Il file caricato dall'app, così come è stato registrato. |
| **Gioco rilevato** | Il gioco associato automaticamente a una clip: l'applicazione di gioco rimasta più a lungo in primo piano nell'intervallo salvato. "Desktop" se nell'intervallo non c'era alcun gioco. |
| **Timeline del primo piano** | Registro, tenuto dal recorder, dei cambi di applicazione in primo piano; serve a stabilire il gioco rilevato. |
| **Regola di rilevamento** | Associazione tra caratteristiche di un processo (eseguibile, percorso, titolo o classe della finestra, riga di comando) e un gioco. Può essere curata (distribuita con l'app) o dell'utente (creata correggendo una clip). |
| **Libreria locale** | L'elenco delle clip sul PC, con i metadati in un database SQLite locale. Funziona anche senza server. |
| **Sync** | Allineamento tra libreria locale e server: upload, download e metadati. |
| **Stato di sync** | `local_only`, `uploading`, `synced`, `remote_only` (spec 09). |
| **Istanza** | Un deploy di Rewind Server, con i suoi utenti e le sue clip. |
| **Utente / admin** | Chi ha un account su un'istanza; l'admin gestisce registrazioni e impostazioni dell'istanza (spec 07). |
| **Dispositivo** | Un'installazione di Rewind Desktop collegata a un account, con un proprio token revocabile. |
| **Visibilità** | Chi può vedere una clip sul server: privata o pubblica, eventuali altri livelli decisi in spec 07 (Q3). |
| **Link di share** | URL di una pagina che mostra una singola clip, con meta Open Graph per l'embed. |

## 5. Requisiti funzionali della v1

La v1 corrisponde alle fasi 1–6 della roadmap, con l'app desktop **solo su Windows** (ADR 0004).

| Area | In v1 | Spec |
|---|---|---|
| Cattura | Intero monitor scelto, WGC con fallback DXGI Desktop Duplication | 02 |
| Video | H.264 con encoder hardware NVENC, AMF o QSV; risoluzione, FPS e bitrate configurabili, downscale su GPU | 02 |
| Replay buffer | Durata configurabile, salvataggio su hotkey senza ricodifica | 02 |
| Audio | Sorgenti di sistema e microfono con guadagni e noise gate; traccia unica mixata di default, tracce separate come opzione | 03 |
| Feedback | Suono e/o notifica di sistema al salvataggio, mai overlay in-game | 02 |
| Rilevamento del gioco | Timeline del primo piano, regole curate e utente, manifest Steam/Epic/GOG, correzione con un clic | 04 |
| App desktop | Tray, impostazioni, libreria con player, preferite, rinomina, tag, trim, filtri, eliminazione | 05 |
| Account | Registrazione, login, token di dispositivo, visibilità, link di share | 07 |
| Server | API, upload tus, archivio su volume del NAS, versione share, thumbnail, streaming Range | 08, 10 |
| Sync | Upload automatico o manuale, metadati bidirezionali, download, coda offline | 09 |
| Social | Elenco utenti e profili con le clip pubbliche, in app e web | 05, 11 |
| Web app | Login, le mie clip, download, utenti e profili, pagina di share con embed Discord | 11 |
| Distribuzione | Installer Windows unico con FFmpeg incluso; server come singolo container Docker | 13 |

## 6. Requisiti non funzionali

Principi validi per tutte le spec; i valori numerici si fissano nelle spec indicate.

- **Prestazioni.** Impatto sugli FPS paragonabile a ShadowPlay, misurato con PresentMon o CapFrameX (metodo e soglie in spec 14). Nessuna copia di frame su CPU nel percorso caldo. RAM del buffer proporzionale a bitrate × durata, mostrata nelle impostazioni (spec 02).
- **Anti-cheat.** Nessuna injection, nessun hook grafico o di tastiera low-level, nessun driver, nessuna lettura della memoria di altri processi, al massimo `PROCESS_QUERY_LIMITED_INFORMATION` sui giochi (brief §8, spec 12).
- **Local-first.** Registrazione e libreria funzionano senza server e senza rete; le operazioni verso il server vanno in coda.
- **Privacy.** Nessuna telemetria e nessun servizio cloud di terzi necessario al funzionamento. Le eventuali chiamate esterne opzionali (ad esempio le copertine dei giochi, Q10) sono elencate e disattivabili (spec 04).
- **Un solo installer** per l'app desktop, con tutte le dipendenze incluse (spec 13).
- **Self-hosting semplice.** Il server è un singolo container, configurato con variabili d'ambiente, dimensionato per 1–10 utenti su un NAS (ADR 0005).
- **Sicurezza.** Il server può essere esposto su Internet: autenticazione robusta e hardening non dipendono dal numero di utenti (spec 07, 12).
- **Licenze.** Nessuna dipendenza GPL distribuita con l'app (FFmpeg compilato in configurazione LGPL), per lasciare libera la scelta della licenza del progetto (spec 13).
- **Portabilità.** Codice di piattaforma isolato dietro trait e `#[cfg(target_os)]`, così che il resto del workspace compili e si testi su Windows, Linux e macOS anche se la v1 è solo Windows.

## 7. Interfacce / API

Non applicabile a questa spec: le interfacce sono definite in 01 (IPC), 08 (API REST e tus) e 11 (pagina di share).

## 8. Modello dati

Non applicabile a questa spec: vedi 06.

## 9. Casi limite ed errori

Non applicabile a livello di visione; ogni spec tratta i propri. Principio generale: un errore del recorder, del sync o del server non deve mai far perdere una clip già salvata in locale.

## 10. Criteri di accettazione della v1

La v1 è completa quando, su un PC Windows con GPU NVIDIA, AMD o Intel e un'istanza del server su NAS:

1. con il recorder attivo, l'impatto sugli FPS rientra nelle soglie della spec 14 rispetto a ShadowPlay, sugli stessi giochi;
2. premendo la hotkey durante un gioco, la clip è su disco entro il tempo fissato in spec 02, con video, audio nella modalità impostata (una traccia mixata o due separate) e il gioco corretto;
3. l'intero flusso degli scenari 1–5 del §3 funziona senza interventi manuali sui file;
4. disattivando la rete, registrazione e libreria continuano a funzionare e le operazioni in sospeso si completano al ritorno della rete;
5. un link di share pubblico incollato su Discord mostra un embed riproducibile con l'audio di gioco e microfono insieme, in entrambe le modalità audio;
6. nessun anti-cheat tra quelli testati in spec 14 segnala o blocca Rewind;
7. il server parte con un solo `docker compose up` e una manciata di variabili d'ambiente.

## 11. Fuori scope

**Fuori dalla v1, previsti in seguito:**
- app desktop su Linux (v1.1) e macOS (v1.2) (ADR 0004);
- codec AV1, registrazione HDR a 10 bit, auto-clip da API ufficiali dei giochi, regole di rilevamento condivise tra utenti (roadmap fase 9; Q7 e Q11 decidono cosa ne entra in v1);
- commenti, like e follow (ADR 0002).

**Fuori scope del progetto:**
- streaming dal vivo e registrazione continua di lunghe sessioni: Rewind salva clip dal replay buffer;
- editing video oltre al trim (transizioni, testi, montaggio di più clip);
- cattura della singola finestra (D2);
- overlay in-game di qualsiasi tipo;
- servizio cloud gestito o istanze multi-tenant: ogni istanza è self-hosted;
- upload dal browser, trim e impostazioni del recorder nella web app (brief §11);
- codec HEVC (D8).
