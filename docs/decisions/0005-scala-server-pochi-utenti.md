# 0005 — Scala del server: un'istanza per pochi utenti

- **Stato:** accettata
- **Data:** 2026-12-18

## Contesto

Il carico atteso fissa i requisiti non funzionali del server (D12: Go, SQLite, NAS) e il peso di funzioni come elenco utenti, quote e coda di elaborazione.

## Opzioni considerate

1. Fino a circa 50 utenti (gruppo di amici).
2. Da 1 a 10 utenti (l'autore e pochi altri).
3. Qualche centinaio di utenti (piccola community).

## Decisione

Opzione 2. Un'istanza del server è dimensionata per **1–10 utenti** su un singolo NAS.

## Conseguenze

- Nessun requisito di scalabilità orizzontale, alta disponibilità o code distribuite: un processo, un file SQLite, un worker FFmpeg alla volta.
- Elenco utenti e profili restano nella v1 (§5.5, §9 del brief) ma senza ricerca né funzioni avanzate di navigazione; la paginazione delle API resta, perché il numero di clip cresce comunque nel tempo.
- I requisiti di sicurezza **non** si alleggeriscono: il server può essere esposto su Internet tramite Caddy (D16), quindi valgono protezione del login, limiti sugli upload e hardening (spec 07, 08, 12).
- Gli obiettivi di performance del server si misurano su questo carico (spec 14).
