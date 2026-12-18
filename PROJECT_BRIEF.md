# Clip recorder self-hosted — Project Brief

> **Cos'è questo documento.** È il punto di partenza per una sessione di Claude Code. Raccoglie requisiti, vincoli e decisioni già prese in una fase di discussione preliminare.
> **Obiettivo della prima sessione:** non scrivere codice, ma produrre le **specifiche dettagliate** (`docs/specs/`) a partire da questo brief, una alla volta, chiarendo le domande aperte con l'autore del progetto. Le istruzioni operative sono in fondo (§16).
>
> Nome del progetto: **da definire** (nel documento: "l'app").

---

## 1. Obiettivo

Costruire un'alternativa **self-hosted** a Medal.tv / NVIDIA ShadowPlay:

- **niente subscription**, nessuna dipendenza da servizi cloud di terzi;
- tutte le clip salvate sul **NAS personale**;
- impatto sulle prestazioni di gioco **paragonabile a ShadowPlay** (encoding hardware, zero-copy su GPU);
- un'unica **app desktop multipiattaforma** (Windows, Linux, macOS) che include il recorder e la gestione delle clip;
- un **server** sul NAS con account utente, clip pubbliche/private e profili;
- una **web app** leggera per consultare e condividere le clip.

## 2. Principi e vincoli

1. **Performance prima di tutto.** I frame non passano mai dalla CPU: cattura → conversione colore → encoder restano su GPU.
2. **Nessuna injection nei processi di gioco.** Solo API di cattura del sistema operativo (vedi §8, regole anti-cheat: vincoli non negoziabili).
3. **Un solo installer.** Installare l'app desktop installa tutto il necessario (UI + recorder + dipendenze come FFmpeg).
4. **Local-first.** Le clip vengono salvate prima in locale; il sync con il server è un passo successivo, automatico o manuale. L'app funziona anche offline (libreria locale).
5. **Self-hosting semplice.** Il server è un singolo container Docker.
6. **Priorità piattaforme:** Windows → Linux → macOS. L'architettura però è multipiattaforma fin dal primo giorno (trait/astrazioni per piattaforma).

## 3. Decisioni già prese

| # | Decisione | Motivazione |
|---|---|---|
| D1 | **Client in Rust** | Nativo, nessun GC, binding per tutte le API di sistema (`windows-rs`, ScreenCaptureKit, PipeWire). Evita crash da memoria in un processo che resta acceso per ore accanto al gioco. |
| D2 | **Cattura dell'intero monitor**, mai della singola finestra | Elimina quasi tutti i casi di frame neri (fullscreen esclusivo, scelta finestra). È richiesto esplicitamente: si vuole sempre registrare tutto lo schermo. |
| D3 | **Windows: Windows Graphics Capture (WGC)** su monitor (`CreateForMonitor`), fallback **DXGI Desktop Duplication** | API di sistema, nessuna injection, frame già come texture D3D11. Su Win11 si può disattivare il bordo giallo. |
| D4 | **Linux: PipeWire via xdg-desktop-portal ScreenCast** (Wayland), X11 come fallback | Unico metodo standard su Wayland. Restore token del portale per non richiedere il consenso a ogni avvio. |
| D5 | **macOS: ScreenCaptureKit** | API moderna di sistema, frame come IOSurface, audio di sistema incluso (macOS 13+). |
| D6 | **Encoding hardware zero-copy via libavcodec (FFmpeg)**: NVENC/AMF/QSV (Win), VAAPI/NVENC (Linux), VideoToolbox (macOS) | Chip dedicati sulla GPU, impatto minimo sugli FPS. Una sola libreria per encoding e muxing su tutte le piattaforme. |
| D7 | **Replay buffer di pacchetti già codificati** in RAM, GOP 1–2 s; al salvataggio mux MP4 **senza ricodifica** | Salvataggio quasi istantaneo, RAM contenuta (≈150 MB per 60 s a 1080p60 / 20 Mbit/s). |
| D8 | **Codec: H.264 di default**, AV1 opzionale (GPU che lo supportano), **niente HEVC** | H.264 si riproduce ovunque (embed Discord compreso) senza transcodifica. AV1 dimezza lo spazio a parità di qualità. Il supporto HEVC nei browser è troppo frammentato. |
| D9 | **Niente libobs** | Valutata a fondo. Pro: compatibilità enorme, hook firmato. Contro: licenza GPL-2, peso del pacchetto, modello a scene/canvas con overhead, meno controllo sulla pipeline, binding Rust di terze parti. Con la cattura dell'intero monitor il vantaggio dell'hook diventa marginale. |
| D10 | **Rilevamento del gioco "alla Medal"**: regole su exe + percorso + titolo/classe della finestra, più manifest dei launcher (vedi §7) | ShadowPlay sbaglia ("Desktop", "Runtime") perché lega il nome al metodo di cattura e ai metadati dell'exe. |
| D11 | **App desktop con Tauri 2** (backend Rust + frontend web) | Un solo progetto multipiattaforma, molto più leggero di Electron, integrazione diretta con il codice Rust del recorder. |
| D12 | **Server in Go**, binario unico in Docker, **SQLite** per i metadati, clip su filesystem (volume del NAS) | Poca RAM, adatto alle CPU dei NAS, deploy banale. Postgres è superfluo per questo carico. |
| D13 | **Upload ripristinabili con protocollo tus** | Clip grandi, rete domestica instabile, possibilità di pausa e ripresa. |
| D14 | **Streaming MP4 via HTTP Range** (`+faststart`), niente HLS | Sufficiente per clip brevi, molto più semplice. |
| D15 | **Web app in SvelteKit** (build statica servita dal server Go) | Il frontend dell'app desktop usa lo stesso framework, quindi componenti e client API sono condivisi. |
| D16 | **Esposizione del server: Tailscale** (uso privato) oppure **Caddy** reverse proxy con HTTPS automatico (link pubblici) | A scelta dell'utente che fa il deploy. |

