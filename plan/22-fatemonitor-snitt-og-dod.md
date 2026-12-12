---
id: FOM-22
title: "FateMonitor viser målet, snittene og DoD i en node"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-05"]
tools: ["read", "edit", "bash"]
---

# FOM-22 · FateMonitor viser målet, snittene og DoD i en node

> Fra issue vardaasen/fate-of-man#9.

## Mål
Detaljkortet i Graf og raden i Front viser id, tittel, status, avhengigheter og filsti. For å se hva en node skal levere og hvor langt den har kommet, må fate-eier åpne filen eller spørre agenten. FateCore leser bare frontmatter, så grafen vet ingenting om det som står inne i en node.

1. **FateCore leser brødteksten:** `## Mål`, `## Snitt` og `## Definition of Done` leses fra node-filen. Et snitt er et avkrysningspunkt på øverste nivå i `## Snitt`, og et DoD-punkt er et avkrysningspunkt på øverste nivå i `## Definition of Done`. Punkter på lavere nivå og punkter uten avkrysning telles ikke. Lesingen ligger i FateCore, så FateMonitor, `fate` og panelet i Rex bruker den samme.
2. **Detaljkortet i Graf:** Kortet viser målet, snittene med avkrysning og DoD, bare for lesing.
3. **Framdrift i kort form:** Raden i Front og noden i Graf viser framdriften, for eksempel «Snitt 2/3 · DoD 4/6».

## Snitt
- [ ] **Snitt 1: FateCore leser målet, snittene og DoD.** Punkt 1, med en rød test før koden, og med eksempler i `docs/schema/examples/` for en node med alle seksjonene, en node uten dem og en node med punkter på flere nivåer. Ingen endring i FateMonitor.
- [ ] **Snitt 2: Detaljkortet.** Punkt 2. FateMonitor viser det FateCore leser i snitt 1, og legger ikke til egen tolkning av brødteksten.
- [ ] **Snitt 3: Framdriften i Front og Graf.** Punkt 3.

## Notat
Valgene under svarer på de åpne spørsmålene i #9, og står til fate-eier godkjenner noden:
- **`## Snitt` blir ikke en del av skjemaet** i `docs/schema/plan-node.md`. Seksjonene er en konvensjon. En node uten dem er fortsatt gyldig, og visningen sier da at seksjonen mangler. Et krav i skjemaet ville gjort eldre noder ugyldige.
- **Tellingen ligger i FateCore** (punkt 1), ikke i visningen.
- **Utenfor noden:** å knytte et snitt til commiten som leverte det, knappene som gir en commit (#8), utlegget av grafen (#6) og hvilken gren som er hovedgrenen (#33).

Noden kjøres med utfører og revisor.

## Definition of Done
- [ ] FateCore leser `## Mål`, `## Snitt` og `## Definition of Done` og teller avkrysningspunktene på øverste nivå, med en test som var rød før koden og eksempler i `docs/schema/examples/`.
- [ ] Detaljkortet i Graf viser målet, snittene og DoD for den valgte noden.
- [ ] Raden i Front og noden i Graf viser framdriften i kort form.
- [ ] En node uten seksjonene vises uten feil, og eksisterende tester for plan-noder har uendret oppførsel.
- [ ] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0.
