# 0019 — Cattura del solo audio del gioco: dopo la v1

- **Stato:** accettata
- **Data:** 2026-12-19

## Contesto

La sorgente di sistema cattura l'intero dispositivo di uscita: gioco, chat vocale, musica. Windows 11 permette il loopback di un singolo albero di processi (`AUDIOCLIENT_ACTIVATION_TYPE_PROCESS_LOOPBACK`) senza aprire handle sul processo del gioco, quindi senza violare i vincoli anti-cheat.

## Opzioni considerate

1. Solo l'intero dispositivo di uscita in v1; "solo audio del gioco" dopo.
2. Opzione "tutto il dispositivo / solo il gioco" già in v1.

## Decisione

Opzione 1, come previsto dal brief.

## Conseguenze

- La v1 evita la dipendenza tra cattura audio e rilevamento del gioco, e la gestione del gioco che parte o si chiude a registrazione in corso.
- Il trait `AudioSource` (spec 03 §12) non presume che la sorgente sia un dispositivo, così una sorgente per processo si potrà aggiungere senza cambiare la pipeline.
- La funzione entra tra gli extra della roadmap (fase 9).
