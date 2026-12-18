# 0002 — Commenti, like e follow fuori dalla v1

- **Stato:** accettata
- **Data:** 2026-12-18
- **Domanda chiusa:** Q15

## Contesto

Il brief prevede funzioni social minime: elenco utenti, profilo con le clip pubbliche, link di condivisione (§5.5, §9). La Q15 chiede se commenti, like e follow vadano esclusi per sempre o rinviati.

## Opzioni considerate

1. Fuori dalla v1, possibili in futuro.
2. Fuori per sempre, dichiarati non-obiettivo.
3. Solo i like nella v1.

## Decisione

Opzione 1. Commenti, like e follow non fanno parte della v1 e non vengono progettati ora.

## Conseguenze

- Le spec non definiscono endpoint, tabelle o UI per queste funzioni.
- Il modello dati usa ID stabili per utenti e clip, così una futura aggiunta non richiede di migrare quelli esistenti; nessun'altra predisposizione.
- La discussione sulle clip resta dove già avviene (Discord, tramite i link di share).
