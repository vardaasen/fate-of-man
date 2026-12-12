---
id: FOM-25
title: "Hasse-utlegg av forutsetninger"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-13"]
tools: ["read", "edit", "bash"]
---

# FOM-25 · Hasse-utlegg av forutsetninger

> Oppfølgingsnode fra FOM-13 snitt 7 (DoD-punktet om Hasse-utlegg i `plan/13`, ADR-006).

## Mål
Forutsetningene i fate-innholdet tegnes nedenfra og opp. Bare forutsetninger blir kanter, og tekster uten forutsetninger i noen retning vises som enkeltstående. Kanten og de enkeltstående tekstene er definert under «Grafen (CG)» og i utdataene til `fate content check` (`edges` og `standalone`) i [`docs/schema/content.md`](../docs/schema/content.md). Rekkevidden er gitt i ADR-006 i [`docs/decisions.md`](../docs/decisions.md). De gjentas ikke her.

**Det noden kan gjenbruke fra utlegget for plan-noder:**
- **`HasseLayout`** (`Sources/FateCore/Graph/HasseLayout.swift`) gir hver id en rang (lengste sti fra et minimalt element) og en rad (plassen i den topologiske rekkefølgen). Den bruker bare `PlanGraph.order` og `PlanGraph.hasseEdges`, men tar `PlanGraph` i `init` og har `NodeID` som nøkkel.
- **Den topologiske rekkefølgen og den transitive reduksjonen** står i `PlanGraph.init` (`Sources/FateCore/Graph/PlanGraph.swift`): Kahn med minste id først, og kanten *u* → *v* beholdes bare når *u* ikke kan nås gjennom en annen direkte avhengighet av *v*. Koden er ikke tilgjengelig utenfor `PlanGraph`.
- **`Mermaid.render`** (`Sources/FateCore/Graph/Mermaid.swift`) skriver `graph BT` med `id · tittel` i boksene og `hasseEdges` som kanter. Den leser tittelen og klassene (`done`, `executable`, `eligible`, `venter`) fra `PlanGraph`. `key` og `escape` er uavhengige av plan-noder.
- **`fate hasse`** (`Sources/fate/main.swift`, `withGraph`) krever en gyldig plan-katalog. Den gir tekst (`TextOutput.hasse`), `--mermaid` eller `--json` (`HasseData`: `edges` og `order`). Golden-filene er `hasse-valid-graph-diamond.json` og `hasse-invalid-G1-duplicate-id.json`.
- **`HasseCanvas`** (`Sources/FateMonitor/HasseCanvas.swift`) tegner `HasseLayout` i FateMonitor. Den er ikke en del av noden (se #6 under «Utenfor noden»).

**Det som mangler:**
- **Uavhengig av `PlanGraph`:** For at `HasseLayout` og reduksjonen skal kunne brukes for fate-innhold, må de ta en mengde id-er og kanter i stedet for `PlanGraph`. Id-ene for innhold er `String` i `ContentEdge`, men følger samme mønster som `NodeID` (`ContentSchema.idPattern`). Enten blir id-typen felles, eller så blir utlegget generisk over id-typen. `Mermaid` trenger en egen funksjon for innhold.
- **Kantene for innhold:** `edges` i `fate content check` er ikke redusert, og de blander alle felt av slaget `edge` på tvers av feltnavn (`ContentGraph`). CG3 sjekker derimot én graf per feltnavn. En Hasse-reduksjon er bare definert for et felt med `acyclic: true`, og bare når CG3 består.
- **Det `ContentReport` ikke gir utlegget:**
  - **Feltnavnet per kant:** `ContentEdge` har bare `from` og `to`. Feltnavnet finnes i `ContentFile.edges` og i grafene per felt for CG3 i `ContentGraph`, men ikke i rapporten.
  - **`title` og andre `plain`-felt:** `ContentFileResult` har `path`, `id`, `type`, tilstandene, `readingTime`, `stale` og `ok`, men ikke verdiene i frontmatter. `title` er ikke et reservert felt i `content.md`. Det er et valgfritt `plain`-felt som hver type kan deklarere, og typen kan mangle det.
  - **JSON-formen:** FateCore må gjøre kantene per feltnavn og verdiene av `plain`-feltene tilgjengelige for utlegget i Swift. JSON-formen til `fate content check` endres ikke av det, fordi `ContentCheckData` (`Sources/fate/Output/JSON.swift`) skriver feltene den skal, ett for ett. Golden-filene `content-check-*.json` er uendret.
- **Reduksjon eller alle kantene:** Utlegget for plan-noder er en Hasse-reduksjon. `scripts/graphs.py` i Wrapped tegner alle kantene i `forutsetter` uten reduksjon. I Wrapped gir det samme figur i dag, fordi ingen forutsetning følger av en annen (research-fila, del 0).
- **Mermaid og #6:** Med `--mermaid` gjør Mermaid utlegget selv, så #6 gjelder ikke for utdataene fra denne noden (se «Utenfor noden»).

**Det `scripts/graphs.py` i Wrapped tegner i dag** (lest, ikke endret):
- **`plan.mmd`:** Utdataene fra `fate hasse plan --mermaid` for de 17 plan-nodene.
- **`kjede-<navn>.mmd`:** Én figur per kjede, seks i alt (`eierskap` og `wrapped` med 7 tekster hver, `penger` og `plattformmusikk` med 6, `radio` og `historie` med 4).
  - Hver figur har alle tekstene i kjeden, også dem uten kanter, og alle kantene i `forutsetter` mellom dem.
  - En forutsetning fra en annen kjede vises som en stiplet boks med navnet på kjeden og en stiplet kant. I dag er det bare én slik kant: WR-5 (radio) forutsetter WR-3 (penger).
- **`oversikt.mmd`:**
  - Plan-nodene med Hasse-kantene fra `fate hasse --json`.
  - Kjedene som egne bokser med antall tekster.
  - En stiplet linje fra hver plan-node til kjedene den berører (fra «Berører:»).
  - Tykke kanter mellom kjedene med antall forutsetninger på tvers.
- **Kontrollen:** Skriptet sjekker også at id-ene i `forutsetter`, `tekster` og «Berører» finnes, og at forutsetningene er uten sykel. Det lager PNG med `mmdc` og Chrome når de finnes.
- **Hva som bør flyttes inn i Fate:**
  - Kontrollen er allerede flyttet til `fate content check` (CG2 og CG3), og «Berører» følger med FOM-23.
  - Utlegget av forutsetningene, med enkeltstående tekster og eventuelt grupperingen etter kjede, hører til denne noden.
  - Oversikten fra plan-noder til kjeder bygger på `touches` og hører ikke hit.

## Snitt
Hvert snitt med en regel eller en ny utdata har en rød test før koden.

- [ ] **Snitt 1: Utlegget uten `PlanGraph`.**
  - Den topologiske rekkefølgen, den transitive reduksjonen og `HasseLayout` tar id-er og kanter i stedet for `PlanGraph`. `PlanGraph` og `HasseCanvas` bruker dem som før.
  - Ingen ny utdata. Testene for `PlanGraph` og `HasseLayout` består uendret, og en ny test kjører reduksjonen og utlegget på kanter som ikke kommer fra plan-noder.
- [ ] **Snitt 2: Forutsetningene som data.**
  - FateCore gjør kantene per feltnavn og verdiene av `plain`-feltene per innholdsfil tilgjengelige i Swift, ved siden av `ContentReport`. JSON-formen og golden-filene til `fate content check` endres ikke.
  - Kommandoen fate-eier velger, gir kantene for feltet eller feltene fate-eier velger, redusert eller ikke etter svaret, og de enkeltstående tekstene og rekkefølgen, i tekst og `--json`.
  - Gyldige og ugyldige tilfeller i `docs/schema/content-examples/`, med `valid/project-basic/` som grunnlag. Et prosjekt med brudd behandles slik fate-eier har bestemt.
- [ ] **Snitt 3: Mermaid for forutsetningene.**
  - `graph BT` med kantene fra snitt 2, de enkeltstående tekstene som bokser uten kanter, og klasser etter svaret fra fate-eier.
  - En boks viser `id · title` når typen har et `plain`-felt `title` og filen har en verdi i det. Ellers viser den bare id-en.
- [ ] **Snitt 4: Gruppering etter et felt.**
  - Utlegget kan grupperes etter et felt av slaget `plain`, som `chain` i Wrapped, med verdiene fra snitt 2. Feltet gis til kommandoen.
  - En kant mellom to grupper vises annerledes enn en kant innen en gruppe, som de stiplede kantene i `graphs.py`. En fil uten verdi i feltet havner i en egen gruppe eller utenfor gruppene, etter svaret fra fate-eier.
- [ ] **Snitt 5: Dokumentasjonen.**
  - `content.md` beskriver utlegget og kommandoen. `docs/begreper.md` avgrenser Hasse-utlegget av forutsetninger mot Hasse-diagrammet for plan-noder.
  - README og `fate help` beskriver kommandoen.

## Notat
- **Oppsett:** Noden kjøres med utfører og revisor etter [`docs/arbeidsmaate.md`](../docs/arbeidsmaate.md).
- **Avgjort av fate-eier:**
  - **Gruppering (snitt 4):** Ja. Utlegget kan grupperes etter et felt, som `chain` i Wrapped, og kanter mellom gruppene vises annerledes. Snitt 4 er en fast del av noden.
  - **Feltet for gruppering (snitt 4):** Feltet gis til kommandoen, for eksempel `--group chain`. Gruppering er en måte å vise innholdet på, ikke en regel, så feltet står ikke i deklarasjonen.
  - **#6:** #6 løses ikke i FOM-25, men i FOM-26, sammen med `HasseCanvas` og spørsmålet om SVG uten `mmdc` og Chrome.
- **Spørsmål til fate-eier:**
  1. **Kommandoen og formatet, før snitt 2:** Egen kommando, for eksempel `fate content hasse`, eller en utvidelse av `fate hasse`? Tekst, `--mermaid` og `--json` som for plan-nodene?
  2. **Reduksjon, før snitt 2:** Hasse-reduksjon, der kanter som følger av andre ikke tegnes, eller alle kantene i `requires`, som `graphs.py` gjør i dag?
  3. **Feltene, før snitt 2:** Hvilke kanter er forutsetninger? Bare feltet `requires`, alle felt av slaget `edge` med `acyclic: true` (én figur per feltnavn), eller et felt som gis til kommandoen? `edges` i `fate content check` blander i dag alle felt av slaget `edge`.
  4. **Brudd, før snitt 2:** `fate hasse` krever en gyldig plan-katalog. Skal utlegget kreve at `fate content check` består, eller bare at CG består?
  5. **Klasser, før snitt 3:** Skal boksene i Mermaid få klasse etter den effektive tilstanden (for eksempel `skisse`, `utkast`, `godkjent`), eller ingen klasse?
  6. **Filer uten gruppe, før snitt 4:** Hvor havner en fil som ikke har en verdi i feltet det grupperes etter: i en egen gruppe eller utenfor gruppene?
- **Utenfor noden:**
  - **FateMonitor og #6:** Visningen av forutsetningene i FateMonitor hører til en senere node for FateMonitor, og #6 hører til FOM-26. FOM-26 må endre både `HasseLayout` og `HasseCanvas`:
    - `HasseLayout` gir bare rang og rad. Den forsøker ikke å holde kantene korte eller å redusere kryssinger, og lange kanter får ingen mellompunkter.
    - `HasseCanvas` (`rects` og `draw(edges:)`) leser bare `layout.ranks`. Den tegner hver kant som en kurve fra midten av toppen på én boks til midten av bunnen på en annen.
    - En endring bare i `HasseLayout` gir derfor bare en ny rekkefølge innen hver rang. Kanten får ingen mellompunkter, og festepunktene spres ikke.
    - Spørsmålet om Fate skal kunne skrive SVG uten `mmdc` og hodeløs Chrome hører til samme node.
  - **Ruter:** Ruter hører til FOM-24.
  - **Plan og innhold:** Koblingen fra plan til innhold, og oversikten fra plan-noder til kjeder i `graphs.py`, hører til FOM-23 og senere noder.
  - **Wrapped:** Endringer i `scripts/graphs.py` i Wrapped gjør fate-eier.

## Definition of Done
- [ ] **Snitt 1:** Reduksjonen og `HasseLayout` virker på id-er og kanter uten `PlanGraph`, vist med en test. Alle tester for `PlanGraph`, `HasseLayout` og `fate hasse` består uendret.
- [ ] **Snitt 2:** Følgende er oppfylt:
  - Kantene per feltnavn og verdiene av `plain`-feltene er tilgjengelige i FateCore, vist med en test på `valid/project-basic/`.
  - Kommandoen gir for `valid/project-basic/` de samme kantene og enkeltstående tekstene som `expected.json`, eller den reduserte mengden hvis fate-eier velger reduksjon, i tekst og JSON.
  - Et prosjekt med brudd gir oppførselen fate-eier har valgt.
  - JSON-formen og golden-filene til `fate content check` er uendret.
- [ ] **Snitt 3:** `--mermaid` for `valid/project-basic/` gir `graph BT` med én boks per tekst, også de enkeltstående, og én kant per forutsetning fra snitt 2. Det er vist med en test av hele utdataen. En type uten `title` gir bokser med bare id-en, vist med et eksempel.
- [ ] **Snitt 4:** Med gruppering etter et felt av slaget `plain` vises en kant mellom to grupper annerledes enn en kant innen en gruppe. En fil uten verdi i feltet plasseres slik fate-eier har bestemt. Begge deler er vist med et eksempel.
- [ ] **Snitt 5:** `content.md` og `docs/begreper.md` beskriver utlegget. README og `fate help` beskriver kommandoen.
- [ ] `fate hasse` gir uendret utdata for plan-noder, også golden-filene `hasse-*.json`. Eksisterende eksempler for innhold og plan-noder gir samme resultat som før.
- [ ] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0 etter hvert snitt.
