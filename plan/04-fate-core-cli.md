---
id: FOM-04
title: "FateCore (Swift 6) + fate CLI (Poset/Hasse & 5-lags repo-skanner)"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-02", "FOM-03"]
tools: ["read", "edit", "bash"]
---

# FOM-04 · FateCore (Swift 6) + `fate` CLI

## Mål
Bygge felles Swift 6-bibliotek (`FateCore`) og kommandolinjeverktøy (`fate`) i én SwiftPM-pakke:
1. **Streng YAML-frontmatter-parser** som implementerer skjemaet i `docs/schema/` (FOM-02) med Swift sum-typer (`NodeStatus`, `PlanLevel`, `ApprovalState`).
2. **Poset & Hasse-motor:** Sykelsjekk, transitiv reduksjon av deklarerte `depends_on` (Hasse-kanter) og beregning av **Eligible** og **Executable** slik FOM-02 definerer dem.
3. **5-lags skrivebeskyttet repo-skanner:** Sjekker et hvilket som helst lokalt git-repo for de 5 kontroll-lagene + kontraktsdrift (`AGENTS.md` ↔ `CLAUDE.md` ↔ `.github/copilot-instructions.md`) og mot pool-profilene (FOM-03), samt bruk av _Avoid_-termer fra `docs/begreper.md`.
4. **Nushell-vennlig output:** `--json`-flagg på alle kommandoer (kan pipes rett inn i `from json` i Nushell) + lesbar terminalvisning og generert Mermaid Hasse-diagram.

## Definition of Done
- [ ] `swift test` passerer for parser, sykelsjekk, transitiv reduksjon, front-beregning og 5-lags skanner.
- [ ] Parseren består alle fixtures i `docs/schema/examples/` (gyldige godtas, ugyldige avvises).
- [ ] `fate scan <repo> --json` avdekker reell `CLAUDE.md`-drift i RailTrack og returnerer stille/OK når alt er sunt.
- [ ] `fate front` skiller mellom Eligible og Executable, og `fate hasse` fungerer på `fate-of-man/plan/`.
- [ ] `fate scan` finner bruk av _Avoid_-termer fra `docs/begreper.md` i `docs/` og `plan/` maskinelt, og rapporterer dem i `--json`.
