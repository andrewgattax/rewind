# 04 — Game detection

- **Stato:** bozza
- **Fonte:** [`PROJECT_BRIEF.md`](../../PROJECT_BRIEF.md) §7, §8; decisione D10
- **Decisioni:** [0010](../decisions/0010-risoluzione-gioco-nell-app.md), [0020](../decisions/0020-copertine-steam-e-segnaposto.md), [0021](../decisions/0021-niente-lista-discord-euristica.md), [0022](../decisions/0022-regole-curate-scaricate-periodicamente.md), [0023](../decisions/0023-regole-condivise-dopo-v1.md)

## 1. Scopo

Ogni clip deve essere associata al gioco giusto: mai "Desktop" per una clip di gioco, mai nomi come "Runtime" (brief §7). Questa spec definisce:
- quali dati grezzi raccoglie il recorder e come (§2);
- come l'app li trasforma nel gioco della clip (§3–§5);
- il formato delle regole e il loro aggiornamento (§6);
- la correzione da parte dell'utente (§7) e le copertine (§8).

Come stabilito dall'ADR 0010, il recorder raccoglie solo dati grezzi (modulo `probe` del crate `game-detect`) e l'app risolve il gioco (modulo `resolve`).

## 2. Raccolta dei dati grezzi (recorder, Windows)

### 2.1 Primo piano

Ogni **500 ms** il recorder campiona la finestra in primo piano:

| Dato | API | Note |
|---|---|---|
| Finestra e PID | `GetForegroundWindow`, `GetWindowThreadProcessId` | Per le app UWP la finestra appartiene a `ApplicationFrameHost.exe`: si usa il processo della finestra figlia `CoreWindow` |
| Percorso dell'eseguibile | `OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION)`, `QueryFullProcessImageNameW` | Unico handle aperto su un processo di gioco, chiuso subito dopo |
| Ora di avvio del processo | `GetProcessTimes` con lo stesso handle | Insieme al PID identifica il processo in modo univoco, anche se il PID viene riutilizzato |
| Titolo e classe della finestra | `GetWindowTextW`, `GetClassNameW` | |
| Schermo intero | `SHQueryUserNotificationState` (`QUNS_RUNNING_D3D_FULL_SCREEN`, `QUNS_BUSY`) e confronto tra il rettangolo della finestra e quello del monitor | Copre sia lo schermo intero esclusivo sia quello senza bordi |
| Uso della GPU | Contatori di prestazioni `GPU Engine` per PID (PDH), motore 3D | Non richiede handle sul processo; letto ogni 2 s, solo per il processo in primo piano |
| Riga di comando | `NtQueryInformationProcess(ProcessCommandLineInformation)`, con lo stesso handle limitato | **Solo per gli host generici** (§2.4), mai per altri processi (brief §8) |
| Gioco Steam in esecuzione | Registro: `HKCU\Software\Valve\Steam\RunningAppID` | Lettura del registro, nessun accesso al processo |

Se `OpenProcess` fallisce (processi protetti, ad esempio alcuni anti-cheat), il recorder ripiega sul nome dell'eseguibile dall'elenco dei processi (§2.2), senza percorso.

### 2.2 Processi in esecuzione

Ogni **5 s** il recorder legge l'elenco dei processi con `CreateToolhelp32Snapshot`, senza aprire alcun handle, e registra i processi avviati e terminati rispetto alla lettura precedente: PID, PID del padre, nome dell'eseguibile. Il percorso completo si ricava come al §2.1, solo per i processi nuovi e una sola volta per processo.

### 2.3 Timeline

- Il recorder tiene una **timeline** in memoria che copre almeno la durata del replay buffer più 60 s: una voce a ogni cambio di primo piano (processo, titolo, classe, schermo intero, uso della GPU), più i processi avviati e terminati.
- I cambi di solo titolo vengono registrati al massimo una volta ogni 5 s per finestra: alcuni giochi aggiornano il titolo continuamente, ad esempio con gli FPS.
- Ogni voce ha l'istante QPC, allineato al replay buffer, e l'ora UTC.
- Al salvataggio di una clip, la porzione della timeline che copre la clip va nel file `.json` (spec 01 §6.2, spec 02 §4.2), insieme all'elenco dei processi in esecuzione all'inizio della clip.
- Eventi IPC verso l'app (completano la spec 01 §5.5 e servono alla modalità "solo con un gioco" della spec 02 §8):
  - `foreground_changed`: la nuova voce di primo piano;
  - `processes_changed`: processi avviati e terminati, al massimo ogni 5 s.

