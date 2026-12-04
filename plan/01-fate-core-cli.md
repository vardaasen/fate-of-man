---
id: FOM-01
title: "FateCore (Swift 6) + fate CLI (Poset/Hasse & 5-lags repo-skanner)"
layer: tactical
status: backlog
approved: false
depends_on: ["FOM-00"]
tools: ["read", "edit", "bash"]
---

# FOM-01 · FateCore (Swift 6) + `fate` CLI

## Mål
Bygge felles Swift 6-bibliotek (`FateCore`) og kommandolinjeverktøy (`fate`) i én SwiftPM-pakke:
1. **Streng YAML-frontmatter-parser** for `plan/*.md` med Swift sum-typer (`NodeStatus`, `PlanLayer`, `ApprovalState`).
2. **Poset & Hasse-motor:** Sykelsjekk, transitiv reduksjon (Hasse-kanter) og automatisk beregning av lovlig **front** (`in-degree == 0`).
3. **5-lags skrivebeskyttet repo-skanner:** Sjekker et hvilket som helst lokalt git-repo for de 5 kontroll-lagene + kontraktsdrift (`AGENTS.md` ↔ `CLAUDE.md` ↔ `.github/copilot-instructions.md`).
4. **Nushell-vennlig output:** `--json`-flagg på alle kommandoer (kan pipes rett inn i `from json` i Nushell!) + lesbar terminalvisning og generert Mermaid Hasse-diagram.

## Definition of Done
- [ ] `swift test` passerer for parser, sykelsjekk, transitiv reduksjon, front-beregning og 5-lags skanner.
- [ ] `fate scan <repo> --json` avdekker reell `CLAUDE.md`-drift i RailTrack og returnerer stille/OK når alt er sunt.
- [ ] `fate front` og `fate hasse` fungerer på `fate-of-man/plan/`.
