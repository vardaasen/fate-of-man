---
id: FOM-20
title: "fate merge melder ikke MERGED når ingenting er merget"
level: tactical
status: done
approved: true
depends_on: ["FOM-16"]
tools: ["read", "edit", "bash"]
---

# FOM-20 · `fate merge` melder ikke MERGED når ingenting er merget

> Funnet ved merge av FOM-13 snitt 3 (PR #30).

## Mål
`fate merge` bruker grenen som er sjekket ut, som hovedgren (`Sources/fate/Merge.swift`, `currentBranch()`), uansett hvilken gren det er. Ved merge av FOM-13 snitt 3 var agentgrenen selv sjekket ut. Da ga `fate merge feat/fom-13-snitt-3-kontrollen` utdataen «MERGED feat/fom-13-snitt-3-kontrollen: 6cd372b → 6cd372b (0 commits, 0 filer)» og exit 0. Master sto fortsatt på eaaed75, og `git push` sendte ingenting nytt.

Et kontrollverktøy som melder at noe er gjort når det ikke er gjort, svikter i selve oppgaven. Står en annen agentgren sjekket ut, blir den behandlet som hovedgren, og da kjøres `fate gate` mot feil grunnlag.

1. **Samme gren:** `fate merge <gren>` nekter når `<gren>` er grenen som er sjekket ut, og sier hvorfor.
2. **Ingenting å merge:** Når agentgrenen ikke har commits utover hovedgrenen, melder `fate merge` det med en egen grunn og exit 1. Den melder ikke MERGED.

## Snitt
- [x] **Snitt 1: Nekt samme gren og ingenting å merge.** Punkt 1 og 2, med en rød test for hvert punkt før koden, både for tekst og `--json`. `fate help` og README oppdateres hvis utdataene endres.
  - [x] Grunnene er `same-branch` (også for `refs/heads/<gren>`) og `nothing-to-merge`. `nothing-to-merge` gjelder også en gren som allerede er merget og ligger bak hovedgrenen (revisor, runde 1).
  - README og `fate help` kontrollert: ingen endring. PR #32.

## Notat
Spørsmålet om hvordan `fate merge` skal vite hvilken gren som er hovedgrenen, er flyttet til issue #33, fordi løsningen ikke er avgjort. Står en annen agentgren sjekket ut, blir den fortsatt behandlet som hovedgren.

## Definition of Done
- [x] `fate merge` nekter når grenen som skal merges, er sjekket ut, med exit 1 og en egen grunn i tekst og JSON.
- [x] `fate merge` melder aldri MERGED med 0 commits.
- [x] Hver regel har en test som var rød før rettingen. Eksisterende tester for `fate gate` og `fate merge` har uendret oppførsel.
- [x] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0.