### 2.4 Host generici

Programmi che eseguono giochi diversi e non hanno anti-cheat (brief §8): ad esempio `javaw.exe`, `java.exe`, `python.exe`, `pythonw.exe`. Per questi soltanto il recorder legge la riga di comando, che serve a distinguere i giochi. L'elenco è nelle regole curate (§6) e il recorder lo riceve dall'app con `configure`. Un processo fuori dall'elenco non ha mai la riga di comando letta.

## 3. Dal processo al gioco: le fonti

Per ogni voce della timeline, l'app cerca il gioco nelle fonti, in quest'ordine. La prima che risponde vince.

| # | Fonte | Come riconosce il gioco |
|---|---|---|
| 1 | **Regole dell'utente** | Create correggendo una clip (§7). Possono dire anche "non è un gioco". |
| 2 | **Regole curate** | File distribuito con l'app e aggiornato periodicamente (§6). Coprono gli host generici, i launcher senza manifest leggibili (Battle.net, EA, Ubisoft, Riot) e i casi noti di nomi sbagliati. |
| 3 | **Manifest dei launcher** | Il percorso dell'eseguibile sta sotto la cartella di installazione di un gioco di un launcher (§4). |
| 4 | **Euristica** (ADR 0021) | Applicazione a schermo intero in primo piano, con uso della GPU 3D oltre il 10 %, non nella lista dei non giochi (§5.2). |

Le fonti 1–3 dicono **se** è un gioco e **quale**. L'euristica dice solo **se**: il nome viene da VERSIONINFO (§5.3).

Un processo che nessuna fonte riconosce come gioco **non è un gioco**.

## 4. Manifest dei launcher

L'app costruisce all'avvio un indice "cartella di installazione → gioco" e lo aggiorna ogni 10 minuti e quando i file dei manifest cambiano.

| Launcher | Dove | Cosa si legge |
|---|---|---|
| **Steam** | `libraryfolders.vdf` (cartelle delle librerie) e `steamapps/appmanifest_*.acf` | `appid`, `name`, `installdir` (sotto `steamapps/common/`). Il valore di `RunningAppID` raccolto dal recorder conferma il gioco attivo. |
| **Epic** | `%ProgramData%\Epic\EpicGamesLauncher\Data\Manifests\*.item` (JSON) | `DisplayName`, `InstallLocation`, `LaunchExecutable`, `CatalogItemId` |
| **GOG** | Registro, `HKLM\SOFTWARE\WOW6432Node\GOG.com\Games\<id>` | `gameName`, `path`, `exe`, `gameID` |
| **Xbox / Microsoft Store** | `MicrosoftGame.config` nella cartella del gioco (giochi GDK) | Nome visualizzato del gioco |

Percorsi e nomi dei campi vanno ricontrollati sui launcher attuali in fase di implementazione: sono formati non documentati ufficialmente. Un launcher non installato si salta senza errori.

## 5. Gioco della clip

### 5.1 Regola principale

Il gioco della clip è **il gioco rimasto più a lungo in primo piano nell'intervallo salvato** (brief §7.2), non quello attivo al momento della hotkey. A parità di durata vince il più recente.

