# 0007 — Il recorder è un processo separato

- **Stato:** accettata
- **Data:** 2026-12-18
- **Domanda chiusa:** Q1

## Contesto

Il recorder resta acceso per ore accanto al gioco e usa componenti nativi soggetti a crash (driver GPU, FFmpeg, WASAPI). L'app contiene una webview e logica non legata alla registrazione (libreria, sync).

## Opzioni considerate

1. Processo separato (sidecar), avviato e supervisionato dall'app.
2. Libreria nello stesso processo dell'app Tauri.

## Decisione

Opzione 1: `rewind-recorder` è un binario a sé, distribuito come binario esterno di Tauri nello stesso installer e lanciato dall'app.

## Conseguenze

- Un crash nel percorso caldo non chiude l'app e viceversa; il recorder ha priorità e risorse proprie.
- Serve un protocollo IPC versionato (crate `ipc`, spec 01 §5).
- Il recorder si può avviare e testare da riga di comando senza l'app, utile per la fase 1 della roadmap.
