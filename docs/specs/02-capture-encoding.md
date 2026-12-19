# 02 — Capture & encoding

- **Stato:** approvata
- **Fonte:** [`PROJECT_BRIEF.md`](../../PROJECT_BRIEF.md) §5.1, §5.2, §6, §8; decisioni D2, D3, D6, D7, D8
- **Decisioni:** [0012](../decisions/0012-registrazione-sempre-attiva.md), [0013](../decisions/0013-solo-encoder-hardware.md), [0014](../decisions/0014-hdr-tone-mapping-sdr.md), [0015](../decisions/0015-windows-11-minimo.md)
- **Verifiche:** sorgenti FFmpeg (ramo 9.x, dicembre 2026) per l'input D3D11 di `h264_nvenc`, `h264_amf` e `h264_qsv`; documentazione WinRT di `Windows.Graphics.Capture` (repository MicrosoftDocs/winrt-api); crate `ffmpeg-next` 9.1 e `windows` 0.101

## 1. Scopo

Definire la pipeline video del recorder: dalla cattura del monitor al replay buffer di pacchetti H.264, fino al salvataggio della clip in MP4 senza ricodifica. Comprende anche la hotkey di salvataggio, la conferma all'utente, quando il recorder registra, e come reagisce ai guasti.

L'audio (sorgenti, mix, tracce, sincronizzazione) è nella spec 03. Questa spec ne fissa solo il punto d'incontro: il buffer e il mux.

La v1 è solo Windows (ADR 0004): le sezioni 1–12 descrivono Windows; Linux e macOS sono abbozzati nel §13.

## 2. Pipeline

```
 monitor ──▶ cattura ──▶ ultimo frame ──▶ tick a FPS fissi ──▶ conversione ──▶ encoder ──▶ replay ──▶ salvataggio
            (WGC, o     (texture GPU)    (ogni 1/FPS s)        colore e scala   hardware    buffer      (mux MP4)
             DXGI)                                              (shader GPU)    H.264       (RAM)
             FP16 o BGRA8                                       → NV12          pacchetti
 └──────────────────────── tutto su GPU, nessuna copia su CPU ─────────────────┘└──── CPU, solo pacchetti ────┘
```

Il recorder crea **un solo dispositivo D3D11**, sull'adapter scelto per l'encoder (§6.2). Cattura, conversione ed encoder lavorano tutti su quel dispositivo e si scambiano solo texture.

### 2.1 Cattura

- **Metodo principale: Windows Graphics Capture** (D3), con `GraphicsCaptureItem` creato dal monitor scelto (interop `CreateForMonitor`) e `Direct3D11CaptureFramePool` (variante free-threaded) sul dispositivo del recorder.
- **Bordo giallo disattivato** (`IsBorderRequired = false`, Windows 11, ADR 0015), dopo la richiesta di consenso `GraphicsCaptureAccess.RequestAccessAsync(Borderless)`. La documentazione richiede la capability `graphicsCaptureWithoutBorder` per le app pacchettizzate. Il comportamento per un'app non pacchettizzata come Rewind va verificato nella fase 1. Se il bordo non si può togliere, la questione torna in spec 13: pacchetto con identità oppure DXGI come metodo principale.
- **Cursore:** incluso di default (`IsCursorCaptureEnabled`), disattivabile.
- **Formato:** `B8G8R8A8UIntNormalized` con HDR spento, `R16G16B16A16Float` (scRGB lineare) con HDR acceso sul monitor catturato. Il cambio di modalità HDR a registrazione in corso è gestito al §10.
- **Frequenza:** WGC consegna un frame solo quando il contenuto del monitor cambia. Il recorder conserva sempre e solo l'**ultimo frame** ricevuto, in una piccola coda di texture (3 elementi) per non bloccare il frame pool. Dove disponibile (Windows 11 24H2), `MinUpdateInterval` limita la frequenza di cattura agli FPS di uscita, per non pagare la cattura a 144 o 240 Hz quando si registra a 60.
- **Fallback: DXGI Desktop Duplication** (D3), usato quando WGC non è disponibile o fallisce ripetutamente (§10). Con DXGI il dispositivo deve stare sull'adapter collegato al monitor, e anche l'encoder viene scelto su quell'adapter.

