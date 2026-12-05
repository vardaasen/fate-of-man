---
id: FOM-06
title: "Rex-pane TUI + Nushell-integrasjon & global skrivebeskyttet detektor"
level: tactical
status: active
approved: true
depends_on: ["FOM-04"]
tools: ["read", "edit", "bash"]
---

# FOM-06 · Rex-pane TUI, Nushell-oppsett & Global Detektor

## Mål
1. **TUI-modus (`fate tui`):** Kompakt, tastaturstyrt terminalvisning laget for å leve i en fast **Rex-pane** ved siden av kodeagenten. Den er skrevet i ren Swift uten eksterne pakker og har de samme tre visningene som FateMonitor (`1` Front, `2` Graf nedenfra og opp, `3` Helse).
2. **Nushell-kommandoer (`pool/nushell/`):** Små Nushell-hjelpere som utnytter `fate ... --json | from json` til tabellfiltrering.
3. **Global skrivebeskyttet kontrollflyt-detektor (`fate detect`):** Maler i `pool/global/` for en tynn `SessionStart`-varsler i `~/.claude`, `~/.copilot` og `~/.gemini/config`. Varsleren er helt stille når kontrollflyten er på plass, og gir én nøktern varsellinje når noe mangler. Den auto-redigerer **aldri**, og maler installeres aldri automatisk (AGENTS.md §3).

## Snitt
- [x] **1:** `fate tui` (skrivebeskyttet) med tre visninger, live oppdatering og SIGWINCH. `RepoSnapshot`/`RepoWatcher` flyttes til `FateCore`.
- [ ] **2:** `a`/`p`/`r` via `PlanWriter`, `e` for editoren (`VISUAL` → `EDITOR` → `vi`) og Nushell-modulen.
- [ ] **3:** `fate detect`, maler i `pool/global/`, ADR-004 og notat.

## Definition of Done
- [ ] `fate tui` kjører rent i en smal Rex-pane og oppdateres ved filendringer i `plan/`.
- [ ] Global detektor verifisert i minst to harnesser uten varselslitasje i mapper uten `.git`.
