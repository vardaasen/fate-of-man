---
id: FOM-07
title: "fate init — 10-sekunders repo-bootstrap fra pool/"
level: strategic
status: backlog
approved: false
depends_on: ["FOM-03", "FOM-04", "FOM-08", "FOM-09"]
tools: ["read", "edit", "bash"]
---

# FOM-07 · `fate init` (repo-bootstrap)

## Mål
Én kommando, `fate init --profile <navn>`, som setter opp et nytt repo fra `pool/` (FOM-03) på under 10 sekunder, uten duplisering eller konfigurasjonsbyråkrati.

## Definition of Done
- [ ] `fate init` oppretter et rent test-repo som passerer `fate scan` med 0 advarsler.
- [ ] Kan brukes til å gjenoppta og ferdigstille **RailTrack** (pause-handoff i `prosjektoppgave/docs/progress.md`).