Se nell'intervallo nessun gioco è mai stato in primo piano:
- se era in esecuzione **un solo** gioco (dall'elenco dei processi o da `RunningAppID`), la clip è di quel gioco, con origine "processi";
- altrimenti la clip è **"Desktop"**.

Una clip importata senza `.json` (spec 01 §6.3) ha gioco **"Sconosciuto"**, che non è "Desktop".

### 5.2 Non giochi

Lista nera, nelle regole curate, di applicazioni che non sono mai il gioco di una clip, anche se a schermo intero e con la GPU attiva: Esplora risorse, browser, Discord, client dei launcher (Steam, Epic, GOG Galaxy, Battle.net, EA, Ubisoft Connect, Riot Client), lettori video, OBS, Rewind stesso. L'utente può aggiungere altre applicazioni con "Non è un gioco" (§7).

La lista nera prevale sull'euristica e sui manifest, ad esempio sul processo del launcher che sta nella cartella di un gioco, ma non sulle regole esplicite (fonti 1 e 2) che indicano un gioco.

### 5.3 Nome per i giochi trovati dall'euristica

1. `ProductName` o `FileDescription` dalla VERSIONINFO dell'eseguibile, letta dal file su disco (`GetFileVersionInfoW`), non dal processo.
2. Se il nome è vuoto o generico, si passa al nome dell'eseguibile senza estensione e con i suffissi tecnici rimossi (`-Win64-Shipping`, `_x64`, `DX12`, …). Sono generici "Runtime", "Launcher", "Game", "Client", "Unreal Engine", "Unity", "Java(TM) Platform SE binary" e simili, elencati nelle regole curate.

Questa è l'unica via da cui un nome può non essere perfetto, ed è il caso a cui serve la correzione con un clic (§7).

### 5.4 Risultato

Per ogni clip l'app registra nel database (schema in spec 06):
- il gioco (§5.5);
- l'**origine**: `user_rule`, `curated_rule`, `launcher`, `heuristic`, `processes`, `desktop`, `unknown`, `manual`;
- la regola o il manifest usati, per poterla spiegare nella UI ("riconosciuto da Steam", "riconosciuto per euristica").

La risoluzione si ripete da sola quando cambiano le regole (correzione dell'utente, nuove regole curate), ma solo per le clip con origine diversa da `manual`: una scelta manuale dell'utente non viene mai sovrascritta.

### 5.5 Identità del gioco

Un gioco ha un identificativo stabile, la **chiave**, che serve anche al server per riconoscere lo stesso gioco tra clip e dispositivi diversi:

| Origine | Chiave |
|---|---|
| Steam | `steam:<appid>` |
| Epic | `epic:<CatalogItemId>` |
| GOG | `gog:<gameID>` |
| Regole curate | `curated:<slug>`, con eventuali alias verso le chiavi dei launcher (ad esempio lo stesso gioco su Steam ed Epic) |
| Euristica, correzione con un nome nuovo | `local:<slug del nome>` |

Lo stesso gioco su Mac e su Windows ha la stessa chiave, anche se eseguibili e percorsi sono diversi. Nome visualizzato, slug, appid Steam e copertina sono attributi del gioco, non della clip.

## 6. Regole

### 6.1 Formato

Un unico formato per regole curate e regole dell'utente, pensato per essere condiviso in futuro (ADR 0023):

| Campo | Obbligatorio | Significato |
|---|---|---|
| `id` | Sì | Identificativo stabile della regola |
| `os` | Sì | `windows`, `linux` o `macos`: una regola vale su un solo OS |
| `kind` | Sì | `game` oppure `not_game` |
| `exe` | Sì | Nome dell'eseguibile, senza distinzione tra maiuscole e minuscole |
| `path` | No | Glob sul percorso, **relativo a radici note** e mai assoluto: `{steam_library}`, `{program_files}`, `{user_profile}`, `{local_appdata}`, `{appdata}`, oppure `*` |
| `title` | No | Espressione regolare sul titolo della finestra |
| `class` | No | Classe della finestra, esatta |
| `cmdline` | No | Espressione regolare sulla riga di comando; ammessa solo se `exe` è un host generico |
| `game` | Se `kind = game` | Chiave e nome del gioco (§5.5) |

Le espressioni regolari usano la sintassi del crate `regex`, che garantisce tempo lineare: una regola scaricata non può bloccare l'app con un'espressione patologica.

Se più regole della stessa fonte corrispondono, vince la più specifica, cioè quella con più condizioni; a parità, la più recente.

Esempio (Minecraft Java su Windows):
```
os: windows | exe: javaw.exe | path: {appdata}\.minecraft\* | title: ^Minecraft.* → curated:minecraft "Minecraft"
```

### 6.2 File delle regole curate

- Un file JSON con: versione dello schema, numero di versione crescente, data, elenco degli host generici, lista dei non giochi, nomi generici (§5.3), regole, giochi con i loro alias.
- **Incluso nell'installer** e **aggiornato periodicamente** (ADR 0022):
  - controllo all'avvio, se l'ultimo è di oltre 7 giorni fa, e poi ogni 7 giorni;
  - download dall'indirizzo pubblico del progetto (fissato in spec 13), con una richiesta che non contiene dati dell'utente;
  - verifica della **firma** con la chiave pubblica inclusa nell'app; scarto di file non firmati, con firma errata, con versione non superiore a quella in uso, oltre 5 MB o non conformi allo schema;
  - in caso di errore resta in uso la copia precedente, e il problema finisce nei log;
  - disattivabile nelle impostazioni, come tutte le chiamate esterne opzionali.
- Le regole curate vivono nel repository del progetto come file sorgente revisionabili; il file firmato si genera da lì (spec 13).

### 6.3 Regole dell'utente

Stanno nel database locale (spec 06) e restano sul PC che le ha create: non si sincronizzano nella v1 (ADR 0023). Si possono vedere, modificare ed eliminare da una sezione "Regole di rilevamento" nelle impostazioni.

## 7. Correzione da parte dell'utente

Dalla libreria, su una clip:

- **"Cambia gioco"**: l'utente sceglie un gioco esistente o scrive un nome nuovo. L'app:
  1. assegna il gioco alla clip con origine `manual`;
  2. crea una regola dell'utente dalla voce di timeline dominante della clip, cioè quella che ha deciso il gioco:
     - eseguibile specifico → `exe`, più `path` relativo se il nome dell'eseguibile è generico (`game.exe`, `launcher.exe`, `client.exe`, …);
     - host generico → `exe` più `title` (il titolo fino al primo numero o separatore, con i caratteri speciali protetti) ed eventualmente `cmdline`;
  3. mostra la regola creata, modificabile in un pannello "avanzate";
  4. propone "Applica anche alle altre clip con lo stesso eseguibile", che ripete la risoluzione sulle clip esistenti usando i loro `.json`.
- **"Non è un gioco"**: crea una regola `not_game` per l'eseguibile e risolve di nuovo la clip, che può diventare un altro gioco o "Desktop".

Se una clip non ha `.json`, la correzione assegna il gioco ma non crea alcuna regola.

## 8. Copertine

(ADR 0020)

- **Giochi con appid Steam:** immagine verticale (formato "library", 600×900) dal CDN di Steam, con ripiego sull'immagine orizzontale "header" se manca. Gli URL esatti si verificano in implementazione.
- **Altri giochi:** segnaposto generato localmente, con le iniziali del nome su un colore ricavato in modo deterministico dalla chiave del gioco, identico su app e web (componente in `packages/ui`).
- **Immagine dell'utente:** si può assegnare a qualsiasi gioco e ha la precedenza.
- Le copertine scaricate vanno in cache in `app_data_dir/covers`, e vengono scaricate una sola volta per gioco e riscaricate solo su richiesta.
- Il download da Steam si può disattivare; da disattivato si usano solo segnaposto e immagini dell'utente.
- Come il server ottiene le copertine per la web app è definito nelle spec 06 e 10.

## 9. Requisiti non funzionali

- **Anti-cheat** (brief §8): l'unico handle aperto su un processo di gioco è `PROCESS_QUERY_LIMITED_INFORMATION`, chiuso subito dopo l'uso; nessuna lettura di memoria; riga di comando solo per gli host generici; VERSIONINFO letta dal file su disco; nessun hook, neppure gli eventi di accessibilità: il primo piano si campiona. Elenco completo delle API in spec 12.
- **Costo:** campionamento e timeline sotto lo 0,1 % della CPU (incluso nel budget del recorder, spec 02 §7.2). Risoluzione di una clip nell'app sotto 50 ms; risoluzione di 1000 clip esistenti sotto 10 s.
- **Privacy:** titoli delle finestre, elenco dei processi e righe di comando restano nel `.json` locale e non vanno mai al server (spec 01 §9). Al server va solo l'identità del gioco: chiave, nome, appid Steam.
- **Robustezza:** un manifest illeggibile, un launcher assente o un file di regole corrotto non impediscono la risoluzione: si saltano o si usa la copia precedente.

## 10. Casi limite

| Caso | Comportamento |
|---|---|
| Alt-tab su Discord prima della hotkey | Vince il gioco rimasto più a lungo in primo piano (§5.1) |
| Launcher in primo piano prima che parta il gioco | Il launcher è nella lista dei non giochi; vince il gioco |
| Clip che attraversa due giochi | Vince quello rimasto più a lungo in primo piano |
| Gioco in finestra, non a schermo intero, senza manifest né regole | Non riconosciuto dall'euristica: "Desktop" o il gioco in esecuzione (§5.1); risolvibile con una correzione |
| Programma a schermo intero che non è un gioco (editor 3D, video) | Può essere riconosciuto come gioco dall'euristica: si risolve con "Non è un gioco" |
| Gioco avviato come amministratore | `PROCESS_QUERY_LIMITED_INFORMATION` è normalmente concesso anche verso processi elevati; se negato, ripiego sul nome dell'eseguibile (§2.1) |
| Più istanze dello stesso gioco | Stesso gioco, nessuna ambiguità |
| PID riutilizzato da un altro processo | Distinto dall'ora di avvio del processo (§2.1) |
| Emulatori (un eseguibile, molti giochi) | Riconosciuti come l'emulatore, salvo regole sul titolo della finestra; i nomi dei singoli giochi sono fuori scope |
| Stesso gioco installato su Steam ed Epic | Due chiavi diverse, unificate solo se le regole curate le collegano con un alias |

## 11. Criteri di accettazione

Su Windows 11, con un insieme di riferimento che comprende almeno: un gioco Steam, un gioco Epic, un gioco GOG, un gioco Xbox/Game Pass, Minecraft Java, un gioco Battle.net o Riot, un gioco senza launcher né regole:

1. Ogni gioco dell'insieme, eccetto quello senza launcher né regole, viene riconosciuto con il nome corretto, senza interventi.
2. Il gioco senza launcher né regole, a schermo intero, viene riconosciuto dall'euristica con un nome leggibile, mai "Runtime" o simili.
3. Una clip di 60 s con 50 s di gioco e 10 s finali su Discord risulta del gioco.
4. Una clip di solo desktop, senza giochi in esecuzione, risulta "Desktop".
5. Dopo "Cambia gioco" su una clip di un gioco riconosciuto male, la clip successiva dello stesso gioco viene riconosciuta senza interventi.
6. "Applica anche alle altre clip" corregge le clip esistenti con lo stesso eseguibile, eccetto quelle già scelte a mano.
7. Ispezionando gli handle del recorder (ad esempio con Process Explorer) durante una partita, sul processo del gioco non c'è nessun handle, o al massimo un handle con `PROCESS_QUERY_LIMITED_INFORMATION`.
8. La riga di comando viene letta solo per i processi elencati come host generici (verificato nei log a livello `debug`).
9. Un file di regole curate alterato di un byte, o con firma di un'altra chiave, viene scartato e resta in uso la copia precedente.
10. Senza rete, o con l'aggiornamento delle regole disattivato, il rilevamento funziona con la copia inclusa nell'installer.
11. I dati inviati al server per una clip contengono solo chiave, nome e appid del gioco; nessun titolo di finestra né nome di processo.

## 12. Linux e macOS (abbozzo)

Da dettagliare prima della v1.1 e della v1.2.

- **Linux X11:** `_NET_ACTIVE_WINDOW` → `_NET_WM_PID` → `/proc/<pid>/exe`; titolo e classe della finestra (`WM_CLASS`).
- **Linux Wayland:** nessuna API standard per la finestra attiva. Si usano l'elenco dei processi in `/proc` e le variabili `SteamAppId` / `STEAM_COMPAT_APP_ID` da `/proc/<pid>/environ` per i giochi Steam e Proton (lettura consentita solo sui processi dell'utente, nessun accesso alla memoria). La regola del "più a lungo in primo piano" diventa "più a lungo in esecuzione" dove il primo piano non è disponibile.
- **macOS:** `NSWorkspace.frontmostApplication` (bundle ID, percorso), `CFBundleName` al posto di VERSIONINFO.
- I manifest di Steam esistono anche su Linux e macOS; le regole usano gli stessi campi con `os` diverso.

## 13. Fuori scope

- Condivisione delle regole tra dispositivi o utenti (dopo la v1, ADR 0023).
- IGDB o altre fonti di copertine con credenziali (ADR 0020).
- Copia della lista dei giochi di Discord (ADR 0021).
- Nomi dei singoli giochi negli emulatori.
- Unione manuale di due giochi in uno dalla UI (gli alias si gestiscono nelle regole curate).
- Eventi di gioco per l'auto-clip (roadmap fase 9; solo da integrazioni ufficiali, brief §8).
