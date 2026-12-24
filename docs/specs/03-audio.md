# 03 — Audio

- **Stato:** approvata
- **Fonte:** [`PROJECT_BRIEF.md`](../../PROJECT_BRIEF.md) §5.1, §5.2, §9
- **Decisioni:** [0006](../decisions/0006-tracce-audio-separate-opzionali.md), [0016](../decisions/0016-codec-audio-aac.md), [0017](../decisions/0017-traccia-mix-registrata.md), [0018](../decisions/0018-microfono-scelto-al-primo-avvio.md), [0019](../decisions/0019-audio-per-processo-dopo-v1.md)
- **Verifiche:** documentazione Core Audio / WASAPI (repository MicrosoftDocs/win32, dicembre 2026): loopback con buffering a eventi supportato da Windows 10 1703

## 1. Scopo

Definire la pipeline audio del recorder: cattura dell'audio di sistema e del microfono, elaborazione (guadagni, noise gate, mix), codifica, tracce nel file, sincronizzazione con il video. Definire anche le impostazioni audio e il comportamento quando i dispositivi cambiano.

La v1 è solo Windows (ADR 0004); Linux e macOS sono abbozzati nel §11.

## 2. Sorgenti e tracce

### 2.1 Sorgenti

| Sorgente | Cosa cattura | API (Windows) |
|---|---|---|
| **Sistema** | Tutto ciò che il PC riproduce sul dispositivo di uscita scelto: gioco, chat vocale, musica | WASAPI in modalità condivisa, loopback sull'endpoint di render |
| **Microfono** | Il dispositivo di ingresso scelto | WASAPI in modalità condivisa, cattura sull'endpoint di capture |

La sorgente di sistema cattura l'intero dispositivo di uscita. La cattura del solo audio del gioco è rinviata a dopo la v1 (ADR 0019).

### 2.2 Tracce nel file

| Modalità | Tracce audio nell'MP4 |
|---|---|
| **Traccia unica** (default) | 1. Mix (sistema + microfono) |
| **Tracce separate** | 1. Mix (predefinita) · 2. Sistema · 3. Microfono |

- La traccia 1 è **sempre il mix**, in entrambe le modalità (ADR 0017). Così qualunque player, browser o embed, che riproduce solo la prima traccia, fa sentire gioco e voce insieme, e il server non deve generare versioni alternative.
- **Senza microfono** (nessun dispositivo scelto) la clip ha sempre una sola traccia, che contiene solo il sistema: le tracce separate non avrebbero nulla da separare.
- Nomi delle tracce nel contenitore: "Mix", "Sistema", "Microfono"; lingua non specificata; la traccia 1 ha la disposizione `default`.

### 2.3 Codifica sempre completa, scelta al salvataggio

Quando il microfono è attivo, il recorder codifica **sempre tutte e tre le tracce** (mix, sistema, microfono) nel replay buffer, qualunque sia la modalità. La modalità decide solo quali tracce il salvataggio scrive nel file.

Effetti:
- cambiare modalità ha effetto subito, anche sul contenuto già nel buffer, senza ricreare nulla;
- il costo è di due encoder AAC in più, trascurabile in CPU (§8) e pochi MB di RAM per minuto di buffer.

## 3. Formato interno ed elaborazione

### 3.1 Formato di lavoro

Ogni sorgente viene convertita appena catturata nel formato di lavoro comune: **48 kHz, float a 32 bit**, stereo per il sistema e mono per il microfono. Ricampionamento e downmix (ad esempio da 7.1 a stereo, o da un microfono stereo a mono) avvengono con libswresample.

### 3.2 Catena di elaborazione

```
 Sistema ───▶ conversione ─────────────────────▶ guadagno S ──┬───────────────────────────▶ encoder "Sistema"
                                                              │
                                                              ├──▶ somma ─▶ limiter ─────▶ encoder "Mix"
                                                              │      ▲
 Microfono ─▶ conversione ─▶ noise gate ─▶ guadagno M ────────┼──────┘
                                                              └───────────────────────────▶ encoder "Microfono"
```

- **Guadagno** per sorgente, in dB da −40 a +12, più "muto". Si applica allo stesso modo alla traccia singola e al mix.
- **Noise gate** solo sul microfono, prima del guadagno (§3.3).
- **Mix:** somma dei due segnali dopo i rispettivi guadagni; il microfono, mono, va al centro dell'immagine stereo.
- **Limiter** solo sul mix: un limitatore morbido con soglia a −1 dBFS evita la distorsione quando gioco e voce si sommano. Le tracce separate non lo attraversano, così restano fedeli alla sorgente.

