# 0006 — Tracce audio separate solo su richiesta

- **Stato:** accettata; il contenuto delle tracce separate è modificato da [0017](0017-traccia-mix-registrata.md)
- **Data:** 2026-12-18
- **Modifica:** il brief (§5.1, §5.2) prevedeva sempre due tracce separate, sistema e microfono, come "requisito base, sempre attivo".

## Contesto

Un MP4 con due tracce audio ha due svantaggi pratici: i browser e molti player riproducono solo la prima traccia, e per condividerlo serve una versione con l'audio mixato. Le tracce separate servono solo a chi vuole regolare o isolare il microfono dopo la registrazione.

## Decisione

- **Default: una sola traccia audio**, in cui il recorder mixa sorgente di sistema e microfono.
- **Opzione "tracce separate"**, disattivata di default: se attiva, l'MP4 ha traccia 1 sistema e traccia 2 microfono.
- Guadagni per sorgente e noise gate sul microfono valgono in entrambe le modalità; nella modalità a traccia unica sono applicati prima del mix.
- L'opzione è un'impostazione del recorder: vale per le clip registrate da quel momento e non modifica quelle esistenti.

## Conseguenze

- Il mix delle sorgenti nella modalità di default avviene nel recorder, prima dell'encoding audio (spec 03).
- Ogni clip registra la propria modalità audio nei metadati (spec 06): player, sync e server si comportano di conseguenza.
- ~~La versione share mixata del server serve solo per le clip a tracce separate (spec 10). La Q5 resta aperta solo per questa modalità.~~ Superato da ADR 0017: le tracce separate includono una traccia mix come prima traccia, e la versione share non serve più.
- Il player mostra i controlli per traccia solo per le clip a tracce separate (spec 05).
- Il brief è aggiornato di conseguenza (§5.1, §5.2, §5.3, §9, §10, §15, Q5).
