# 0003 — Nome del progetto: Rewind

- **Stato:** accettata
- **Data:** 2026-12-18

## Contesto

Il brief lascia il nome "da definire". Il nome serve per binari, installer, bundle ID, percorsi dei dati, immagine Docker e interfaccia.

## Opzioni considerate

1. "Rewind", già nome del repository.
2. Nome in codice provvisorio, scelta definitiva entro la spec 13.

## Decisione

Opzione 1: il prodotto si chiama **Rewind**.

## Conseguenze

- Nelle spec "l'app" diventa "Rewind"; i componenti si chiamano Rewind Desktop, Rewind Recorder, Rewind Server, Rewind Web.
- Identificatori tecnici in minuscolo: `rewind` (binari, immagine Docker, cartelle dati). Bundle ID e identificatore Tauri si fissano nella spec 13.
- Esistono prodotti omonimi; per un progetto personale self-hosted non è un problema. Il cambio resta economico fino alla fase 3 (primo installer).
