# Arkitekturbeslutninger — Fate of Man

## ADR-001 · Felles Swift 6-kjerne (`FateCore`), float/hide macOS-monitor og Rex/Nushell-spor (2026-12-04)
- **Kontekst:** Prosjektet skal levere både en dokumentasjons-/verktøy-pool og et strategisk + taktisk kontrollpanel/monitor for agentisk koding på macOS, med **Rex** (native macOS terminal multiplexer) og **Nushell** som foretrukket terminalmiljø. Samtidig må oppstart av nye repoer unngå tung konfigurasjon og kontraktsdrift (`CLAUDE.md` vs. `AGENTS.md`).
- **Beslutning:**
  1. **Ren Swift 6-kjerne (`FateCore`):** Én SwiftPM-pakke med sterke sum-typer og typestate for frontmatter-parsing, poset/Hasse-graf (transitiv reduksjon + front) og 5-lags repo-skanner.
  2. **Starte lett på GUI-siden (`FateMonitor`):** En flytende/skjulbar macOS toolbar-/menubar-monitor i SwiftUI som kan være åpen samtidig som man jobber i Rex.
  3. **Terminal- & Nushell-spor (`fate` CLI → Rex-pane TUI):** Strukturert `--json`-output til Nushell fra dag 1, og en kompakt TUI-visning som kan ligge i en egen Rex-pane.
  4. **Minimal repo-bootstrap:** Kun 5 kjernefiler (`AGENTS.md`, 2-linjers `CLAUDE.md` og `.github/copilot-instructions.md` uten duplisering, `.gitignore`, `README.md`) + `plan/*.md` med YAML-frontmatter.
- **Konsekvens:** Null språkbro mellom CLI og macOS-app, ekte type-drevet kontrollflyt i hele stakken, og umiddelbar dogfooding av egen plan-graf.
