# 0022 — Regole curate aggiornate con un download periodico firmato

- **Stato:** accettata
- **Data:** 2026-12-28

## Contesto

Le regole curate (brief §7.3, fonte 2) associano eseguibili e finestre ai giochi. Escono giochi nuovi di continuo, e aspettare un aggiornamento dell'app per riconoscerli è lento.

## Opzioni considerate

1. Regole incluse nell'installer, aggiornate solo con l'app.
2. Regole incluse nell'installer e aggiornate con un download periodico dal repository del progetto, con verifica della firma.

## Decisione

Opzione 2.

## Conseguenze

- L'installer contiene sempre una copia delle regole, usata finché un download non riesce e come riserva se il file scaricato è invalido.
- Il file scaricato è firmato con una chiave del progetto; l'app contiene solo la chiave pubblica e scarta file non firmati, con firma errata o più vecchi di quello in uso.
- È una chiamata esterna in più: elencata, disattivabile, senza dati dell'utente nella richiesta (spec 00 §6).
- La sorgente del download deve essere pubblicamente accessibile: dove pubblicare il file (ad esempio un asset di un rilascio GitHub) e come gestire la chiave di firma si definisce in spec 13.
