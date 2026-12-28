# 0023 — Regole di rilevamento condivise: dopo la v1

- **Stato:** accettata
- **Data:** 2026-12-28
- **Domanda chiusa:** Q11

## Contesto

Le correzioni dell'utente creano regole di rilevamento (spec 04). Si potrebbero sincronizzare tra i PC dello stesso utente, o condividere con tutti gli utenti dell'istanza tramite il server.

## Opzioni considerate

1. Nessuna condivisione nella v1: le regole personali restano sul PC che le ha create.
2. Sincronizzazione solo tra i dispositivi dello stesso utente.
3. Condivisione con tutti gli utenti dell'istanza, a priorità inferiore alle regole personali.

## Decisione

Opzione 1.

## Conseguenze

- Nessuna API né sync delle regole nella v1.
- Il formato delle regole è già pronto per entrambe le varianti future: campo `os` per regola, percorsi relativi a radici note e mai assoluti, identificativo stabile del gioco (spec 04).
- Le regole curate scaricate periodicamente (ADR 0022) coprono nel frattempo la maggior parte dei giochi nuovi.
- Le varianti 2 e 3 restano tra gli extra della roadmap (fase 9).
