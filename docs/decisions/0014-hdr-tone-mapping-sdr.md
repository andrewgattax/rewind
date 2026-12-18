# 0014 — HDR in v1: tone mapping a SDR su GPU

- **Stato:** accettata
- **Data:** 2026-12-18
- **Domanda chiusa:** Q7

## Contesto

Con l'HDR di Windows attivo la cattura arriva in FP16 (scRGB lineare). Va convertita prima dell'encoding.

## Opzioni considerate

1. Tone mapping a SDR su GPU, poi H.264 a 8 bit come per l'SDR.
2. Registrazione HDR a 10 bit.
3. Nessun supporto HDR in v1 (solo un avviso).

## Decisione

Opzione 1, nello stesso shader di conversione colore e scala (spec 02 §2.4).

## Conseguenze

- Le clip hanno colori corretti e si riproducono ovunque, anche con HDR attivo.
- La registrazione HDR a 10 bit richiede AV1. NVENC non codifica H.264 a 10 bit, i browser non lo riproducono, e l'HEVC è escluso (D8). Quindi arriva insieme ad AV1, dopo la v1.
- Il bianco SDR impostato in Windows resta bianco nella clip; le alte luci vengono compresse con una curva da tarare nella fase 1.
