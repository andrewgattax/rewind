# Specifiche

Specifiche di dettaglio del progetto, scritte a partire da [`PROJECT_BRIEF.md`](../../PROJECT_BRIEF.md) (fase 0 della roadmap).
Le decisioni prese durante la scrittura sono registrate come ADR in [`docs/decisions/`](../decisions/).

## Indice

L'ordine segue le dipendenze: ogni spec usa solo concetti definiti in quelle che la precedono. Le spec si scrivono una alla volta, in ordine di numero.

| # | Spec | Contenuto | Domande aperte (§16) | Stato |
|---|---|---|---|---|
| 00 | [overview](00-overview.md) | Visione, glossario, scope v1, nome del progetto | Q15 | da scrivere |
| 01 | [architecture](01-architecture.md) | Componenti e processi, protocollo IPC app ↔ recorder, flussi principali, percorsi di configurazione e dati, log e diagnostica locali | Q1 | da scrivere |
| 02 | [capture-encoding](02-capture-encoding.md) | Cattura per piattaforma, conversione colore, encoder, ring buffer, mux, robustezza, hotkey globali, feedback "clip salvata", quando registrare | Q7, Q8, Q13 | da scrivere |
| 03 | [audio](03-audio.md) | Loopback, microfono, tracce, guadagni, noise gate, sincronizzazione A/V | Q5, Q6 | da scrivere |
| 04 | [game-detection](04-game-detection.md) | Timeline del primo piano, fonti e regole, lista nera, correzione utente, copertine | Q10, Q11 | da scrivere |
| 05 | [desktop-app](05-desktop-app.md) | UI, tray, impostazioni, libreria, player, trim, retention locale, pacchetto condiviso `packages/ui` | Q4, Q9, Q12 (locale) | da scrivere |
| 06 | [data-model](06-data-model.md) | Schema del server e locale, migrazioni, layout dello storage | — | da scrivere |
| 07 | [auth-accounts](07-auth-accounts.md) | Registrazione, sessioni, token di dispositivo, visibilità, link di share, multi-dispositivo | Q2, Q3, Q14 | da scrivere |
| 08 | [server-api](08-server-api.md) | Endpoint REST, tus, errori, paginazione, quote | Q12 (server) | da scrivere |
| 09 | [sync](09-sync.md) | Stati, tus lato client, metadati e conflitti, offline, download, deduplicazione | Q14 | da scrivere |
| 10 | [media-processing](10-media-processing.md) | Worker FFmpeg, versione share, thumbnail e sprite, streaming Range, trim lato server | Q5 (server) | da scrivere |
| 11 | [web-app](11-web-app.md) | Pagine, filtri, pagina di share, Open Graph ed embed Discord | — | da scrivere |
| 12 | [anticheat-security](12-anticheat-security.md) | Vincoli anti-cheat, sicurezza del server, hardening | — | da scrivere |
| 13 | [packaging-deploy](13-packaging-deploy.md) | Installer per OS, FFmpeg LGPL, aggiornamenti, Docker, Caddy/Tailscale | — | da scrivere |
| 14 | [testing-performance](14-testing-performance.md) | Benchmark, test per piattaforma, criteri go/no-go della fase 1 | — | da scrivere |

Stati: `da scrivere` → `bozza` (in revisione) → `approvata`.

## Struttura di ogni spec

1. **Scopo**
2. **Requisiti funzionali**
3. **Requisiti non funzionali** (performance, sicurezza, affidabilità)
4. **Interfacce / API**
5. **Modello dati**
6. **Casi limite ed errori**
7. **Criteri di accettazione** (verificabili)
8. **Fuori scope**
9. **Decisioni** (collegamenti agli ADR)

Le sezioni che non si applicano restano con la dicitura "non applicabile" e una riga di motivazione.
