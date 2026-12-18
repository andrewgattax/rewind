# 0009 — Solo l'app scrive nella libreria; il recorder scrive file

- **Stato:** accettata
- **Data:** 2026-12-18

## Contesto

Una clip salvata dal recorder deve entrare nella libreria locale (SQLite) senza mai andare persa, anche se l'app in quel momento non risponde.

## Opzioni considerate

1. Il recorder scrive il video e un file JSON di metadati grezzi accanto, poi notifica l'app; l'app è l'unico processo che scrive nel database e importa anche i file che trova all'avvio.
2. Il recorder inserisce direttamente la clip nel database.

## Decisione

Opzione 1. Il contratto tra recorder e app sulle clip è nella spec 01 §6.2: `.mp4.part` → `.json` → rinomina atomica in `.mp4` → evento `clip_saved`.

## Conseguenze

- Un solo scrittore sul database: nessuna contesa tra processi, migrazioni gestite solo dall'app.
- Il recorder non dipende dallo schema del database.
- Il file `.json` è immutabile e contiene solo fatti della registrazione; permette di ricostruire la libreria se il database va perso.
- L'app deve saper importare clip "orfane" all'avvio.
