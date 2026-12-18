# 0001 — Decisioni iniziali del brief (D1–D16)

- **Stato:** accettata
- **Data:** 2026-12-18

## Contesto

Prima della fase 0 c'è stata una discussione preliminare, raccolta in [`PROJECT_BRIEF.md`](../../PROJECT_BRIEF.md). Le decisioni prese in quella fase sono elencate nel §3 del brief, con la loro motivazione.

## Decisione

Le decisioni D1–D16 del §3 del brief sono adottate così come sono scritte lì. Questo ADR non le ripete: il brief resta il testo di riferimento.

| # | In breve |
|---|---|
| D1 | Client in Rust |
| D2 | Cattura dell'intero monitor, mai della singola finestra |
| D3 | Windows: WGC su monitor, fallback DXGI Desktop Duplication |
| D4 | Linux: PipeWire via xdg-desktop-portal ScreenCast, fallback X11 |
| D5 | macOS: ScreenCaptureKit |
| D6 | Encoding hardware zero-copy via libavcodec |
| D7 | Replay buffer di pacchetti codificati in RAM, mux MP4 senza ricodifica |
| D8 | H.264 di default, AV1 opzionale, niente HEVC |
| D9 | Niente libobs |
| D10 | Rilevamento del gioco con regole e manifest dei launcher |
| D11 | App desktop con Tauri 2 |
| D12 | Server Go, Docker, SQLite, clip su filesystem |
| D13 | Upload ripristinabili con tus |
| D14 | Streaming MP4 via HTTP Range, niente HLS |
| D15 | Web app SvelteKit statica servita dal server Go |
| D16 | Esposizione via Tailscale o Caddy |

## Conseguenze

- Le spec partono da queste decisioni senza ridiscuterle.
- Una decisione D*n* si rivede solo con un motivo tecnico concreto: con un nuovo ADR che la sostituisce e la cita, aggiornando qui lo stato della riga corrispondente.
- Gli ADR successivi, dal `0002`, registrano una decisione nuova ciascuno, con questa struttura: Stato, Data, Contesto, Opzioni considerate, Decisione, Conseguenze.
