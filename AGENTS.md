# AGENTS.md — Fate of Man

## 1. Formål
**Fate of Man** er en dokumentasjons- og verktøy-pool for agentisk koding, samt et planleggings- og styringsverktøy med strategisk og taktisk dimensjon for macOS (Swift 6):
- **Felles typet kjerne (`FateCore`):** YAML-frontmatter-parser, poset/Hasse-motor (transitiv reduksjon + topologisk front) og 5-lags kontrollflyt-skanner.
- **Grensesnitt:** (1) Lett macOS **float/hide toolbar-monitor** (`FateMonitor`) ved siden av **Rex**, (2) **`fate` CLI** (JSON/Nushell-vennlig + global skrivebeskyttet detektor) og senere **TUI-flate i Rex-pane**.
- **Pool (`pool/` + `docs/`):** Kuraterte, portable skills (`agentskills.io`), maler og dokumentasjon — én kilde til sannhet.

## 2. Hard Stopp-port (Standardmodus = Analyser & foreslå)
1. **Ingen filendringer uten godkjenning:** Når brukeren deler en observasjon, kritikk, idé eller hypotese, skal agenten **ALDRI** redigere kode eller filer i den turen. Svar, analyser, og legg frem et kort, konkret forslag (hva legges til, hva *fjernes*, hvilke filer) — og **STOPP** til brukeren sier «Kjør» / godkjenner.
2. **Tvungen rekkefølge:**
   `1. Diagnose/avklaring` → `2. Kort plan` → **`[STOPP: Bruker godkjenner]`** → `3. Ett vertikalt snitt` → `4. Verifisering`
3. **Én node langs fronten av gangen:** Arbeid kun på noder i `plan/` der alle `depends_on` har `status: done` og `approved: true`.
4. **Anti-pleasing:** Ikke bekreft antakelser uten kode- eller kildebevis. Si fra tydelig dersom et forslag bryter en invariant eller skaper unødvendig kompleksitet.

## 3. Ufravikelige invarianter (kun brukeren kan endre disse)
- **Single Source of Truth:** Pekerfiler (`CLAUDE.md`, `.github/copilot-instructions.md`) skal **aldri** duplisere skill-lister eller regler fra `AGENTS.md`.
- **Ingen globale kontrollflyt-løsninger:** Globale harness-oppsett (`~/.claude`, `~/.copilot`, `~/.gemini/config`) skal kun kjøre en skrivebeskyttet detektor som varsler når et prosjekt mangler lokal kontrollflyt — aldri auto-redigere repoer.
- **Domene & typer som kontrollflyt:** Bruk Swift 6 sum-typer (`enum`), typestate og streng validering ved grensen fremfor løse strenger og myke konvensjoner.
- **Ingen maskinstier eller hemmeligheter** i versjonskontrollerte filer.

## 4. Hvor ting bor
- [`plan/`](./plan/) — Strategiske og taktiske arbeidspakker (YAML-frontmatter + poset/Hasse-graf)
- [`docs/research/`](./docs/research/) — Best-practice-søk, 5-lags modell og 6 miljøer
- [`docs/decisions.md`](./docs/decisions.md) — Arkitekturbeslutninger (`ADR-*`)