## 4. Architettura

```
┌──────────────────────── App desktop (un solo installer) ────────────────────────┐
│                                                                                  │
│  UI Tauri (Svelte)  ◀── IPC ──▶  Core app (Rust)  ◀── IPC locale ──▶  Recorder   │
│  - libreria clip                 - DB locale SQLite                   (Rust)     │
│  - player / trim                 - sync engine (tus)                  - cattura  │
│  - impostazioni                  - client API server                  - encode   │
│  - profili utenti                - game detection                     - buffer   │
│                                                                       - audio    │
│  Tray icon: stato recorder, salva clip, apri libreria                 - hotkey   │
└──────────────────────────────────────────────────────────────────────────────────┘
                                   │ HTTPS (API + tus)
                                   ▼
┌──────────────────────── Server (Docker sul NAS) ─────────────────────────────────┐
│  Go: API REST + tus + auth  │  SQLite  │  volume clip  │  worker FFmpeg          │
│  serve la web app statica + pagina di share con meta Open Graph                  │
└──────────────────────────────────────────────────────────────────────────────────┘
                                   ▲
                    Browser: web app (login, libreria, profili, share)
```

### 4.1 Recorder: processo separato nello stesso pacchetto (proposta)

L'installer contiene un solo prodotto, ma il recorder gira come **processo separato** (sidecar Tauri), avviato e supervisionato dall'app:

- un crash del recorder non fa cadere la UI, e viceversa;
- la finestra UI si può chiudere (e la webview distruggere per liberare RAM) mentre il recorder resta attivo, con l'icona nella tray;
- il recorder può avere priorità e affinità dei thread dedicate;
- comunicazione tramite IPC locale (named pipe su Windows, socket Unix su Linux/macOS).

→ Da confermare in spec (domanda aperta Q1).

## 5. App desktop — funzionalità

### 5.1 Recorder

**Pipeline video:**
1. Cattura del monitor selezionato (D3/D4/D5) come texture GPU.
2. Conversione colore BGRA → NV12 (o P010 per 10 bit) su GPU: D3D11 Video Processor o shader su Windows; equivalenti su altre piattaforme.
3. Encoder hardware (D6), GOP corto (1–2 s), rate control configurabile.
4. Ring buffer di pacchetti codificati indicizzato per keyframe (D7).
5. Hotkey → mux MP4 degli ultimi N secondi dal keyframe utile, senza ricodifica.