### 3.3 Noise gate

Silenzia il microfono finché il livello resta sotto la soglia (brief §5.1).

| Parametro | Default | Intervallo | Significato |
|---|---|---|---|
| Attivo | Sì | Sì / no | |
| Soglia di apertura | −45 dBFS | −70 … −10 dBFS | Livello sopra cui il microfono passa |
| Isteresi | 4 dB | fisso | Il gate si richiude solo sotto soglia − 4 dB, per evitare aperture e chiusure rapide sul bordo |
| Attack | 5 ms | 1 … 50 ms | Tempo di apertura |
| Hold | 200 ms | 0 … 1000 ms | Tempo minimo di apertura dopo l'ultimo superamento della soglia |
| Release | 150 ms | 10 … 1000 ms | Tempo di chiusura |

- Il livello si misura in RMS su finestre di 10 ms.
- Chiuso significa attenuato di almeno 60 dB, non tagliato di colpo: le transizioni seguono attack e release, per non produrre clic.
- La UI mostra soglia e attivo/disattivo; attack, hold e release stanno in una sezione "avanzate".
- La schermata delle impostazioni mostra un indicatore di livello in tempo reale con la soglia sovrapposta, tramite l'evento `levels` (spec 01 §5.5).

### 3.4 Codifica

(ADR 0016)

| Traccia | Codec | Canali | Bitrate |
|---|---|---|---|
| Mix | AAC-LC, 48 kHz | Stereo | 160 kbit/s |
| Sistema | AAC-LC, 48 kHz | Stereo | 160 kbit/s |
| Microfono | AAC-LC, 48 kHz | Mono | 96 kbit/s |

Encoder AAC nativo di FFmpeg (licenza LGPL; `libfdk_aac` è escluso perché non distribuibile). Ogni pacchetto AAC (1024 campioni, circa 21,3 ms) entra nel replay buffer con il suo timestamp QPC (spec 02 §3.1).

## 4. Cattura (Windows)

### 4.1 Sistema (loopback)

- Client WASAPI in modalità condivisa sull'endpoint di render scelto, con `AUDCLNT_STREAMFLAGS_LOOPBACK` e buffering a eventi (supportato da Windows 10 1703).
- **Silenzio:** quando nulla viene riprodotto, il loopback non consegna pacchetti. Il recorder confronta la posizione QPC di ogni pacchetto (`IAudioCaptureClient::GetBuffer`) con il tempo trascorso e **inserisce silenzio** per coprire ogni intervallo vuoto, così la traccia resta continua e allineata. Lo stesso vale per i pacchetti marcati `AUDCLNT_BUFFERFLAGS_SILENT` o con discontinuità.

### 4.2 Microfono

- Client WASAPI in modalità condivisa sull'endpoint di capture scelto, con buffering a eventi.
- Ruolo `eConsole`, categoria di stream non di comunicazione: aprire il microfono **non deve attivare l'attenuazione automatica** degli altri suoni di Windows.
- Windows mostra l'indicatore "microfono in uso" finché il recorder registra con il microfono attivo. È il comportamento atteso, e il primo avvio lo spiega (§6).

### 4.3 Dispositivi

- **"Predefinito di sistema"** è un valore a sé, per entrambe le sorgenti: il recorder segue i cambi del dispositivo predefinito di Windows (`IMMNotificationClient`), riaprendo la cattura sul nuovo dispositivo.
- Un dispositivo scelto esplicitamente è identificato dall'ID dell'endpoint, stabile tra i riavvii.
- L'elenco dei dispositivi arriva all'app tramite `enumerate`, con nome, ID e se è il predefinito; i cambi arrivano con l'evento `devices_changed` (spec 01 §5).

### 4.4 Thread

Un thread di cattura per sorgente, registrato in MMCSS (task "Audio"), che si limita a leggere i pacchetti e passarli avanti. Conversione, elaborazione e codifica avvengono in un thread di elaborazione audio separato, a priorità superiore al normale, che consuma blocchi di 10 ms.

## 5. Sincronizzazione audio/video

### 5.1 Orologio comune

Tutto è riferito a QPC, come il video (spec 02 §7.3):
- ogni pacchetto WASAPI riporta la posizione QPC del suo primo campione;
- il recorder costruisce per ogni sorgente una linea temporale continua in campioni a 48 kHz, ancorata a QPC, colmando i buchi con silenzio (§4.1);
- il mix somma campioni con lo stesso istante QPC: se una sorgente è in ritardo nella consegna, il mix aspetta fino a 100 ms, poi procede trattando i campioni mancanti come silenzio.

