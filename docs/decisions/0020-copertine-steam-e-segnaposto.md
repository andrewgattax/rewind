# 0020 — Copertine: CDN di Steam e segnaposto generati

- **Stato:** accettata
- **Data:** 2026-12-28
- **Domanda chiusa:** Q10

## Contesto

La libreria e la web app mostrano una copertina per ogni gioco. Le fonti possibili sono il CDN di Steam (accessibile tramite appid, senza chiavi) e IGDB (che richiede credenziali di un'app Twitch).

## Opzioni considerate

1. CDN di Steam per i giochi con appid; segnaposto generato per gli altri, sostituibile dall'utente.
2. Come la 1, più IGDB per i giochi non Steam.
3. Solo segnaposto e immagini dell'utente, senza chiamate esterne.

## Decisione

Opzione 1.

## Conseguenze

- Nessuna credenziale di terzi da configurare.
- Il segnaposto è generato localmente: iniziali del gioco su un colore ricavato in modo deterministico dal nome, uguale su app e web.
- L'utente può assegnare a un gioco un'immagine propria.
- Il download dal CDN di Steam è una chiamata esterna: è elencata tra quelle opzionali e si può disattivare (spec 00 §6).
