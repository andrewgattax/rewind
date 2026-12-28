# 0021 — Nessuna copia della lista di Discord: euristica per i giochi sconosciuti

- **Stato:** accettata
- **Data:** 2026-12-28
- **Modifica:** il brief (§7.3, fonte 4) proponeva una copia locale della lista dei "giochi rilevabili" di Discord.

## Contesto

La lista dei giochi rilevabili di Discord non è documentata. Ridistribuirla nel repository e nell'installer può violare i termini di Discord e obbliga a mantenere dati di terzi.

## Opzioni considerate

1. Nessuna copia della lista. Per i giochi non coperti da launcher e regole curate, un'euristica: un'applicazione a schermo intero in primo piano che usa la GPU è trattata come gioco, con il nome ricavato da VERSIONINFO.
2. Copia locale della lista inclusa nelle regole curate, aggiornata a ogni rilascio.

## Decisione

Opzione 1.

## Conseguenze

- Nessun dato di terzi nel progetto.
- I segnali dell'euristica (stato di schermo intero e uso della GPU per processo) si leggono senza aprire handle sul processo del gioco (spec 04).
- La copertura dei giochi fuori dai launcher dipende di più da regole curate, euristica e correzioni dell'utente.
