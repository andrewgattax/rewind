# 0015 — Versione minima: Windows 11

- **Stato:** accettata
- **Data:** 2026-12-18

## Contesto

WGC esiste da Windows 10 1903, ma la possibilità di togliere il bordo giallo attorno al monitor catturato (`GraphicsCaptureSession.IsBorderRequired`) arriva solo con Windows 11. Windows 10 ha esaurito anche gli aggiornamenti di sicurezza estesi per i privati nell'ottobre 2026.

## Opzioni considerate

1. Solo Windows 11.
2. Windows 10 (1903+) e 11, con DXGI Desktop Duplication come metodo principale su Windows 10 per evitare il bordo.

## Decisione

Opzione 1. La v1 supporta Windows 11 a 64 bit. La build minima esatta si fissa nella fase 1, sulla base delle API effettivamente usate.

## Conseguenze

- Un solo percorso di cattura principale (WGC senza bordo), con DXGI solo come riserva in caso di guasto (D3).
- Funzioni di Windows 11 più recenti, come `MinUpdateInterval` (24H2), si usano se presenti, senza dipenderne.
- L'installer rifiuta l'installazione su Windows 10 con un messaggio chiaro (spec 13).
- Da verificare nella fase 1: la rimozione del bordo per un'app non pacchettizzata (spec 02 §2.1).
