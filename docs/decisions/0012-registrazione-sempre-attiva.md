# 0012 — Il recorder registra sempre, con opzione "solo con un gioco"

- **Stato:** accettata
- **Data:** 2026-12-18
- **Domanda chiusa:** Q8

## Contesto

Il recorder può tenere il buffer sempre attivo oppure solo quando l'app rileva un gioco. Il rilevamento (spec 04) può mancare un gioco poco noto finché l'utente non aggiunge una regola.

## Opzioni considerate

1. Sempre attivo di default, con opzione "solo con un gioco".
2. Solo con un gioco di default, con opzione "sempre".

## Decisione

Opzione 1. Default "sempre"; modalità "solo con un gioco" disponibile nelle impostazioni (utile sui portatili). Pausa manuale dalla tray in entrambe le modalità, che svuota il buffer e non sopravvive al riavvio dell'app.

## Conseguenze

- Nessun momento perso per un errore di rilevamento.
- Costo a desktop fermo contenuto: WGC consegna frame solo quando lo schermo cambia, e i frame ripetuti costano pochissimo all'encoder.
- Il buffer sta solo in RAM: senza una richiesta esplicita di salvataggio nulla finisce su disco.
- Per la modalità "solo con un gioco" il recorder invia all'app l'evento `foreground_changed` (spec 02 §8, contenuto in spec 04).