### 2.2 Tick a FPS fissi

Un thread di encoding gira a frequenza fissa pari agli FPS di uscita (30, 60 o 120). A ogni tick prende l'ultimo frame catturato, lo converte e lo invia all'encoder, con timestamp pari all'istante del tick sull'orologio comune (QPC, §7.3). Se nel frattempo non è arrivato un frame nuovo, ricodifica lo stesso frame: per l'encoder è un frame quasi vuoto, che costa pochi byte.

Effetti:
- la clip ha sempre FPS costanti, indipendenti dalla frequenza del monitor e dal frame rate del gioco;
- lo schermo fermo non genera picchi né buchi;
- il costo è prevedibile: esattamente FPS conversioni e codifiche al secondo.

### 2.3 Conversione colore e scala

Un **passaggio di shader** sul dispositivo del recorder legge la texture catturata e scrive direttamente una texture NV12 (due render target sulle viste dei piani Y e UV). Nello stesso passaggio:
- **scala** alla risoluzione di uscita (bilineare in un passaggio fino a 2:1; oltre, con un filtro adeguato per non introdurre aliasing, da tarare in fase 1), conservando il rapporto d'aspetto con bande nere se necessario;
- converte in **YUV BT.709, range limitato** (16–235), con i metadati colore corrispondenti nello stream H.264;
- con input HDR applica il **tone mapping a SDR** (§2.4).

Si usano shader e non il D3D11 Video Processor perché danno lo stesso risultato su tutti i produttori di GPU (il Video Processor varia per driver nella gestione del range e del colore) e perché il tone mapping richiede comunque uno shader. Se nella fase 1 il Video Processor risultasse misurabilmente più leggero per il caso SDR, si potrà usarlo per quel caso.

**Il percorso è interamente su GPU:** nessuna `Map` di texture, nessuna copia in staging, nessuna lettura di pixel dalla CPU.

### 2.4 Tone mapping HDR → SDR

(ADR 0014)

- Input: scRGB lineare, in cui 1.0 corrisponde a 80 nit.
- **Il bianco SDR resta bianco:** i valori vengono normalizzati sul livello di bianco SDR impostato in Windows per quel monitor (letto con `DisplayConfigGetDeviceInfo`, `DISPLAYCONFIG_SDR_WHITE_LEVEL`). Così il desktop e i contenuti SDR appaiono nella clip come con l'HDR spento.
- **Le alte luci** sopra il bianco SDR vengono compresse con una curva morbida (EETF della BT.2390) fino al picco di luminanza del monitor (`DXGI_OUTPUT_DESC1.MaxLuminance`).
- Conversione dei primari da BT.2020 a BT.709 con gestione dei colori fuori gamut, poi codifica in gamma sRGB e passaggio a YUV come al §2.3.
- Parametri della curva tarati nella fase 1 su scene di riferimento.

### 2.5 Encoder

- **Codec: H.264**, profilo High, 8 bit, 4:2:0 (D8). AV1 non fa parte della v1, quindi il selettore del codec non compare nelle impostazioni della v1.
- **Solo encoder hardware** (ADR 0013), tramite libavcodec (D6):

| Produttore | Encoder FFmpeg | Input |
|---|---|---|
| NVIDIA | `h264_nvenc` | frame `AV_PIX_FMT_D3D11` dal dispositivo del recorder |
| AMD | `h264_amf` | frame `AV_PIX_FMT_D3D11` dal dispositivo del recorder |
| Intel | `h264_qsv` | frame `AV_PIX_FMT_QSV` derivati dal contesto D3D11 (`av_hwframe_ctx_create_derived`), senza copie |

  Le texture NV12 di uscita dello shader appartengono a un pool creato come `AVHWFramesContext` D3D11: l'encoder le riceve senza alcuna copia.
