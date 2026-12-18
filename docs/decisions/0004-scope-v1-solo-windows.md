# 0004 — La v1 dell'app desktop è solo Windows

- **Stato:** accettata
- **Data:** 2026-12-18

## Contesto

Il §1 del brief chiede un'app multipiattaforma, il §2.6 fissa la priorità Windows → Linux → macOS e la roadmap (§15) mette Linux e macOS nelle fasi 7 e 8. Serve definire cosa si intende per v1.

## Opzioni considerate

1. v1 solo Windows (fasi 1–6); Linux e macOS in rilasci successivi.
2. v1 Windows + Linux.
3. v1 su tutte e tre le piattaforme.

## Decisione

Opzione 1. La **v1** è il prodotto completo delle fasi 1–6 della roadmap con l'app desktop **solo su Windows**: recorder, app desktop, server, sync, web app. Linux è la **v1.1**, macOS la **v1.2**.

## Conseguenze

- Le spec descrivono tutte e tre le piattaforme, ma i criteri di accettazione della v1 valgono solo su Windows; le parti Linux e macOS sono marcate come v1.1 e v1.2.
- L'architettura resta multipiattaforma dal primo giorno: codice di piattaforma dietro trait di `recorder-core` e `#[cfg(target_os)]`, il resto del workspace compila su Linux e macOS anche in v1.
- Server e web app non dipendono dalla piattaforma del client e fanno parte della v1.
- Il frontend Tauri non deve usare API specifiche di Windows fuori dal backend Rust.
