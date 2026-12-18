# 0008 — Il recorder vive solo finché vive l'app

- **Stato:** accettata
- **Data:** 2026-12-18

## Contesto

Con il recorder in un processo separato (ADR 0007) bisogna decidere cosa succede se l'app termina in modo anomalo.

## Opzioni considerate

1. Il recorder si chiude con l'app; l'app è l'unico supervisore e lo riavvia se cade.
2. Il recorder sopravvive e l'app, ripartendo, si ricollega.

## Decisione

Opzione 1. L'app avvia, controlla, riavvia e chiude il recorder. Se l'app muore, il recorder termina: su Windows tramite un Job Object con `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`, su tutti gli OS uscendo alla chiusura di stdin.

## Conseguenze

- Nessun processo orfano che tiene occupate GPU, encoder e dispositivi audio.
- Nessuna logica di riaggancio né di scoperta di un'istanza già attiva.
- Il contenuto del buffer in RAM si perde se l'app cade; le clip già salvate non sono coinvolte.
- L'app lancia il recorder direttamente da Rust, non tramite il plugin shell, il cui Job Object non imposta il flag necessario (verificato sui sorgenti di `tauri-plugin-shell` 2.6).
