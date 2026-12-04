---
id: FOM-05
title: "FateMonitor — lett macOS float/hide toolbar-monitor ved siden av Rex"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-02", "FOM-04"]
tools: ["read", "edit", "bash"]
---

# FOM-05 · FateMonitor (macOS float/hide toolbar-monitor)

## Mål
Bygge en lett, native **SwiftUI macOS float/hide toolbar- / menubar-monitor** som importerer `FateCore` (FOM-04) direkte og kan flyte over eller skjules raskt mens du jobber i **Rex**:
1. **Strategisk linje:** 5-lags helse per aktivt repo (grønt/gult/rødt) + visuell **Hasse-graf** generert direkte fra `plan/*.md`.
2. **Taktisk linje:** Viser **Eligible**-noder som venter på din godkjenning (`approved: false`) adskilt fra **Executable**-noder som agenten kan jobbe på (definert i FOM-02).
3. **Eksplisitt menneske-port:** 1-klikks **Godkjenn / Pause** som oppdaterer nodens YAML-frontmatter atomisk på disk i samsvar med skjemaet (FOM-02) (typestate-overgang kun utført av mennesket).
4. **Float/hide-disiplin:** Hurtigtast / menubar-ikon for umiddelbart å vise eller gjemme panelet uten å forstyrre Rex-vinduet.

## Definition of Done
- [ ] Kjørende native macOS-app (`swift run FateMonitor` / `.app`) som overvåker og godkjenner noder i `fate-of-man/plan/` live.
- [ ] Flytende/skjulbar toolbar-modus fungerer friksjonsfritt side om side med `Rex.app`.
