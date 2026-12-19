# 0018 — Il microfono si sceglie al primo avvio, spento se non scelto

- **Stato:** accettata
- **Data:** 2026-12-19

## Contesto

Nella modalità audio di default (traccia unica, ADR 0006) la voce finisce mescolata al gioco e non si può togliere dopo. Il recorder registra sempre (ADR 0012).

## Opzioni considerate

1. Chiedere al primo avvio quale microfono usare (o nessuno); spento se l'utente non sceglie.
2. Microfono predefinito di Windows attivo di default.
3. Microfono spento di default, da attivare nelle impostazioni.

## Decisione

Opzione 1 (spec 03 §6).

## Conseguenze

- Nessuno si ritrova la propria voce nelle clip senza averlo scelto.
- Chi gioca in chat vocale attiva il microfono con un clic al primo avvio.
- Con "Nessuno" il recorder non apre alcun dispositivo di ingresso, e Windows non mostra l'indicatore del microfono in uso.
