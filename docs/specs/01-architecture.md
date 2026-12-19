# 01 — Architecture

- **Stato:** approvata
- **Fonte:** [`PROJECT_BRIEF.md`](../../PROJECT_BRIEF.md) §4, §6, §14
- **Decisioni:** [0007](../decisions/0007-recorder-processo-separato.md), [0008](../decisions/0008-ciclo-di-vita-recorder.md), [0009](../decisions/0009-app-unico-scrittore-libreria.md), [0010](../decisions/0010-risoluzione-gioco-nell-app.md), [0011](../decisions/0011-ipc-su-stdio-ndjson.md)
- **Verifiche:** Tauri 2.13 (sorgenti di `tauri`, `tauri-plugin-shell` 2.6 e della documentazione ufficiale, dicembre 2026)

## 1. Scopo

Definire i processi che compongono Rewind sul PC dell'utente, cosa fa ciascuno, come comunicano, come nascono e muoiono, dove tengono i dati e come producono log e diagnostica. Descrive anche i flussi principali da un capo all'altro, rimandando alle spec di area per i dettagli.

Il server e la web app compaiono qui solo come destinazione del sync: la loro architettura interna sta nelle spec 08, 10 e 11.

## 2. Vista d'insieme

```
┌────────────────────────────── PC dell'utente ──────────────────────────────┐
│                                                                            │
│  Processo rewind.exe (Tauri 2)                     Processo                │
│  ┌──────────────────────────────┐                  rewind-recorder.exe     │
│  │ Webview (UI Svelte)          │  facoltativa     ┌────────────────────┐  │
│  │  libreria, player, impost.   │                  │ cattura video      │  │
│  └──────────┬───────────────────┘                  │ cattura audio      │  │
│             │ comandi ed eventi Tauri              │ encoder            │  │
│  ┌──────────▼───────────────────┐  stdin / stdout  │ replay buffer      │  │
│  │ App core (Rust)              │◀──── NDJSON ────▶│ salvataggio (mux)  │  │
│  │  supervisore del recorder    │                  │ hotkey             │  │
│  │  impostazioni                │                  │ campionamento      │  │
│  │  libreria (SQLite) + import  │                  │  primo piano       │  │
│  │  risoluzione del gioco       │                  └─────────┬──────────┘  │
│  │  sync + client API           │                            │ scrive      │
│  │  tray, notifiche, autostart  │◀── legge e importa ──── cartella clip    │
│  └──────────┬───────────────────┘                     (.mp4 + .json)       │
└─────────────┼──────────────────────────────────────────────────────────────┘
              │ HTTPS (API REST + tus)
              ▼
        Rewind Server (NAS)
```

## 3. Processi e responsabilità

### 3.1 App: `rewind` (processo Tauri)

