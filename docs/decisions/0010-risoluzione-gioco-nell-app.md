# 0010 — Il recorder raccoglie dati grezzi, l'app risolve il gioco

- **Stato:** accettata
- **Data:** 2026-12-18

## Contesto

Il gioco di una clip si ricava dalla timeline del primo piano (brief §7.2) applicando regole utente, regole curate, manifest dei launcher e altre fonti (§7.3).

## Opzioni considerate

1. Il recorder registra solo dati grezzi (eseguibile, percorso, titolo e classe della finestra, orari); l'app applica regole e fonti.
2. Il recorder conosce le regole e scrive direttamente il gioco nella clip.

## Decisione

Opzione 1. Il crate `game-detect` ha un modulo `probe`, usato dal recorder per campionare, e un modulo `resolve`, usato dall'app.

## Conseguenze

- Regole e loro aggiornamenti stanno in un solo processo; il recorder resta minimo.
- Una regola creata correggendo una clip si può riapplicare alle clip già salvate, perché i dati grezzi restano nel loro file `.json`.
- I dati grezzi includono titoli di finestre potenzialmente personali: restano in locale e non vanno mai al server (spec 01 §9).