- **GOP:** keyframe (IDR) ogni 1 s, GOP chiuso. Un salvataggio inizia sempre su un keyframe, quindi una clip dura al massimo 1 s più del richiesto.
- **Niente B-frame:** l'ordine di decodifica coincide con quello di presentazione, così taglio e mux si semplificano. Il costo in qualità a questi bitrate è trascurabile, da confermare in fase 1.
- **Controllo del bitrate:** VBR con bitrate obiettivo B e massimo 1,5 × B. Il massimo limita anche la RAM del buffer (§3.3).
- **Preset iniziali**, da tarare con i benchmark della fase 1: NVENC `p4` con tune `hq`, senza lookahead né multipass; AMF qualità `balanced`; QSV `medium`. L'obiettivo è il preset più alto che regge gli FPS di uscita senza frame persi.

## 3. Replay buffer

### 3.1 Contenuto

Il buffer (D7) sta nella RAM del recorder e contiene **pacchetti già codificati**, mai frame:
- pacchetti video con timestamp QPC, flag di keyframe e dimensione;
- pacchetti audio delle tracce definite in spec 03, con timestamp QPC;
- per ogni **segmento** (tratto prodotto dalla stessa istanza dell'encoder), i parametri dello stream (SPS/PPS, risoluzione, FPS).

Un indice dei keyframe video permette di trovare in tempo costante il punto d'inizio di un salvataggio.

### 3.2 Durata e scarto

- Il buffer conserva almeno gli ultimi **D** secondi, dove D è la durata del replay impostata. Per garantirli deve sempre contenere un keyframe a D secondi o più dalla fine: si scarta solo a GOP interi, dal più vecchio, quando il GOP successivo inizia già prima di "adesso − D".
- Cambiare D a caldo funziona in entrambe le direzioni: aumentandola il buffer smette di scartare finché non si riempie, riducendola scarta subito l'eccedenza.

### 3.3 Memoria

- RAM attesa ≈ bitrate × D (esempio: 20 Mbit/s × 60 s ≈ 150 MB; brief §6). RAM massima ≈ (1,5 × bitrate + bitrate audio) × (D + 1 s).
- Le impostazioni mostrano la stima prima di salvare, e l'evento `stats` riporta il valore reale (spec 01 §5.5).
- I pacchetti sono condivisi per riferimento (conteggio dei riferimenti): un salvataggio non duplica i dati.

### 3.4 Segmenti e discontinuità

Quando l'encoder viene ricreato (§10) inizia un nuovo segmento. Se i parametri dello stream sono identici al segmento precedente, i due segmenti formano un unico tratto salvabile di seguito. Se sono diversi, un salvataggio non attraversa mai il confine: la clip inizia dal primo keyframe del segmento più recente e risulta più corta, e il `.json` lo registra.

## 4. Salvataggio della clip

### 4.1 Algoritmo

1. **Richiesta:** dalla hotkey (§5) o dal comando IPC `save_clip` (spec 01 §5.4). T_fine = istante QPC della richiesta; durata richiesta = D, oppure il parametro `seconds` se più breve.
2. **Istantanea:** si cerca l'ultimo keyframe con timestamp ≤ T_fine − durata (il primo disponibile, se il buffer è più corto). Si prendono i riferimenti a tutti i pacchetti video da quel keyframe a T_fine e ai pacchetti audio nello stesso intervallo, più la porzione corrispondente della timeline del primo piano (spec 04). L'istantanea si prende in meno di 1 ms, sotto un breve lock, e non ferma la cattura.
3. **Mux:** un thread di salvataggio a priorità normale scrive l'MP4 con libavformat:
   - timestamp riportati a zero sul primo keyframe;
   - audio tagliato sullo stesso istante iniziale (dettagli in spec 03);
   - una traccia video e le tracce audio previste dalla modalità audio (spec 03, ADR 0006), con la prima traccia audio marcata come predefinita;
   - `movflags +faststart`, così il file è pronto per lo streaming locale e per l'upload;
   - metadati del contenitore: data di creazione, `encoder = Rewind <versione>`, nomi delle tracce audio.
4. **Completamento:** scrittura di `.mp4.part` e `.json`, rinomina atomica, evento `clip_saved`, secondo il contratto della spec 01 §6.2.

### 4.2 File

- **Nome:** `AAAA-MM-GG_hh-mm-ss.mp4` con data e ora locali di fine clip, nella cartella delle clip; in caso di omonimia si aggiunge `_2`, `_3`, … Il titolo visibile è un'altra cosa e vive nel database (brief §5.3).
- **Identificativo della clip:** UUIDv7 generato dal recorder, presente nel `.json` e nell'evento.
- **Campi del `.json` di competenza di questa spec:** versione dello schema, identificativo, versione del recorder, inizio e fine in UTC con millisecondi, durata, metodo di cattura (WGC o DXGI), monitor (nome e risoluzione nativa), video (codec, profilo, risoluzione, FPS, bitrate obiettivo, encoder, adapter, eventuale tone mapping HDR), discontinuità e avvisi nell'intervallo. Audio (spec 03) e timeline (spec 04) completano il file; lo schema completo è in spec 06.

### 4.3 Salvataggi multipli

Ogni richiesta produce la propria clip. Le richieste si accodano nel thread di salvataggio, senza limite di frequenza: due clip ravvicinate possono sovrapporsi nel contenuto, e va bene così. La cattura non attende mai i salvataggi.

## 5. Hotkey

- **Registrazione** con `RegisterHotKey` (brief §8: mai hook di tastiera low-level), con `MOD_NOREPEAT`, in un thread del recorder dedicato con il proprio ciclo di messaggi.
- **Default: `Alt+F8`**, scelto per non coincidere con le scorciatoie di NVIDIA (Alt+F1, Alt+F9, Alt+F10, Alt+F12, Alt+Z), AMD (Ctrl+Shift+S, Ctrl+Shift+E) e Xbox Game Bar (Win+Alt+…).
- **Regole sulle combinazioni:** almeno un modificatore (Ctrl, Alt, Shift, Win), oppure un tasto da F13 a F24. Il motivo: la combinazione registrata viene sottratta a tutte le altre applicazioni, gioco compreso, quindi un tasto singolo comune sparirebbe dai giochi. La UI spiega questa regola.
- **Combinazione occupata:** se `RegisterHotKey` fallisce, evento `warning` con codice `hotkey_unavailable` (spec 01 §10). Il salvataggio dal menu della tray resta disponibile.
- **Cambio a caldo:** con `configure` il recorder annulla la vecchia registrazione e registra la nuova; se la nuova fallisce, ripristina la vecchia e lo segnala nella risposta.

## 6. Scelta dell'encoder e dell'adapter

### 6.1 Rilevamento

All'avvio il recorder elenca gli adapter (DXGI), quali sono collegati a quali monitor, e prova ad aprire per ciascuno gli encoder pertinenti con una configurazione di prova (1080p60, poi la configurazione richiesta). Il risultato va nelle `capabilities` dell'handshake e nella risposta di `enumerate` (spec 01 §5): adapter (nome, LUID, produttore), encoder disponibili, risoluzione e FPS massimi verificati.

### 6.2 Scelta automatica (default)

1. L'adapter collegato al monitor catturato, se ha un encoder H.264 utilizzabile.
2. Altrimenti, su un portatile con GPU ibrida, l'adapter dedicato (NVIDIA o AMD) con WGC, che si occupa del passaggio tra adapter.
3. A parità, nell'ordine: NVENC, AMF, QSV.

L'utente può scegliere manualmente adapter ed encoder fra quelli rilevati. Con DXGI (§2.1) la scelta è vincolata all'adapter del monitor.

### 6.3 Nessun encoder disponibile

Il recorder entra in stato Pronto con errore `no_hardware_encoder`. L'app mostra un messaggio chiaro con il motivo (nessuna GPU compatibile, driver mancante o troppo vecchio) e il link alla diagnostica. Nessun fallback software (ADR 0013).

## 7. Prestazioni e risorse

### 7.1 Priorità

- **Processo:** classe di priorità normale, con il throttling energetico di Windows (EcoQoS) disattivato esplicitamente per il processo (`SetProcessInformation`, `ProcessPowerThrottling`). Altrimenti Windows 11 può rallentare un processo in background senza finestre proprio mentre si gioca.
- **Thread:** cattura ed encoding a priorità superiore al normale e registrati in MMCSS (task "Capture"); salvataggio, IPC, campionamento del primo piano e log a priorità inferiore al normale. In questo modo si realizza il "recorder a bassa priorità tranne cattura ed encoding" del brief §6.
- **GPU:** il recorder prova ad alzare la priorità GPU del proprio dispositivo (`IDXGIDevice::SetGPUThreadPriority`). Se il sistema la nega senza privilegi di amministratore, resta il default. Nella fase 1 si misura se, con la GPU satura dal gioco, il recorder perde frame e se questa impostazione aiuta.

### 7.2 Obiettivi

Valori iniziali, validati e resi definitivi nella spec 14 con i benchmark della fase 1, su un PC di riferimento a 1080p60 e 20 Mbit/s:

| Misura | Obiettivo |
|---|---|
| Impatto sugli FPS del gioco | Paragonabile a ShadowPlay (soglia in spec 14) |
| Copie di frame su CPU nel percorso caldo | Zero |
| CPU media del recorder | ≤ 2 % della CPU totale |
| Frame persi a regime, con GPU non satura | ≤ 0,1 % |
| RAM del recorder escluso il buffer | ≤ 150 MB |
| Dalla richiesta di salvataggio al file completo (clip di 60 s, SSD) | ≤ 2 s |
| Dalla pressione della hotkey alla conferma sonora | ≤ 3 s |

### 7.3 Orologio

Tutti i timestamp di video e audio sono in unità QPC. WGC fornisce l'istante di ogni frame (`SystemRelativeTime`, basato su QPC); il tick di encoding usa QPC; l'audio è allineato allo stesso orologio in spec 03. Il mux converte nei time base del contenitore partendo da zero sul primo keyframe.

## 8. Quando il recorder registra

(ADR 0012)

| Modalità | Comportamento |
|---|---|
| **Sempre** (default) | Il recorder registra dal momento in cui l'app parte. |
| **Solo con un gioco** | Il recorder resta in Pronto finché l'app non rileva un gioco in esecuzione, poi `start`. Quando nessun gioco è più in esecuzione da 60 s, `stop`. Il buffer resta salvabile fino al `start` successivo, che lo svuota. |

- Il rilevamento in modalità "solo con un gioco" usa il processo del gioco in esecuzione, non la finestra in primo piano: un alt-tab non ferma la registrazione. Per saperlo in tempo reale l'app riceve dal recorder l'evento `foreground_changed` con i dati grezzi del campionamento, che si aggiunge agli eventi della spec 01 §5.5 (contenuto in spec 04).
- **Pausa manuale** dalla tray, in entrambe le modalità: `stop` e **svuotamento del buffer**, perché chi mette in pausa di solito lo fa per non registrare qualcosa. "Riprendi" riavvia. La pausa non sopravvive al riavvio dell'app, così non si resta in pausa per dimenticanza.
- Lo stato (registra, in attesa di un gioco, in pausa) è sempre visibile nell'icona della tray (spec 01 §4.1).

## 9. Impostazioni

| Impostazione | Valori | Default | Applicazione |
|---|---|---|---|
| Monitor | Monitor collegati | Principale | Ricrea la pipeline |
| Risoluzione di uscita | Nativa, 1440p, 1080p, 720p (altezza; larghezza dal rapporto d'aspetto) | Nativa, limitata a 1440p | Ricrea la pipeline |
| FPS | 30, 60, 120 | 60 | Ricrea la pipeline |
| Bitrate | Automatico o manuale 5–100 Mbit/s | Automatico: 20 Mbit/s a 1080p60, 30 a 1440p60, 50 a 2160p60; ×0,6 a 30 FPS, ×1,5 a 120 FPS | Ricrea la pipeline |
| Encoder | Automatico o uno di quelli rilevati | Automatico (§6.2) | Ricrea la pipeline |
| Durata del replay | 15 s – 10 min | 60 s | A caldo (§3.2) |
| Hotkey di salvataggio | Combinazione valida (§5) | `Alt+F8` | A caldo |
| Cattura del cursore | Sì / no | Sì | A caldo |
| Modalità di registrazione | Sempre / solo con un gioco | Sempre | A caldo |
| Cartella delle clip | Percorso | Sottocartella `Rewind` della cartella Video dell'utente (vedi sotto) | Dal salvataggio successivo |
| Suono di conferma | Sì / no | Sì | Solo app |
| Notifica di sistema | Sì / no | Sì | Solo app |

**Cartella delle clip.** L'impostazione è identica su tutti gli OS; cambia solo il default, che l'app calcola con l'API dei percorsi di Tauri (`PathResolver::video_dir`) aggiungendo `Rewind`:

| OS | Cartella Video del sistema | Esempio di default |
|---|---|---|
| Windows | Known Folder `FOLDERID_Videos` | `C:\Users\<utente>\Videos\Rewind` |
| Linux (v1.1) | `XDG_VIDEOS_DIR` di xdg-user-dirs | `~/Videos/Rewind` |
| macOS (v1.2) | `$HOME/Movies` | `~/Movies/Rewind` |

La Known Folder rispetta lo spostamento della cartella Video su un altro disco o in OneDrive, cosa che un percorso fisso come `%USERPROFILE%\Videos` non farebbe. L'app risolve il percorso e lo invia al recorder già assoluto con `configure`: il recorder non contiene logica di percorsi specifica per OS.

"Ricrea la pipeline" svuota il buffer, e la UI lo dichiara prima di salvare (spec 01 §7.2). Sopra 1 GB di RAM stimata la UI mostra un avviso, senza impedire la scelta. Le impostazioni audio sono nella spec 03.

## 10. Robustezza

| Evento | Rilevamento | Reazione | Buffer |
|---|---|---|---|
| Cambio di risoluzione o di frequenza del monitor | Dimensione del frame WGC diversa, o evento di sistema | Si ricrea il frame pool alla nuova dimensione. Lo shader adatta la scala, l'encoder non cambia (uscita a risoluzione fissa, eventuali bande nere). La frequenza non conta grazie al tick fisso. | Conservato |
| HDR attivato o disattivato | Cambio del formato o del colore dell'output | Si ricrea il frame pool nel nuovo formato, lo shader attiva o disattiva il tone mapping. L'encoder non cambia. | Conservato |
| Monitor scollegato | `GraphicsCaptureItem.Closed` | Stato Degradato, `warning`; passaggio al monitor principale con nuova pipeline; l'app avvisa | Svuotato |
| Dispositivo GPU perso (aggiornamento o crash del driver, TDR) | `DXGI_ERROR_DEVICE_REMOVED` / `DEVICE_RESET` | Si ricrea tutta la pipeline video: dispositivo, cattura, encoder. Nuovo segmento (§3.4). | Conservato se i parametri dello stream coincidono, altrimenti tagliato al confine |
| Accesso alla duplicazione perso (solo DXGI) | `DXGI_ERROR_ACCESS_LOST` | Si ricrea la duplicazione, ripetendo l'ultimo frame nel frattempo | Conservato |
| Desktop protetto (UAC, Ctrl+Alt+Canc) | Nessun frame nuovo | Il tick ripete l'ultimo frame: la clip mostra un fermo immagine per la durata del prompt | Conservato |
| Schermo bloccato o cambio utente | Notifica di sessione (`WTSRegisterSessionNotification`) | Al posto dell'ultimo frame si codificano frame neri fino allo sblocco, così il contenuto prima del blocco non resta visibile | Conservato |
| Frame neri prolungati | Dimensione dei keyframe codificati sotto una soglia per oltre 15 s (un keyframe nero pesa pochi byte), senza leggere i pixel | `warning` `black_frames`, una volta per sessione: "la cattura sembra produrre solo nero". Soglia tarata in fase 1. | Conservato |
| Errori ripetuti di WGC | 3 fallimenti in 5 minuti | Passaggio a DXGI per il resto della sessione, `warning` | Svuotato |
| Encoder sovraccarico | Coda verso l'encoder piena | Il tick salta il frame e lo conta come perso (`stats`). Oltre il 5 % per 10 s, `warning` con suggerimento di ridurre risoluzione o FPS. | Conservato |
| Contenuti protetti da DRM | Il sistema li consegna neri | Nessuna azione: è il comportamento previsto dalle API di sistema | — |

## 11. Casi limite ed errori

- **Buffer più corto della durata richiesta** (subito dopo l'avvio o dopo uno svuotamento): si salva ciò che c'è, dal primo keyframe. Sotto 1 s di contenuto, errore `buffer_empty`.
- **Disco pieno o errore di scrittura:** gestiti come in spec 01 §10. Il buffer resta intatto, quindi l'utente può liberare spazio e riprovare.
- **Monitor ruotato (verticale):** la risoluzione di uscita si applica al lato corto, e la clip resta verticale.
- **Risoluzione nativa oltre i limiti dell'encoder** (ad esempio super-ultrawide oltre 4096 pixel per H.264): la risoluzione di uscita viene ridotta al massimo supportato, e la UI lo indica.
- **Il gioco è su un monitor diverso da quello catturato:** la clip mostra il monitor scelto (D2). La UI delle impostazioni mostra un'anteprima del nome del monitor per evitare errori.
- **Più GPU senza monitor collegati** (ad esempio una seconda GPU per calcolo): non vengono scelte automaticamente.

## 12. Criteri di accettazione

Su Windows 11 con GPU NVIDIA, AMD e Intel (almeno una ciascuna, entro la fine della fase 2):

1. Con il recorder attivo a 1080p60, nessuna funzione del percorso caldo legge pixel dalla CPU: verificato con revisione del codice e con un'acquisizione GPU (ad esempio PIX) in cui non compaiono copie verso risorse staging.
2. Gli obiettivi del §7.2 sono rispettati sul PC di riferimento, misurati come da spec 14.
3. Premendo `Alt+F8` dopo 2 minuti di gioco, entro 2 s esiste un MP4 di 60–61 s che inizia con un keyframe, ha FPS costanti pari all'impostazione, si riproduce nel browser e passa `ffprobe` senza errori.
4. Con un gioco in finestra, a schermo intero senza bordi e a schermo intero esclusivo, la clip mostra il gioco, senza frame neri né bordo giallo.
5. Con HDR acceso, una clip del desktop è indistinguibile da una con HDR spento: luminanza media del bianco del desktop entro il 5 %.
6. Cambiando la risoluzione del gioco a registrazione in corso, salvando subito dopo si ottiene una clip che attraversa il cambio senza interruzioni del file.
7. Attivando e disattivando l'HDR a registrazione in corso, la registrazione continua e il buffer resta salvabile.
8. Simulando la perdita del dispositivo GPU (`dxcap -forcetdr`), il recorder torna in stato Registra entro 5 s e la clip successiva è valida.
9. Bloccando lo schermo durante la registrazione, la clip mostra nero per la durata del blocco e non il contenuto precedente.
10. Con un'altra applicazione che ha già registrato `Alt+F8`, l'app avvisa e permette di scegliere un'altra combinazione; il salvataggio dalla tray funziona.
11. In modalità "solo con un gioco", avviando un gioco noto la registrazione parte entro 10 s; alt-tab verso il desktop non la ferma; chiudendo il gioco si ferma dopo 60 s.
12. La durata del replay si può portare da 60 s a 5 min e ritorno senza riavviare la pipeline, e la RAM in `stats` segue la stima entro il 20 %.

## 13. Linux e macOS (abbozzo)

Da dettagliare e verificare sulla documentazione attuale prima della v1.1 e della v1.2. La struttura dei trait (§14) è pensata per accoglierli.

- **Linux (v1.1):** sessione ScreenCast di xdg-desktop-portal (crate `ashpd`) con restore token, stream PipeWire con buffer DMA-BUF, importati senza copie in VAAPI (conversione e scala con il post-processing VAAPI) o, su NVIDIA, nel percorso supportato dal driver. Fallback X11. Hotkey con il portale GlobalShortcuts dove disponibile, altrimenti un comando che l'utente associa nel proprio desktop environment (tramite l'app, spec 01 §12). Tone mapping HDR da rivalutare in base al supporto HDR dei compositor.
- **macOS (v1.2):** `SCStream` con filtro sul display, che può consegnare direttamente NV12 alla risoluzione richiesta (IOSurface), passato senza copie a VideoToolbox (`h264_videotoolbox`). Hotkey con `RegisterEventHotKey`. Permesso di registrazione dello schermo gestito dall'app.

## 14. Interfacce interne (crate `recorder-core`)

I trait di piattaforma sono la frontiera tra il codice comune e quello di ciascun OS. Forma indicativa, da fissare nel codice:

| Trait | Responsabilità | Implementazioni |
|---|---|---|
| `CaptureSource` | Avvia e ferma la cattura di un monitor; espone l'ultimo frame come handle GPU opaco con timestamp; notifica cambi di dimensione, formato e chiusura | WGC, DXGI (Windows); portal/PipeWire, X11 (Linux); ScreenCaptureKit (macOS) |
| `FrameConverter` | Da frame catturato a frame per l'encoder (scala, colore, tone mapping) | Shader D3D11 (Windows); VAAPI/Vulkan (Linux); SCK/Metal (macOS) |
| `VideoEncoder` | Riceve frame GPU, restituisce pacchetti con timestamp e flag di keyframe; espone i parametri dello stream | libavcodec con contesti hardware specifici per OS |
| `HotkeyProvider` | Registra e annulla combinazioni globali, notifica le pressioni | `RegisterHotKey`; portale/X11; Carbon |
| `ForegroundProbe` | Campionamento del primo piano (spec 04) | Crate `game-detect`, modulo `probe` |

Replay buffer, logica dei segmenti, algoritmo di salvataggio, mux e tick di encoding stanno in `recorder-core` e si testano su qualunque OS con un encoder finto che produce pacchetti sintetici.

## 15. Fuori scope

- AV1 e registrazione HDR a 10 bit (dopo la v1, insieme: ADR 0014).
- Encoding software (ADR 0013).
- Cattura della singola finestra (D2) e di più monitor contemporaneamente.
- Scelta automatica del monitor su cui gira il gioco.
- Registrazione continua su disco e clip più lunghe di 10 minuti.
- Più hotkey con durate diverse (ad esempio "ultimi 15 s" e "ultimi 5 min"): `save_clip` accetta già una durata, ma l'interfaccia della v1 ne offre una sola.
- Overlay in-game di qualsiasi tipo (brief §5.1, §8).
