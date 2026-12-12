---
id: FOM-20
title: "fate merge melder ikke MERGED når ingenting er merget"
level: tactical
status: backlog
approved: false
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
- [ ] **Snitt 1: Nekt samme gren og ingenting å merge.** Punkt 1 og 2, med en rød test for hvert punkt før koden, både for tekst og `--json`. `fate help` og README oppdateres hvis utdataene endres.

## Notat
Spørsmål til fate-eier, avgjøres før et eventuelt snitt 2: Hvordan skal `fate merge` vite hvilken gren som er hovedgrenen? `fate gate` krever `--main <ref>`, men `fate merge` har det ikke. Mulige svar er `--main` som i `fate gate`, en innstilling i repoet, eller grenen `origin/HEAD` peker på. Snitt 1 avhenger ikke av svaret.

## Definition of Done
- [ ] `fate merge` nekter når grenen som skal merges, er sjekket ut, med exit 1 og en egen grunn i tekst og JSON.
- [ ] `fate merge` melder aldri MERGED med 0 commits.
- [ ] Hver regel har en test som var rød før rettingen. Eksisterende tester for `fate gate` og `fate merge` har uendret oppførsel.
- [ ] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0.