### 5.2 Deriva degli orologi

L'orologio di campionamento di una scheda audio non coincide esattamente con QPC: una differenza di 50–100 ppm vale 30–60 ms su 10 minuti. Il recorder misura di continuo lo scarto tra campioni ricevuti e tempo QPC trascorso, e lo compensa con piccole variazioni del rapporto di ricampionamento (`swr_set_compensation`), inaudibili. Lo scarto non deve mai superare 10 ms.

### 5.3 Taglio al salvataggio

La clip inizia sul keyframe video scelto (spec 02 §4.1), all'istante T₀.
- L'audio deve partire esattamente a T₀. Il salvataggio include il pacchetto AAC che contiene T₀ e quello precedente come **pre-roll**: senza il pacchetto precedente, il primo pacchetto non si decodifica correttamente (l'AAC sovrappone i blocchi adiacenti). La parte prima di T₀ viene esclusa dalla riproduzione con una edit list nel contenitore MP4.
- Alla fine, l'audio si ferma all'ultimo pacchetto che inizia prima della fine del video.

## 6. Primo avvio e microfono

(ADR 0018)

- Al primo avvio l'app mostra una schermata dedicata: "Vuoi registrare anche il microfono?", con l'elenco dei microfoni, un indicatore di livello per provarli e l'opzione "Nessuno".
- La stessa schermata spiega che nella modalità di default la voce finisce mescolata al gioco e non si potrà togliere dopo, a meno di attivare le tracce separate. Spiega anche che Windows mostrerà l'icona del microfono in uso.
- Se l'utente chiude la schermata senza scegliere, il microfono resta su "Nessuno".
- La scelta si cambia in qualunque momento dalle impostazioni.

## 7. Impostazioni

| Impostazione | Valori | Default | Applicazione |
|---|---|---|---|
| Dispositivo di uscita (sistema) | Predefinito di sistema, o un dispositivo | Predefinito di sistema | A caldo: riapre la cattura, il buffer resta |
| Microfono | Nessuno, predefinito di sistema, o un dispositivo | Scelto al primo avvio; altrimenti nessuno | A caldo (§9) |
| Guadagno sistema | −40 … +12 dB, muto | 0 dB | A caldo |
| Guadagno microfono | −40 … +12 dB, muto | 0 dB | A caldo |
| Noise gate | §3.3 | Attivo, −45 dBFS | A caldo |
| Tracce separate | Sì / no | No | A caldo, anche sul contenuto già nel buffer (§2.3) |

Nessuna impostazione audio ricrea la pipeline video né svuota il buffer video.

## 8. Requisiti non funzionali

- **CPU:** cattura, elaborazione e codifica di tre tracce sotto lo 0,5 % della CPU totale sul PC di riferimento della spec 14 (incluso nel budget complessivo del recorder, spec 02 §7.2).
- **RAM:** circa 3 MB per minuto di buffer con tre tracce.
- **Sincronizzazione:** scarto audio/video entro ±20 ms in qualunque punto di una clip, anche di 10 minuti registrata dopo ore di attività.
- **Continuità:** nessun buco né salto nelle tracce: ogni intervallo senza dati diventa silenzio della durata esatta.
- **Qualità:** nessun clic all'inizio della clip né alle aperture e chiusure del noise gate; nessuna distorsione nel mix con entrambe le sorgenti a 0 dBFS (limiter).
- **Privacy:** il microfono si attiva solo per scelta esplicita (§6). Con il microfono su "Nessuno" il recorder non apre alcun endpoint di capture.

## 9. Casi limite ed errori

| Evento | Reazione |
|---|---|
| Dispositivo scelto scollegato | Silenzio su quella sorgente, `warning` (`audio_device_lost`) con nome; quando il dispositivo torna, la cattura riprende da sola. Con "Predefinito di sistema" si passa al nuovo predefinito. |
| Accesso al microfono negato dalle impostazioni privacy di Windows | `warning` (`mic_access_denied`): l'app spiega dove abilitare "Consenti alle app desktop di accedere al microfono". La registrazione continua senza microfono. |
| Dispositivo usato in modalità esclusiva da un'altra applicazione | Silenzio e `warning` finché il dispositivo non torna disponibile. |
| Cambio del formato del dispositivo (frequenza, canali) | La cattura si riapre e la conversione si adatta; il formato di lavoro, e quindi le tracce, non cambiano. |
| Cuffie Bluetooth: scegliere il loro microfono le fa passare al profilo "vivavoce", con audio di sistema di bassa qualità | Comportamento di Windows, non evitabile dal recorder: la schermata del microfono lo segnala quando il dispositivo scelto è Bluetooth. |
| Microfono attivato o disattivato a registrazione in corso | Le tracce mix e microfono del buffer contengono silenzio per il tratto senza microfono. Se nel tratto salvato il microfono non era mai attivo, la clip ha una sola traccia (§2.2). |
| Nessun dispositivo di uscita presente | La sorgente di sistema produce silenzio; `warning` una volta per sessione. |

