---
id: FOM-04
title: "Kuratert verktøy-pool (pool/) og 10-sekunders repo-bootstrap"
layer: strategic
status: backlog
approved: false
depends_on: ["FOM-01"]
tools: ["read", "edit", "bash"]
---

# FOM-04 · Verktøy-pool (`pool/`) & `fate init`

## Mål
Samle dine beste portable skills (`agentskills.io`), maler (`AGENTS.md`-profiler: *Lett*, *Solo-UX*, *Fler-agent*) og fail-closed hooks i `pool/`, med én kommando `fate init --profile <navn>` som setter opp et nytt repo på under 10 sekunder uten duplisering eller konfigurasjonsbyråkrati.

## Definition of Done
- [ ] `pool/` inneholder kuraterte, domenenøytrale maler og skills uten maskinstier.
- [ ] `fate init` oppretter et rent test-repo som passerer `fate scan` med 0 advarsler.
- [ ] Kan brukes til å gjenoppta og ferdigstille **RailTrack** (pause-handoff i `prosjektoppgave/docs/progress.md`).
