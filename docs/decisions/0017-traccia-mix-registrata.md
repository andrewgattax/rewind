# 0017 — Con le tracce separate, la prima traccia è un mix registrato

- **Stato:** accettata
- **Data:** 2026-12-19
- **Domanda chiusa:** Q5
- **Modifica:** ADR 0006 (contenuto delle tracce separate) e brief §9, §10 (versione share generata dal server).

## Contesto

Browser, embed e molti player riproducono solo la prima traccia audio di un MP4. Con le tracce separate di ADR 0006 (1 sistema, 2 microfono), una clip condivisa farebbe sentire solo il gioco. Il brief proponeva di far generare al server una "versione share" con audio mixato.

## Opzioni considerate

1. Due tracce separate più una versione share mixata generata dal server.
2. Una traccia mix registrata dal recorder come prima traccia, seguita dalle tracce separate.

## Decisione

Opzione 2. Con le tracce separate attive l'MP4 ha tre tracce: **1 mix** (predefinita), **2 sistema**, **3 microfono**. In modalità traccia unica resta solo il mix.

## Conseguenze

- La prima traccia è sempre il mix: la clip suona giusta ovunque, anche trascinata direttamente su Discord o aperta in un player qualsiasi.
- Il server non genera alcuna versione share: serve e scarica l'originale così com'è (spec 10). Il brief è aggiornato di conseguenza (§9, §10).
- Il recorder codifica sempre le tre tracce nel buffer quando il microfono è attivo, e la modalità sceglie solo cosa scrivere al salvataggio (spec 03 §2.3).
- Costo: un encoder AAC in più, trascurabile in CPU, e circa l'1 % di dimensione in più per le clip a tracce separate.
- Il mix registrato riflette i guadagni impostati al momento della registrazione; per un mix diverso, il player usa le tracce 2 e 3 (spec 05).
