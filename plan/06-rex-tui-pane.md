---
id: FOM-06
title: "Rex-pane TUI + Nushell-integrasjon & global skrivebeskyttet detektor"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-04"]
tools: ["read", "edit", "bash"]
---

# FOM-06 · Rex-pane TUI, Nushell-oppsett & Global Detektor

## Mål
1. **TUI-modus (`fate watch` / `fate tui`):** Kompakt, tastaturstyrt terminalvisning laget for å leve i en fast **Rex-pane** ved siden av kodeagenten.
2. **Nushell-kommandoer / completions:** Små Nushell-hjelpere som utnytter `fate ... --json | from json` til tabellfiltrering.
3. **Global skrivebeskyttet kontrollflyt-detektor:** Kable `fate check --quiet-if-ok` inn som tynn global varsler i `~/.claude`, `~/.copilot` og `~/.gemini/config` — helt stille når kontrollflyt er på plass, én nøktern varsellinje når noe mangler, og **aldri** auto-redigering.

## Definition of Done
- [ ] `fate tui` kjører rent i en smal Rex-pane og oppdateres ved filendringer i `plan/`.
- [ ] Global detektor verifisert i minst to harnesser uten varselslitasje i mapper uten `.git`.
