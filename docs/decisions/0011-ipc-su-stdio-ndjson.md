# 0011 — IPC tra app e recorder su stdin/stdout in NDJSON

- **Stato:** accettata
- **Data:** 2026-12-18
- **Modifica:** il brief (§4.1) proponeva named pipe su Windows e socket Unix su Linux e macOS.

## Contesto

L'app lancia il recorder come processo figlio e ne è l'unico interlocutore (ADR 0007, 0008). I messaggi sono pochi e piccoli: comandi, risposte, eventi di stato, statistiche periodiche. Nessun dato multimediale attraversa il canale.

## Opzioni considerate

1. **stdin/stdout del recorder**, un messaggio JSON per riga (NDJSON).
2. **Named pipe / socket Unix** (ad esempio con il crate `interprocess`), come nel brief.
3. Formato binario (bincode, protobuf) su uno dei due trasporti.

## Decisione

Opzione 1.

Motivi tecnici rispetto al brief:
- le pipe anonime di stdin/stdout esistono solo tra i due processi: niente nomi da generare, niente DACL da impostare sulla named pipe (quella di default concede lettura a Everyone), niente verifica del PID del client;
- la chiusura di stdin segnala al recorder la morte dell'app su ogni OS, che è il meccanismo richiesto dall'ADR 0008;
- stesso codice su Windows, Linux e macOS;
- JSON è leggibile nei log e sufficiente per poche decine di messaggi al secondo.

## Conseguenze

- Nel recorder stdout è riservato al protocollo: log e output di librerie native vanno su file o su stderr. Una riga non valida è un errore di protocollo.
- Il recorder scrive su stdout da un thread dedicato con coda limitata, così una pipe piena non blocca mai cattura e salvataggio.
- Il recorder non è controllabile da altri processi. Se in futuro servisse (ad esempio un comando da riga di comando per le hotkey su Wayland), quel comando passerà dall'app.
- Se un giorno il canale dovesse trasportare dati voluminosi, si potrà cambiare trasporto senza toccare i tipi dei messaggi definiti nel crate `ipc`.
