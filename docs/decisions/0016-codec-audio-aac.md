# 0016 — Codec audio: AAC

- **Stato:** accettata
- **Data:** 2026-12-19
- **Domanda chiusa:** Q6

## Contesto

Le tracce audio delle clip vanno compresse in un codec che funzioni in un MP4 ovunque la clip può finire: browser, embed di Discord (anche da mobile), player di sistema, editor video.

## Opzioni considerate

1. AAC-LC.
2. Opus.

## Decisione

Opzione 1: AAC-LC a 48 kHz, con l'encoder AAC nativo di FFmpeg (LGPL). 160 kbit/s per le tracce stereo, 96 kbit/s per la traccia mono del microfono (spec 03 §3.4).

## Conseguenze

- Massima compatibilità: Opus in MP4 è supportato in modo irregolare da editor e player di sistema.
- A questi bitrate la differenza di qualità rispetto a Opus non è udibile; l'audio pesa meno dell'1 % della clip.
- `libfdk_aac` resta escluso perché non distribuibile.