Un solo processo per utente (plugin `single-instance`: un secondo avvio porta in primo piano la finestra dell'istanza già attiva e termina). Contiene:

| Modulo | Responsabilità |
|---|---|
| **Supervisore** | Avvia il recorder, gli invia la configurazione, lo controlla (ping), lo riavvia se cade, lo chiude all'uscita (ADR 0008). Unico punto che parla con il recorder. |
| **Impostazioni** | Unica fonte di verità della configurazione: la legge, la valida, la salva su file e la invia al recorder. Il recorder non legge file di configurazione. |
| **Libreria** | Unico processo che scrive nel database SQLite locale (ADR 0009). Importa le clip salvate dal recorder, gestisce metadati, trim, eliminazioni. |
| **Risoluzione del gioco** | Trasforma la timeline grezza della clip nel gioco, con regole utente, regole curate, manifest dei launcher e le altre fonti della spec 04 (ADR 0010). Usa il crate `game-detect`. |
| **Sync e client API** | Upload tus, download, sync dei metadati, coda offline (spec 09); autenticazione verso il server (spec 07). |
| **Integrazione col sistema** | Icona nella tray con il suo menu, notifiche, suono di conferma, avvio automatico al login. |
| **Ponte verso la UI** | Comandi Tauri (`invoke`) ed eventi verso la webview. |

La **webview** è facoltativa: esiste solo mentre la finestra è aperta. Chiudere la finestra la distrugge (`WebviewWindow::destroy`) per liberare memoria; il processo resta vivo grazie a `RunEvent::ExitRequested` con `prevent_exit()`, e la finestra si ricrea dal menu della tray. Tutto lo stato vive nell'app core, mai nella webview.

### 3.2 Recorder: `rewind-recorder` (sidecar)

Processo separato (ADR 0007), distribuito nello stesso installer come binario esterno di Tauri (`bundle.externalBin`), che a installazione avvenuta sta nella stessa cartella dell'eseguibile dell'app. Contiene:

| Modulo | Responsabilità | Spec |
|---|---|---|
| Cattura video, conversione colore, encoder | Pipeline GPU dal monitor ai pacchetti H.264 | 02 |
| Cattura audio, mix, encoder audio | Sorgenti di sistema e microfono, traccia unica o tracce separate | 03 |
| Replay buffer | Pacchetti codificati degli ultimi N secondi, indicizzati per keyframe | 02 |
| Salvataggio | Mux MP4 di una porzione del buffer e scrittura dei metadati grezzi | 02 |
| Hotkey globali | Registrazione della hotkey di salvataggio con le API di sistema | 02 |
| Campionamento del primo piano | Timeline grezza delle app in primo piano e dei processi attivi, allineata al buffer | 04 |
| Enumerazione | Monitor, dispositivi audio, encoder disponibili, da mostrare nelle impostazioni | 02, 03 |
| Endpoint IPC | Comandi, risposte ed eventi verso l'app | §5 |

Il recorder **non** conosce database, server, account, regole dei giochi né file di configurazione: riceve tutto ciò che gli serve dall'app tramite IPC e restituisce file ed eventi. Questo lo rende piccolo, testabile da riga di comando e indipendente dalle evoluzioni del resto dell'app.

La hotkey sta nel recorder perché è lui a eseguire il salvataggio: la pressione non attraversa l'IPC e non dipende dalla reattività dell'app. Il salvataggio richiesto dal menu della tray invece passa dall'app come comando IPC.

### 3.3 Crate del workspace

Struttura del brief (§14), con le dipendenze che questa spec fissa:

| Crate | Usato da | Contenuto |
|---|---|---|
| `recorder-core` | recorder | Trait di piattaforma, replay buffer, mux, timeline, tipi comuni. Nessuna dipendenza da API di sistema. |
| `recorder-windows`, `recorder-linux`, `recorder-macos` | recorder | Implementazioni dei trait, ciascuna compilata solo sul proprio OS (`#[cfg(target_os)]`). |
| `recorder` | — | Binario `rewind-recorder`: main, endpoint IPC, assemblaggio della pipeline. |
| `ipc` | app e recorder | Tipi dei messaggi, codifica, versione del protocollo (§5). Nessuna dipendenza da Tauri. |
| `game-detect` | app e recorder | Modulo `probe` (campionamento del primo piano, usato dal recorder) e modulo `resolve` (regole e fonti, usato dall'app). |
| `apps/desktop/src-tauri` | — | Binario `rewind`: app core e integrazione Tauri. |

Regola: `recorder-core`, `ipc` e la parte `resolve` di `game-detect` compilano e si testano su qualsiasi OS, cloud compreso.

## 4. Ciclo di vita

### 4.1 Stati del recorder visti dall'app

```
 (assente) ──spawn──▶ Avvio ──handshake ok──▶ Pronto ──start──▶ Registra ◀─┐
     ▲                  │                       ▲                │  │      │ ripresa
     │                  │ errore                │ stop            │  ▼      │
     │                  ▼                       └─────────────────┘ Degradato
     └──── riavvio ◀── Caduto ◀───────── uscita inattesa / ping scaduto
```

| Stato | Significato | Icona della tray |
|---|---|---|
| Avvio | Processo lanciato, handshake in corso | in avvio |
| Pronto | Configurato, non sta catturando (ad esempio in attesa di un gioco, se la Q8 lo prevede) | in pausa |
| Registra | Il buffer si sta riempiendo; la hotkey salva | attivo |
| Degradato | Sta registrando ma con un problema segnalato (cattura persa e in ripristino, frame neri prolungati, dispositivo audio scomparso) | avviso |
| Caduto | Il processo è uscito o non risponde | errore |

### 4.2 Avvio

1. Il sistema avvia `rewind` al login (plugin `autostart`, chiave `Run` del registro su Windows) con l'argomento `--background`: niente finestra, solo la tray. Un avvio manuale apre anche la finestra.
2. L'app apre il database, esegue le migrazioni, avvia l'importazione delle clip non ancora note (§6.3).
3. Il supervisore lancia il recorder (§4.4) e completa l'handshake (§5.3).
4. Invia la configurazione con `configure` e, secondo la politica decisa con la Q8 (spec 02), `start`.

### 4.3 Uscita

- **"Esci" dal menu della tray:** l'app invia `shutdown`; il recorder completa l'eventuale salvataggio in corso, rilascia le risorse ed esce. Se non esce entro 10 s, l'app lo termina. Poi l'app esce.
- **Chiusura della finestra:** non è un'uscita. La webview viene distrutta, app e recorder continuano.
- **Logout o spegnimento del sistema:** come "Esci", nei tempi concessi dal sistema operativo.

### 4.4 Lancio del recorder e legame con l'app

- L'app lancia il recorder dal proprio codice Rust con `tokio::process::Command`, risolvendo il percorso accanto al proprio eseguibile (lo stesso criterio del plugin shell), con stdin e stdout come canale IPC e stderr catturato nei log. Non serve esporre il sidecar alla webview né usare il plugin shell.
- Argomenti: versione del protocollo attesa e cartella dei log. Nient'altro: tutta la configurazione passa via IPC.
- **Il recorder vive solo finché vive l'app** (ADR 0008):
  - su Windows l'app crea un Job Object con `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` e vi assegna il recorder. Se l'app muore per qualsiasi motivo, il sistema chiude l'handle e termina il recorder. Il Job Object del plugin shell non imposta questo flag, ed è un altro motivo per lanciare il processo direttamente;
  - su tutti gli OS, il recorder esce da solo quando legge EOF su stdin;
  - su Linux, in aggiunta, `PR_SET_PDEATHSIG` (v1.1).
- Il recorder viene lanciato senza finestra di console (`CREATE_NO_WINDOW`).

### 4.5 Guasti e riavvio

| Evento | Rilevamento | Reazione |
|---|---|---|
| Il recorder esce in modo inatteso | Fine del processo / EOF su stdout | Stato Caduto, log con codice d'uscita e coda di stderr, riavvio con backoff |
| Il recorder non risponde | Nessuna risposta a `ping` entro 5 s (ping ogni 5 s) | Terminazione forzata, poi come sopra |
| Handshake fallito o versioni del protocollo diverse | Risposta di `hello` | Nessun riavvio: errore persistente, installazione da riparare |
| Errore nel flusso IPC (riga non valida, messaggio sconosciuto) | Decodifica | Il messaggio viene scartato e registrato; dopo 3 errori consecutivi il recorder viene riavviato |
| L'app muore | — | Il recorder viene terminato dal Job Object o esce su EOF |

**Backoff del riavvio:** 1, 2, 4, 8, 16, 30 s. Dopo 5 cadute in 10 minuti il supervisore smette di riprovare: tray in errore, notifica una sola volta, voce "Riavvia il recorder" nel menu.

Un riavvio perde il contenuto del buffer in RAM. Le clip già salvate su disco non sono mai coinvolte.

## 5. Protocollo IPC app ↔ recorder

### 5.1 Trasporto e formato

(ADR 0011)

- **Trasporto:** stdin del recorder (app → recorder) e stdout del recorder (recorder → app). Sono pipe anonime create dal sistema al lancio: private ai due processi, senza nomi da proteggere, identiche su tutti gli OS, e la loro chiusura segnala la morte dell'altro capo.
- **Formato:** NDJSON, un oggetto JSON UTF-8 per riga terminata da `\n`. Messaggi a bassa frequenza e piccoli: la leggibilità nei log conta più dell'efficienza.
- **Disciplina di stdout:** nel recorder stdout è riservato al protocollo. Log, panic e messaggi di librerie native (FFmpeg compreso, tramite callback di `av_log`) vanno su file o su stderr. Una riga che non si decodifica è un errore di protocollo (§4.5).
- **Dimensione massima** di una riga: 1 MiB.
- **Scrittura non bloccante:** nel recorder un thread dedicato scrive su stdout da una coda limitata. Se l'app non legge (bloccata o sospesa) e la pipe si riempie, gli eventi periodici (`levels`, `stats`) vengono scartati, gli altri attendono in coda. Cattura, encoding e salvataggio non attendono mai l'IPC.

### 5.2 Tipi di messaggio

Tre tipi, distinti dal campo `type`:

```json
{"type":"request","id":42,"method":"save_clip","params":{"seconds":30}}
{"type":"response","id":42,"result":{"clip_id":"01JF..."}}
{"type":"response","id":43,"error":{"code":"buffer_empty","message":"..."}}
{"type":"event","event":"clip_saved","data":{"clip_id":"01JF...","video_path":"...","meta_path":"..."}}
```

- Le richieste partono solo dall'app. `id` è crescente e unico per connessione.
- Ogni richiesta riceve esattamente una risposta, con `result` o con `error` (`code` stabile e leggibile da macchina, `message` per i log).
- Gli eventi partono solo dal recorder e non hanno risposta.
- Timeout di default delle richieste: 5 s, esteso per le richieste che lo dichiarano (ad esempio `start` e `shutdown`).
- Campi sconosciuti vengono ignorati; metodi o eventi sconosciuti producono l'errore `unknown_method` o vengono registrati e scartati.

### 5.3 Handshake e versioni

Primo scambio obbligatorio, prima di qualsiasi altra richiesta:

- `hello` (app → recorder): `protocol_version`, `app_version`.
- Risposta: `protocol_version`, `recorder_version`, `os`, `capabilities` (ad esempio codec ed encoder disponibili, tracce separate supportate).

App e recorder sono distribuiti insieme, quindi la versione del protocollo deve coincidere esattamente. Una differenza indica un'installazione danneggiata e porta all'errore persistente di §4.5.

### 5.4 Metodi (app → recorder)

| Metodo | Effetto | Spec di dettaglio |
|---|---|---|
| `hello` | Handshake | §5.3 |
| `ping` | Verifica che il recorder sia vivo e reattivo | §4.5 |
| `enumerate` | Monitor, dispositivi audio di uscita e di ingresso, encoder disponibili | 02, 03 |
| `configure` | Invia la configurazione completa. Il recorder applica a caldo ciò che può e ricrea la pipeline per il resto, dichiarandolo nella risposta | 02, 03 |
| `start` / `stop` | Avvia o ferma cattura e buffer | 02 |
| `save_clip` | Salva gli ultimi N secondi (default dalla configurazione) | 02 |
| `subscribe_levels` / `unsubscribe_levels` | Attiva o ferma l'evento dei livelli audio, usato solo dalla schermata delle impostazioni | 03 |
| `status` | Stato corrente e statistiche (§5.5) | 02 |
| `shutdown` | Uscita ordinata (§4.3) | — |

### 5.5 Eventi (recorder → app)

| Evento | Quando |
|---|---|
| `state_changed` | Cambio di stato (Pronto, Registra, Degradato), con motivo |
| `clip_saved` | Clip scritta e completa su disco: identificativo, percorsi del video e del file di metadati, durata |
| `clip_save_failed` | Salvataggio fallito, con codice (`buffer_empty`, `disk_full`, `io_error`, …) |
| `warning` | Problema non fatale: cattura persa e in ripristino, frame neri prolungati, dispositivo audio scomparso, hotkey non registrabile |
| `devices_changed` | Monitor o dispositivi audio collegati o scollegati |
| `levels` | Livelli audio delle sorgenti, circa 10 volte al secondo, solo se sottoscritto |
| `stats` | Ogni 5 s: durata e RAM occupata dal buffer, FPS catturati e codificati, frame persi |

Lo schema esatto di parametri ed eventi è definito nel crate `ipc` come tipi Rust con `serde`, che sono la fonte di verità. Le spec 02, 03 e 04 ne fissano il contenuto.

## 6. Dati sul disco

### 6.1 Posizioni

Su Windows, con le cartelle risolte da Tauri a partire dall'identificatore dell'app (fissato in spec 13):

| Cosa | Dove (Windows) | Chi scrive |
|---|---|---|
| Impostazioni | `app_config_dir` (sotto `%APPDATA%`), `settings.json` | app |
| Database della libreria | `app_data_dir` (sotto `%APPDATA%`), `library.db` | app |
| Credenziali del server | Archivio credenziali del sistema (Windows Credential Manager) | app |
| Log | `app_log_dir`: `app.log`, `recorder.log` | app e recorder, ciascuno il proprio |
| Clip | Default: `Rewind` nella cartella Video dell'utente (`FOLDERID_Videos`, ad esempio `C:\Users\<utente>\Videos\Rewind`), modificabile nelle impostazioni (spec 02 §9) | recorder (nuove clip), app (trim, download, eliminazioni) |

Linux (v1.1) e macOS (v1.2) seguono le cartelle standard dei rispettivi sistemi (XDG e `~/Library`), con le clip in `$XDG_VIDEOS_DIR/Rewind` e `~/Movies/Rewind`.

Token e password non vanno mai in `settings.json` né nei log.

### 6.2 Contratto tra recorder e app sulle clip

Per ogni clip il recorder scrive nella cartella delle clip:

1. il video come file temporaneo `<nome>.mp4.part`;
2. il file di metadati grezzi `<nome>.json`: identificativo della clip, ora di inizio e di fine, modalità audio, codec, risoluzione, FPS, timeline del primo piano e dei processi nell'intervallo (spec 04);
3. al termine, la rinomina atomica di `<nome>.mp4.part` in `<nome>.mp4`;
4. l'evento `clip_saved`.

Una clip esiste per l'app solo quando esiste il `.mp4` definitivo. Il file `.json` contiene solo fatti della registrazione e non viene mai modificato dopo la scrittura: i metadati modificabili (titolo, preferita, tag, gioco corretto, trim) vivono solo nel database. Il `.json` resta accanto al video, così la libreria si può ricostruire se il database va perso. Nome dei file, identificativo e formato del `.json` sono definiti in spec 02 e 06.

### 6.3 Importazione

L'app importa una clip quando riceve `clip_saved` e, all'avvio, per ogni `.mp4` nella cartella delle clip che non è nel database. All'avvio elimina i `.part` rimasti da salvataggi interrotti. Una clip senza `.json` (copiata a mano, o `.json` perso) viene importata con i dati ricavabili dal file e il gioco "Sconosciuto".

## 7. Flussi principali

### 7.1 Salvataggio di una clip

1. L'utente preme la hotkey. Il thread delle hotkey del recorder la riceve e chiede il salvataggio, senza passare dall'app.
2. Il recorder prende un'istantanea del buffer dall'ultimo keyframe utile, più la porzione corrispondente della timeline del primo piano, e la passa a un thread di salvataggio. La cattura non si ferma.
3. Il thread di salvataggio scrive `.mp4.part` e `.json`, rinomina il video ed emette `clip_saved`.
4. L'app importa la clip, risolve il gioco, la inserisce nel database, riproduce il suono e/o mostra la notifica "Clip salvata" (spec 02, 05).
5. Se il sync automatico lo prevede, la clip entra nella coda di upload (spec 09).

Se l'app è lenta o bloccata, i passi 1–3 si completano comunque e la clip sarà importata appena possibile. Se il salvataggio fallisce, il recorder emette `clip_save_failed` e l'app avvisa l'utente.

### 7.2 Modifica delle impostazioni

1. La UI invia le nuove impostazioni all'app core, che le valida e le salva.
2. Se riguardano il recorder, l'app invia `configure` con la configurazione completa.
3. La risposta indica cosa è stato applicato a caldo e cosa ha richiesto di ricreare la pipeline. Ricrearla svuota il buffer, e la UI lo dichiara prima di salvare. Quali impostazioni rientrano in quale gruppo è definito in spec 02 e 03.

### 7.3 Correzione del gioco

L'utente cambia il gioco di una clip dalla libreria. L'app crea una regola utente a partire dai dati grezzi del `.json` della clip (spec 04) e può riapplicarla alle altre clip con lo stesso eseguibile. Il recorder non è coinvolto.

### 7.4 Sync

Avviene interamente tra app core e server, senza coinvolgere il recorder (spec 09). Se la spec 09 prevede la pausa degli upload durante il gioco, l'app la decide in base allo stato del rilevamento, non al recorder.

## 8. Log e diagnostica

- **Libreria di log:** `tracing` in entrambi i processi, con scrittura su file in `app_log_dir` (`tracing-appender`), un file per processo, rotazione giornaliera e conservazione degli ultimi 7 giorni.
- **Livelli:** `info` di default, `debug` attivabile dalle impostazioni senza riavvio (l'app lo propaga al recorder con `configure`).
- **Il recorder scrive il proprio file di log**, così i log restano disponibili anche quando l'IPC è guasto. Lo stderr del recorder, catturato dall'app, finisce nel log dell'app per gli errori di avvio precoci.
- **Panic:** in entrambi i processi un panic hook registra messaggio e backtrace nel log prima di uscire.
- **Crash nativi del recorder** (driver, FFmpeg): il meccanismo di minidump (ad esempio un crash handler fuori processo, oppure Windows Error Reporting configurato dall'installer) si sceglie in spec 13. Requisito: un crash del recorder lascia un dump locale con nome e ora collegati al log.
- **Esporta diagnostica:** un comando nelle impostazioni crea un archivio zip con log, impostazioni (senza credenziali), informazioni di sistema (versione di Windows, GPU, versioni dei driver, encoder disponibili, monitor), ultime statistiche del recorder ed eventuali dump. Nessun video e nessun invio automatico: l'utente decide cosa farne.
- **Nessuna telemetria.**

## 9. Requisiti non funzionali

- **Isolamento:** un crash del recorder non chiude l'app né corrompe la libreria; un crash dell'app non lascia processi orfani né file incompleti scambiati per clip.
- **Il canale IPC non è nel percorso caldo:** nessun frame, campione audio o pacchetto codificato lo attraversa. Gli eventi periodici non superano circa 20 messaggi al secondo.
- **Latenza:** dalla pressione della hotkey all'inizio del salvataggio meno di 50 ms; il tempo totale di salvataggio è fissato in spec 02.
- **Riavvio:** dal crash del recorder al nuovo stato Registra meno di 5 s, al netto del backoff.
- **Risorse dell'app con la finestra chiusa** (obiettivi da verificare in spec 14): meno di 100 MB di RAM e CPU media sotto l'1 %.
- **Privacy:** i titoli delle finestre raccolti dalla timeline possono contenere informazioni personali (ad esempio i titoli delle pagine del browser). Restano nei file `.json` locali, non compaiono nei log a livello `info` e non vengono mai inviati al server: al server va solo il gioco risolto.
- **Sicurezza:** il canale IPC non è raggiungibile da altri processi. Il recorder rispetta i vincoli anti-cheat (brief §8, spec 12) indipendentemente da ciò che riceve via IPC.
- **Portabilità:** il protocollo IPC, il supervisore e l'importazione non contengono codice specifico di Windows, salvo il Job Object, isolato dietro `#[cfg(windows)]`.

## 10. Casi limite ed errori

- **Disco pieno durante un salvataggio:** il `.part` viene eliminato, il recorder emette `clip_save_failed` con `disk_full`, l'app avvisa l'utente. La registrazione continua.
- **Cartella delle clip non disponibile** (disco esterno scollegato, percorso cancellato): `configure` fallisce con un errore esplicito; il recorder resta in stato Pronto e l'app chiede all'utente di scegliere una cartella.
- **Due salvataggi ravvicinati** (hotkey premuta due volte): ogni richiesta produce la propria clip; le richieste si accodano nel thread di salvataggio senza bloccare la cattura. Un limite di frequenza, se serve, si fissa in spec 02.
- **`shutdown` durante un salvataggio:** il recorder completa il salvataggio prima di uscire, entro il limite di 10 s.
- **Clip comparsa nella cartella senza evento** (app bloccata, o recorder caduto subito dopo la rinomina): importata dalla scansione all'avvio o dalla successiva.
- **File rimossi a mano dalla cartella delle clip:** l'app segna la clip come mancante in libreria (spec 05), senza cancellare i metadati.
- **Hotkey già usata da un altro programma:** il recorder emette `warning` con codice `hotkey_unavailable`; l'app chiede all'utente un'altra combinazione. Il salvataggio dal menu della tray resta disponibile.
- **Avvio senza GPU o encoder compatibili:** l'handshake riporta le capacità; la decisione su cosa fare dipende dalla Q13 (spec 02).

## 11. Criteri di accettazione

1. Terminando il recorder con il Task Manager, l'app mostra lo stato Caduto, lo riavvia e torna in stato Registra entro 5 s; la libreria non cambia.
2. Terminando l'app con il Task Manager, `rewind-recorder.exe` sparisce entro 1 s.
3. Chiudendo la finestra, la hotkey continua a salvare clip, che compaiono in libreria alla riapertura; con la finestra chiusa non resta attivo alcun processo della webview di Rewind.
4. Premendo la hotkey mentre l'app è sospesa con un debugger, la clip viene comunque scritta su disco e viene importata alla ripresa.
5. Dopo aver terminato l'app durante un salvataggio, al riavvio successivo non restano file `.part` e nessuna clip incompleta compare in libreria.
6. Un secondo avvio di `rewind.exe` non crea un secondo processo e porta in primo piano la finestra esistente.
7. Con versioni del protocollo diverse tra app e recorder (build di test), l'app mostra un errore di installazione e non entra in un ciclo di riavvii.
8. L'archivio di diagnostica non contiene token, password né titoli di finestre.
9. `cargo test` per `ipc`, `recorder-core` e il modulo `resolve` di `game-detect` passa su Linux, senza GPU.

## 12. Fuori scope

- Più recorder contemporanei (ad esempio due monitor registrati insieme): un recorder, un monitor.
- Controllo del recorder da altri programmi o da script. Su Linux, dove la spec 02 lo preveda per le hotkey su Wayland, il comando di salvataggio passerà dall'app (v1.1).
- Recorder in esecuzione senza l'app o come servizio di sistema: un servizio di Windows gira nella sessione 0 e non potrebbe comunque catturare il desktop dell'utente.
- Aggiornamento del recorder indipendente dall'app: si aggiornano insieme (spec 13).