## 10. Criteri di accettazione

Su Windows 11, con il PC di riferimento della spec 14:

1. In modalità traccia unica la clip ha esattamente una traccia audio AAC 48 kHz stereo con gioco e voce; in modalità tracce separate ne ha tre ("Mix", "Sistema", "Microfono"), con "Mix" come predefinita. Verificato con `ffprobe`.
2. La stessa clip a tracce separate, trascinata direttamente in una chat di Discord e aperta in un browser, fa sentire gioco e voce insieme.
3. Cambiando modalità e salvando subito, la clip riflette la nuova modalità anche per il contenuto registrato prima del cambio.
4. Test di sincronizzazione con un segnale lampo + bip sullo schermo: scarto entro ±20 ms all'inizio e alla fine di una clip di 10 minuti, salvata dopo 2 ore di registrazione continua.
5. Con nessun suono in riproduzione per 30 s nel mezzo della clip, la traccia sistema contiene 30 s di silenzio e la sincronizzazione dopo il silenzio rispetta il criterio 4.
6. Con il noise gate attivo e la soglia predefinita, il rumore di fondo di una stanza silenziosa non apre il gate; una voce a volume normale lo apre senza tagliare l'inizio delle parole.
7. Gioco e voce entrambi al massimo producono un mix senza campioni oltre −1 dBFS.
8. Scollegando e ricollegando le cuffie USB scelte come uscita, la registrazione continua, la sorgente di sistema riprende da sola e il buffer video non viene svuotato.
9. Con il microfono su "Nessuno", nessun indicatore di microfono in uso compare in Windows.
10. Aprire il microfono nel recorder non abbassa il volume degli altri suoni di Windows.
11. Ogni clip inizia senza clic: nessun picco anomalo nei primi 50 ms delle tracce.

## 11. Linux e macOS (abbozzo)

Da dettagliare e verificare prima della v1.1 e della v1.2.

- **Linux (v1.1):** PipeWire per entrambe le sorgenti: sorgente "monitor" del sink scelto per il sistema, sorgente di ingresso per il microfono. Stessa catena di elaborazione e stessa sincronizzazione sull'orologio di PipeWire riportato all'orologio monotono del recorder.
- **macOS (v1.2):** audio di sistema da ScreenCaptureKit (globale); per scegliere il dispositivo di uscita si valutano i Core Audio taps (macOS 14.2+). Microfono con AVFoundation o Core Audio, e permesso del microfono gestito dall'app.

Catena di elaborazione, mix, encoder e taglio sono in `recorder-core`, comuni a tutti gli OS e testabili con sorgenti sintetiche.

## 12. Interfacce interne (crate `recorder-core`)

| Trait / componente | Responsabilità |
|---|---|
| `AudioSource` (trait di piattaforma) | Apre un dispositivo, consegna blocchi di campioni con timestamp sull'orologio comune, segnala discontinuità, perdita e cambi di formato |
| `AudioDeviceProvider` (trait di piattaforma) | Elenca i dispositivi, indica i predefiniti, notifica i cambi |
| Elaborazione (codice comune) | Conversione, compensazione della deriva, noise gate, guadagni, mix, limiter |
| Encoder audio (codice comune) | AAC tramite libavcodec, pacchetti con timestamp verso il replay buffer |

## 13. Fuori scope

- Cattura del solo audio del gioco o di applicazioni specifiche (dopo la v1, ADR 0019).
- Push-to-talk: richiederebbe di leggere lo stato della tastiera oltre `RegisterHotKey`; il noise gate copre il caso d'uso.
- Più di un microfono, o più di un dispositivo di uscita.
- Effetti sul microfono oltre al noise gate (soppressione del rumore, compressore, equalizzatore).
- Audio surround nelle clip: tutto è stereo (mix e sistema) o mono (microfono).
- Codec audio diversi da AAC (ADR 0016).