**Pipeline audio:**
- Due sorgenti: **audio di sistema / gioco (loopback)** del dispositivo di output selezionato e **microfono** selezionato.
- **Di default una sola traccia audio** nell'MP4, con le due sorgenti mixate dal recorder.
- **Opzione "tracce separate"**, disattivata di default: se l'utente la attiva, l'MP4 contiene due tracce, **traccia 1 sistema** e **traccia 2 microfono** (ADR 0006).
- Codifica in AAC o Opus (da decidere, Q6).
- Per ogni sorgente: guadagno regolabile, applicato prima dell'eventuale mix. Sul microfono: **noise gate** con soglia di attivazione (più attack, hold e release).
- Sincronizzazione audio/video su un clock comune (timestamp QPC su Windows, equivalenti altrove).

| | Windows | Linux | macOS |
|---|---|---|---|
| Loopback | WASAPI loopback sul render endpoint selezionato | Monitor del sink PipeWire selezionato | ScreenCaptureKit system audio (globale); per scegliere il dispositivo valutare i Core Audio taps (macOS 14.2+) |
| Microfono | WASAPI capture | Sorgente PipeWire | AVFoundation / Core Audio |

**Robustezza (requisiti):**
- gestione di `DXGI_ERROR_ACCESS_LOST`, dei cambi di risoluzione/refresh e del toggle HDR: la sessione di cattura e l'encoder si ricreano senza perdere il buffer, o tagliandolo in modo pulito;
- gap durante il desktop protetto (UAC, Ctrl+Alt+Canc, lock screen);
- rilevamento dei frame neri prolungati, con avviso all'utente;
- **HDR:** i frame arrivano in FP16. Serve tone mapping a SDR su GPU (v1), oppure registrazione 10 bit HDR (futuro). Q7.
- portatili con GPU ibrida: scegliere l'adapter collegato al monitor (DXGI) o lasciar gestire a WGC;
- hotkey globali: `RegisterHotKey` (Windows), Carbon `RegisterEventHotKey` (macOS), X11 grab / portale GlobalShortcuts su Wayland (dove non è supportato: comando CLI/D-Bus che l'utente associa nel suo desktop environment).

**Feedback all'utente:** suono e/o notifica di sistema "clip salvata". **Mai overlay in-game.**

### 5.2 Impostazioni del recorder (requisiti dell'utente)

- Durata del replay buffer
- Bitrate, FPS, risoluzione di output (con downscale su GPU)
- Codec (H.264 / AV1 se supportato) ed encoder (auto / scelta manuale della GPU)
- Monitor da catturare
- Microfono
- Dispositivo di output per il loopback
- Livelli delle due sorgenti audio
- Soglia di attivazione del microfono (noise gate)
- Microfono e loopback su tracce separate (opzione, disattivata di default: senza, una sola traccia mixata)
- Hotkey per salvare la clip
- Cartella locale delle clip, limite di spazio/retention locale
- Avvio automatico con il sistema, recorder sempre attivo o solo con un gioco rilevato (Q8)

### 5.3 Libreria clip

- **Guardare** le clip: player integrato; per le clip con tracce separate, selezione/mix delle due tracce audio e volume per traccia.
- **Preferite**: segna/togli.
- **Trim**: punti in/out (Q4: taglio lossless sui keyframe, preciso con ricodifica minima, oppure non distruttivo con applicazione all'export/upload).
- **Rinomina**: titolo della clip, separato dal nome del file su disco.
- **Tag**: gioco rilevato automaticamente, modificabile, più tag liberi dell'utente (Q9).
- **Filtri e ordinamento**: gioco, tag, preferite, data, stato di sync, visibilità.
- **Sync con il server** automatico o manuale (§5.4).
- **Download dal server** delle clip presenti solo lì (es. caricate da un altro PC).
- **Visibilità** pubblica/privata, impostabile dall'app (§9).
- **Eliminazione**: solo locale, solo server, o entrambe (con conferma esplicita).

### 5.4 Sync

Stati di una clip: `local_only` → `uploading` → `synced` ← `remote_only` (scaricabile).

- **Modalità:** automatica (tutte le clip / solo le preferite) o manuale (per clip o per selezione).
- **Upload con tus**, ripristinabile, banda limitabile, pausa automatica mentre è rilevato un gioco (opzionale).
- **Metadati** (titolo, preferita, tag, gioco, visibilità, trim): sync bidirezionale, last-write-wins su `updated_at` (da confermare in spec).
- **Download** delle clip `remote_only`.
- **Offline:** la libreria locale funziona sempre; le operazioni verso il server vanno in coda.

### 5.5 Funzioni social nell'app

- Login / registrazione sul server configurato (URL del server nelle impostazioni).
- **Elenco degli utenti iscritti**, con navigazione.
- **Profilo utente**: tutte le sue clip pubbliche, riproducibili in streaming e scaricabili.

## 6. Prestazioni — obiettivi e metodo

- Impatto sugli FPS **paragonabile a ShadowPlay**, da misurare con PresentMon/CapFrameX su almeno 2–3 giochi, recorder acceso e spento, e ShadowPlay come confronto.
- Nessuna copia dei frame su CPU nel percorso caldo.
- RAM del buffer ≈ bitrate × durata (es. 20 Mbit/s × 120 s ≈ 300 MB), da mostrare nelle impostazioni.
- Recorder con priorità bassa, tranne il thread di cattura/encode; UI chiudibile senza fermare il recorder.
- Il primo prototipo (fase 1 della roadmap) serve a **validare questi numeri** prima di costruire il resto.

## 7. Rilevamento del gioco (stile Medal)

**Obiettivo:** ogni clip viene taggata con il gioco giusto. Mai "Desktop" per una clip di gioco, mai nomi tipo "Runtime".

### 7.1 Quale app era in primo piano
- **Windows:** `GetForegroundWindow` → PID → `OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION)` → `QueryFullProcessImageNameW`; titolo e classe della finestra.
- **macOS:** `NSWorkspace.frontmostApplication` (bundle ID, percorso).
- **Linux X11:** `_NET_ACTIVE_WINDOW` → `_NET_WM_PID` → `/proc/<pid>/exe`.
- **Linux Wayland:** non esiste un'API standard per la finestra attiva. Si usano la scansione dei processi e la variabile `SteamAppId` / `STEAM_COMPAT_APP_ID` letta da `/proc/<pid>/environ` (giochi Steam/Proton).
- Secondo segnale su tutti gli OS: **elenco dei processi in esecuzione** confrontato con i giochi noti (su Windows `CreateToolhelp32Snapshot`, senza aprire handle).

### 7.2 Timeline, non istantanea
Il recorder registra una **timeline dei cambi di app in primo piano** accanto al ring buffer. Il gioco della clip è **l'app di gioco rimasta più a lungo in primo piano nell'intervallo salvato**, non quella attiva al momento della hotkey (che potrebbe essere Discord dopo un alt-tab).

### 7.3 Dall'eseguibile al gioco — ordine delle fonti
1. **Regole dell'utente** (create correggendo una clip).
2. **Regole curate** (database distribuito con l'app, aggiornabile): match su exe + percorso + titolo finestra (regex) + classe finestra + riga di comando. Necessarie per gli host generici (`javaw.exe`, Python, Electron, Wine/Proton). Esempio:
   ```
   exe: javaw.exe | path: */runtime/* | title: ^Minecraft.* | class: GLFW30 → Minecraft
   ```
3. **Manifest dei launcher**: Steam (`libraryfolders.vdf` + `appmanifest_*.acf`), Epic (`Manifests/*.item`), GOG (registro). Battle.net, EA, Ubisoft e Riot tramite regole curate.
4. **Database di eseguibili noti**, ad esempio la lista dei "giochi rilevabili" di Discord (non documentata ufficialmente: usarne una copia locale, mai dipenderne a runtime).
5. **VERSIONINFO** dell'exe (Windows) / `CFBundleName` (macOS).
6. Nome dell'exe (ultima risorsa).

### 7.4 Altre regole
- **Lista nera dei "non giochi"** (explorer, Discord, browser, launcher): non diventano mai il gioco della clip se nell'intervallo c'era un gioco.
- "Desktop" solo se nell'intervallo non c'era nessun gioco.
- **Correzione con un clic** dalla libreria → crea una regola utente (exe + titolo finestra) → riconoscimento automatico la volta successiva.
- **Copertine**: CDN di Steam tramite appid; per gli altri giochi valutare IGDB (richiede credenziali Twitch). Q10.
- Valutare la condivisione delle regole tra gli utenti tramite il server (Q11).

## 8. Regole anti-cheat (vincoli non negoziabili)

Il client deve risultare agli anti-cheat come Discord o la Xbox Game Bar:

- ❌ Nessuna DLL iniettata, nessun graphics hook, nessun overlay in-game via injection.
- ❌ Nessuna lettura della memoria dei giochi; nessun handle sui processi di gioco oltre `PROCESS_QUERY_LIMITED_INFORMATION`.
- ❌ Nessun driver kernel.
- ❌ Nessun input inviato ai giochi; niente hook tastiera low-level (`WH_KEYBOARD_LL`): solo `RegisterHotKey` o equivalenti.
- ✅ Cattura solo tramite API di sistema, da un processo separato.
- ✅ Eventi di gioco (eventuale auto-clip futuro) solo da integrazioni ufficiali: CS2 Game State Integration, League of Legends Live Client Data API, ecc.
- ✅ La riga di comando di un processo si legge solo per gli host generici (Java ecc.), che non hanno anti-cheat.
- ✅ Test progressivi: prima giochi senza anti-cheat kernel, per ultimi Valorant e simili.

## 9. Account, visibilità, condivisione

- Ogni utente crea un **account sul server**; le clip caricate sono associate a lui.
- **Visibilità** di ogni clip sul server: **privata** o **pubblica** (Q3: aggiungere "non in elenco", visibile solo con il link?).
- **Profilo**: mostra tutte le clip pubbliche dell'utente, sia nell'app sia nella web app.
- **Elenco utenti** consultabile da app e web (da decidere: visibile solo agli utenti loggati? Q2).
- **Link di condivisione**: pagina dedicata per vedere una clip condivisa, con meta Open Graph (`og:video` che punta all'MP4) per l'embed riproducibile su Discord.
- **Registrazione**: aperta, con codici d'invito o con approvazione dell'admin (Q2). Consigliati i codici d'invito, dato che il server è esposto.
- **Auth:**
  - password con argon2id;
  - web: sessione con cookie HttpOnly;
  - app desktop: token di dispositivo/refresh revocabile.
- **Audio delle clip condivise:** i browser riproducono di fatto solo la prima traccia audio di un MP4. Per le clip registrate con tracce separate, il server genera quindi una **versione "share" con audio mixato** (video `-c copy`, solo l'audio ricodificato, costo minimo), usata da web app, embed e download "semplice". Le clip a traccia unica (il default) sono già riproducibili così come sono. Q5.

## 10. Server

- **Go**, binario unico, immagine Docker con FFmpeg.
- **SQLite** (WAL) per utenti, clip, tag, giochi, sessioni, token.
- **Storage**: volume del NAS, struttura `/<user_id>/<clip_id>/{original.mp4, share.mp4, thumb.jpg, sprite.jpg}`.
- **API REST** per app desktop e web app (stessa API), più **endpoint tus** per gli upload.
- **Worker FFmpeg** (coda interna):
  - verifica del file;
  - `+faststart`;
  - thumbnail e sprite di anteprima;
  - versione share con audio mixato (solo per le clip con tracce separate);
  - eventuale trim lato server.
- **Streaming** con HTTP Range; download dell'originale (multi-traccia se registrato con tracce separate) o della versione share.
- Serve la **web app statica** e renderizza lato server i meta Open Graph per la pagina di share.
- Configurazione con variabili d'ambiente: URL pubblico, modalità di registrazione, limiti di spazio per utente (Q12), percorso dei dati.
- Esposizione: Tailscale o Caddy (D16).

## 11. Web app

Semplice, in SvelteKit con build statica e componenti condivisi con l'app desktop:

- **Login**.
- **Le mie clip** (quelle già sincronizzate): griglia con filtri per gioco, tag, preferite, data, visibilità; player; cambio di visibilità.
- **Download** delle clip.
- **Utenti e profili**: elenco utenti, profilo con le clip pubbliche.
- **Pagina di share**: vista minimale di una clip condivisa, con player, titolo, autore, gioco ed embed Open Graph.

Fuori scope per la web app v1: upload dal browser, trim, impostazioni del recorder.

## 12. Modello dati (bozza da raffinare in spec)

**Server**
```
users(id, username, display_name, password_hash, role, created_at)
invites(code, created_by, used_by, expires_at)            -- se si usa l'invito
devices(id, user_id, name, token_hash, last_seen_at)
games(id, name, slug, steam_appid?, igdb_id?, cover_path?)
clips(id, user_id, game_id?, title, duration_ms, width, height, fps,
      codec, size_bytes, visibility, favorite, trim_in_ms?, trim_out_ms?,
      recorded_at, created_at, updated_at, status)
clip_tags(clip_id, tag)
```

**Locale (app desktop)**
```
clips(local_id, remote_id?, path, title, game_id?, favorite, tags,
      trim_in_ms?, trim_out_ms?, sync_state, recorded_at, updated_at, ...)
games / game_rules(exe, path_glob?, title_regex?, class?, cmdline_regex?, game_id, source)
foreground_timeline (in memoria, nel recorder)
upload_queue(clip_id, tus_url, offset, state)
```

## 13. Stack tecnologico riepilogato

| Componente | Tecnologia |
|---|---|
| Recorder | Rust; `windows-rs` (WGC, DXGI, D3D11, WASAPI); binding a ScreenCaptureKit / Core Audio (macOS); `pipewire` + `ashpd` (Linux); FFmpeg `libavcodec`/`libavformat` (hwaccel D3D11 / VAAPI / VideoToolbox) |
| App desktop | Tauri 2, frontend Svelte (SvelteKit in modalità SPA), SQLite locale |
| Server | Go, SQLite, tus (es. libreria `tusd`), FFmpeg CLI nel container, Docker |
| Web app | SvelteKit (adapter-static), servita dal server Go |
| Codice condiviso | Pacchetto frontend comune (componenti, client API, tipi) |

Nota sulle licenze: costruire/distribuire FFmpeg **senza componenti GPL** (LGPL) per lasciare libera la scelta della licenza del progetto. Gli encoder hardware non richiedono x264.

## 14. Struttura del repository (proposta)

```
/
├─ PROJECT_BRIEF.md            ← questo documento
├─ docs/
│   ├─ specs/                  ← specifiche, una per area
│   └─ decisions/              ← ADR (una decisione per file)
├─ crates/
│   ├─ recorder-core/          ← ring buffer, mux, timeline, trait di piattaforma
│   ├─ recorder-windows/       ← WGC/DXGI, D3D11, encoder, WASAPI
│   ├─ recorder-linux/         ← PipeWire/portal, VAAPI/NVENC
│   ├─ recorder-macos/         ← ScreenCaptureKit, VideoToolbox
│   ├─ recorder/               ← binario del recorder (sidecar)
│   ├─ game-detect/            ← regole, manifest launcher, matching
│   └─ ipc/                    ← protocollo app ↔ recorder
├─ apps/
│   ├─ desktop/                ← Tauri (src-tauri + frontend Svelte)
│   └─ web/                    ← SvelteKit (build statica)
├─ packages/
│   └─ ui/                     ← componenti e client API condivisi
├─ server/                     ← Go
└─ deploy/                     ← Dockerfile, docker-compose, esempio Caddy
```

## 15. Roadmap

0. **Specifiche** (questa sessione).
1. **Prototipo CLI Windows:** WGC monitor → NV12 → NVENC → file di 30 s. Benchmark FPS rispetto a ShadowPlay. *Go/no-go sulle performance.*
2. **Replay buffer + hotkey + audio** (WASAPI): traccia unica mixata e opzione a due tracce separate, noise gate, guadagni. Supporto AMF/QSV.
3. **App desktop Tauri:** recorder come sidecar, tray, impostazioni, libreria locale (player, preferite, rinomina, trim), rilevamento del gioco.
4. **Server:** account, auth, upload tus, worker FFmpeg, API delle clip, visibilità.
5. **Sync** nell'app (auto/manuale, download), utenti e profili nell'app.
6. **Web app:** login, libreria, profili, download, pagina di share con embed Discord.
7. **Linux** (PipeWire/portal, VAAPI, hotkey Wayland).
8. **macOS** (ScreenCaptureKit, VideoToolbox, permessi).
9. Extra: AV1, HDR, auto-clip da API ufficiali dei giochi, regole di rilevamento condivise.

## 16. Domande aperte (da chiudere durante la scrittura delle spec)

- **Q1** — Recorder come processo sidecar separato (proposto) o integrato nel processo dell'app?
- **Q2** — Registrazione: aperta, codici d'invito o approvazione admin? L'elenco utenti è visibile solo agli utenti loggati?
- **Q3** — Visibilità: solo privata/pubblica o anche "non in elenco" (solo con il link)? Una clip privata può essere condivisa con un link?
- **Q4** — Trim: lossless sui keyframe, preciso (smart cut / ricodifica) o non distruttivo con applicazione all'export?
- **Q5** — Con l'opzione "tracce separate" attiva: 2 tracce separate più versione share mixata generata dal server (proposto), oppure una traccia "mix" aggiuntiva già al momento della registrazione? (Di default la clip ha una sola traccia mixata: ADR 0006.)
- **Q6** — Codec audio: AAC (massima compatibilità) o Opus?
- **Q7** — HDR in v1: tone mapping a SDR o registrazione HDR a 10 bit?
- **Q8** — Il recorder registra sempre o solo quando è rilevato un gioco?
- **Q9** — Tag liberi dell'utente oltre al gioco? Album/collezioni?
- **Q10** — Fonte delle copertine per i giochi non Steam (IGDB?).
- **Q11** — Le correzioni del rilevamento del gioco si condividono tra utenti tramite il server?
- **Q12** — Quote di spazio per utente sul server? Retention automatica delle clip locali?
- **Q13** — Encoder software di fallback per macchine senza encoder hardware (es. OpenH264), oppure solo hardware?
- **Q14** — Un utente può usare più PC con lo stesso account (multi-dispositivo)? Come si deduplicano le clip?
- **Q15** — Commenti, like, follow: fuori scope per sempre o in futuro?

## 17. Istruzioni per Claude Code

1. Leggi tutto questo brief. È la fonte di verità iniziale: le decisioni D1–D16 non vanno rimesse in discussione senza un motivo tecnico concreto, da esplicitare.
2. **Non scrivere codice applicativo in questa fase.** L'obiettivo è produrre le specifiche in `docs/specs/`.
3. Proponi prima l'**indice delle spec** (suggerimento sotto) e attendi conferma.
4. Scrivi **una spec alla volta**. Per ogni spec:
   - poni le domande aperte pertinenti (§16) con una **raccomandazione motivata** per ciascuna, e attendi la risposta;
   - includi: scopo, requisiti funzionali, requisiti non funzionali (performance, sicurezza), interfacce/API, modello dati, casi limite ed errori, criteri di accettazione verificabili, fuori scope;
   - registra ogni decisione nuova come ADR in `docs/decisions/NNNN-titolo.md`.
5. Quando un dettaglio tecnico dipende da API di sistema o librerie che possono essere cambiate (versioni di Tauri, ScreenCaptureKit, portali, crate Rust), **verifica la documentazione attuale** prima di fissarlo nella spec.
6. A spec complete, produci un **piano di implementazione** per la fase 1 della roadmap.

**Indice suggerito delle spec:**
```
00-overview.md            visione, glossario, scope v1
01-architecture.md        componenti, processi, IPC, flussi principali
02-capture-encoding.md    cattura per piattaforma, conversione colore, encoder, buffer, mux
03-audio.md               loopback, microfono, tracce, guadagni, noise gate, sync A/V
04-game-detection.md      timeline, regole, fonti, correzione utente
05-desktop-app.md         UI, tray, impostazioni, libreria, player, trim
06-sync.md                stati, tus, metadati, conflitti, offline, download
07-server-api.md          endpoint REST, tus, errori, paginazione
08-data-model.md          schema server e locale, migrazioni
09-auth-accounts.md       registrazione, sessioni, token dispositivo, visibilità, share
10-media-processing.md    worker FFmpeg, versione share, thumbnail, streaming
11-web-app.md             pagine, filtri, pagina di share, Open Graph
12-anticheat-security.md  vincoli anti-cheat, sicurezza del server, hardening
13-packaging-deploy.md    installer per OS, bundle FFmpeg, aggiornamenti, Docker
14-testing-performance.md benchmark, test per piattaforma, criteri go/no-go
```

> Nota operativa: il client va compilato e testato su Windows (la macchina da gioco). Per le fasi 1–3 conviene eseguire Claude Code direttamente su quel PC.
