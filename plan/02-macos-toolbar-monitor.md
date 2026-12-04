---
id: FOM-02
title: "FateMonitor — lett macOS float/hide toolbar-monitor ved siden av Rex"
layer: tactical
status: backlog
approved: false
depends_on: ["FOM-01"]
tools: ["read", "edit", "bash"]
---

# FOM-02 · FateMonitor (macOS float/hide toolbar-monitor)

## Mål
Bygge en lett, native **SwiftUI macOS float/hide toolbar- / menubar-monitor** som importerer `FateCore` direkte og kan flyte over eller skjules raskt mens du jobber i **Rex**:
1. **Strategisk linje:** 5-lags helse per aktivt repo (grønt/gult/rødt) + visuell **Hasse-graf** generert direkte fra `plan/*.md`.
2. **Taktisk linje:** Viser aktiv **front** (`in-degree == 0`) og noder som venter på din godkjenning (`approved: false`).
3. **Eksplisitt menneske-port:** 1-klikks **Godkjenn / Pause** som oppdaterer nodens YAML-frontmatter atomisk på disk (typestate-overgang kun utført av mennesket).
4. **Float/hide-disiplin:** Hurtigtast / menubar-ikon for umiddelbart å vise eller gjemme panelet uten å forstyrre Rex-vinduet.

## Definition of Done
- [ ] Kjørende native macOS-app (`swift run FateMonitor` / `.app`) som overvåker og godkjenner noder i `fate-of-man/plan/` live.
- [ ] Flytende/skjulbar toolbar-modus fungerer friksjonsfritt side om side med `Rex.app`.
