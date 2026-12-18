# CLAUDE.md

Istruzioni per Claude Code su questo repository. Valgono sia nelle sessioni cloud sia in locale (Mac, PC Windows).

## Il progetto

Alternativa self-hosted a Medal.tv: app desktop multipiattaforma (Rust + Tauri) con recorder integrato, server Go su NAS, web app SvelteKit.
**La fonte di verità è [`PROJECT_BRIEF.md`](PROJECT_BRIEF.md).** Leggilo all'inizio di ogni sessione se non l'hai già fatto. Le decisioni D1–D16 sono prese: rimettile in discussione solo con un motivo tecnico concreto, esplicitato.

## Fase attuale

**Fase 0: specifiche.** Non scrivere codice applicativo finché le spec in `docs/specs/` non sono approvate. Segui il §17 del brief:
1. proponi l'indice delle spec e attendi conferma;
2. scrivi una spec alla volta, ponendo prima le domande aperte pertinenti (§16) con una raccomandazione motivata;
3. registra ogni nuova decisione come ADR in `docs/decisions/NNNN-titolo-breve.md`;
4. aggiorna questa sezione quando cambia fase.

## Lingua e stile

- Conversazione, spec e ADR: **italiano**.
- Codice, identificatori, commenti nel codice, messaggi di commit e titoli delle PR: **inglese**.
- Messaggi di commit nello stile Conventional Commits (`feat(server): …`, `docs(specs): …`).

## Vincoli non negoziabili

Dal brief, §8. Valgono per tutto il codice del recorder:
- nessuna injection nei processi di gioco, nessun hook grafico, nessun driver;
- nessuna lettura della memoria di altri processi; sui giochi al massimo `PROCESS_QUERY_LIMITED_INFORMATION`;
- hotkey solo con `RegisterHotKey` o equivalenti di sistema, mai hook tastiera low-level;
- frame sempre su GPU nel percorso caldo: nessuna copia su CPU.

## Dove gira cosa

Le sessioni cloud girano su una **VM Ubuntu 24.04 x86_64, senza GPU e senza display**:
- ✅ server Go, web app, frontend Tauri, `recorder-core`, `game-detect`, spec e documentazione: sviluppo, build e test completi nel cloud;
- ⚠️ backend Linux di cattura: solo compilazione e unit test, niente test di cattura reali;
- ⚠️ backend Windows: al massimo `cargo check --target x86_64-pc-windows-gnu` (se il target è installato);
- ❌ backend macOS (ScreenCaptureKit, VideoToolbox) e test di cattura/encoding hardware: solo in locale sul Mac o sul PC Windows.

Il codice specifico di una piattaforma sta dietro `#[cfg(target_os = "...")]` e trait definiti in `recorder-core`, così il resto del workspace compila ovunque. Se un compito richiede hardware o un OS che la sessione non ha, fermati, dillo chiaramente e lascia istruzioni precise per il test in locale.

## Git e flusso di lavoro

- Un branch per task (`spec/…`, `feat/…`, `fix/…`), commit piccoli, **push frequenti**: il repo su GitHub è il punto di sincronizzazione tra cloud, Mac e PC.
- A task finito: PR con descrizione di cosa è cambiato, come è stato verificato e cosa resta da testare in locale.
- Non considerare un task finito se build e test dell'area toccata non passano.

## Verifiche

- Quando una spec o il codice dipendono da API che cambiano (Tauri 2, ScreenCaptureKit, xdg-desktop-portal, windows-rs, crate FFmpeg, tusd), verifica la documentazione attuale invece di andare a memoria.
- I comandi di build e test per ogni area vanno aggiunti qui sotto man mano che le aree vengono create.

## Comandi

_Da completare quando esisterà il codice._

| Area | Build | Test |
|---|---|---|
| Workspace Rust | `cargo build` | `cargo test` |
| Server | `cd server && go build ./...` | `cd server && go test ./...` |
| Web app | `cd apps/web && pnpm build` | `cd apps/web && pnpm test` |
