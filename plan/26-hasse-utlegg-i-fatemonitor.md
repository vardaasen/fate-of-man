---
id: FOM-26
title: "Hasse-utlegget i FateMonitor: kanter som ikke krysser noder eller smelter sammen"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-05"]
tools: ["read", "edit", "bash"]
---

# FOM-26 · Hasse-utlegget i FateMonitor

> Fra issue vardaasen/fate-of-man#6. Utskilt fra FOM-25 (beslutningen om #6 i FOM-25).

## Mål
Grafen i FateMonitor er ryddig så lenge planen er en kjede. Med flere noder kommer tre svakheter frem, og de blir tydeligere for hver node som kommer til:

1. **En kant går gjennom en annen node.** En kant som hopper over en rang, tegnes rett gjennom boksene den passerer.
2. **Noder står langt fra det de henger sammen med.** En node plasseres etter den topologiske rekkefølgen, ikke nær nodene den har kanter til, så kantene blir lange og krysser grafen.
3. **Kanter smelter sammen.** Alle kanter til samme node møtes i ett punkt, og det går ikke å se hvilken kant som går hvor.

Årsaken ligger i to filer:
- `HasseLayout` (`Sources/FateCore/Graph/HasseLayout.swift`) gir hver node rang etter lengste sti og rad etter den topologiske rekkefølgen. Ingenting holder kantene korte eller reduserer kryssinger, og lange kanter får ingen mellompunkter.
- `HasseCanvas` (`Sources/FateMonitor/HasseCanvas.swift`) leser bare `layout.ranks` og tegner hver kant som en kurve fra midten av toppen på én boks til midten av bunnen på en annen.

En endring bare i `HasseLayout` gir derfor bare en ny rekkefølge innen hver rang. Mellompunkter og spredte festepunkter krever at `HasseCanvas` tegner dem.

## Snitt
- [ ] **Snitt 1: Research og forslag.** Hvordan andre løser utlegget av lagdelte grafer, med kilder, og et forslag til hvordan `HasseLayout` og `HasseCanvas` kan løse de tre svakhetene. Forslaget tar med om ett felles utlegg skal brukes av FateMonitor, `fate tui` og en eventuell SVG-skriver, og om Fate skal kunne skrive SVG uten `mmdc` og Chrome. Leveres i `docs/research/`. Ingen kode. Stopp til fate-eier har bestemt seg.

Snittene etter snitt 1 skrives når fate-eier har bestemt seg, ett per leveranse.

## Notat
- **Oppsett:** Noden kjøres med utfører og revisor etter [`docs/arbeidsmaate.md`](../docs/arbeidsmaate.md).
- **FOM-25:** Snitt 1 i FOM-25 skiller `HasseLayout` fra `PlanGraph`, så utlegget kan brukes for fate-innhold. Kommer FOM-25 først, bygger denne noden på det. Kommer denne noden først, må endringene i `HasseLayout` ikke binde utlegget tettere til `PlanGraph`.
- **Utdataene fra `fate hasse`:** Utdataene inneholder ikke plasseringen, så de og golden-filene `hasse-*.json` er uendret.
- **Utenfor noden:** visningen av fate-innhold i FateMonitor, og Mermaid, som gjør utlegget selv.

## Definition of Done
- [ ] Forslaget fra snitt 1 ligger i `docs/research/`, og fate-eiers beslutning står i denne noden.
- [ ] Ingen kant tegnes gjennom en boks den ikke går til, målt i en test av utlegget på planen til fate-of-man og på et eksempel med en lang kant.
- [ ] Kanter til samme node møtes ikke i ett punkt i FateMonitor.
- [ ] Antallet kryssinger for planen til fate-of-man er lavere enn før, målt i en test.
- [ ] Utdataene fra `fate hasse`, også golden-filene, er uendret.
- [ ] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0.
