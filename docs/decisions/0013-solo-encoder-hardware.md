# 0013 — Solo encoder hardware, nessun fallback software

- **Stato:** accettata
- **Data:** 2026-12-18
- **Domanda chiusa:** Q13

## Contesto

Senza un encoder video hardware il recorder non può registrare. Un fallback software (OpenH264; x264 è escluso perché GPL) coprirebbe anche queste macchine.

## Opzioni considerate

1. Solo encoder hardware (NVENC, AMF, QSV).
2. Fallback OpenH264 su CPU, scaricato dai server Cisco.

## Decisione

Opzione 1.

## Conseguenze

- Ogni GPU da gioco degli ultimi dieci anni (NVIDIA da Kepler, AMD da GCN, Intel da HD 4000) ha un encoder H.264: le macchine escluse non sono il pubblico di Rewind.
- Si rispetta il principio n. 1 del brief: i frame non passano mai dalla CPU.
- Si evita la questione delle licenze di OpenH264: la copertura dei brevetti di Cisco vale solo per il binario scaricato da Cisco, non incluso nell'installer.
- Senza encoder il recorder segnala `no_hardware_encoder` e l'app mostra un messaggio chiaro (spec 02 §6.3).
