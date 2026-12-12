---
id: FOM-23
title: "Kobling fra plan-noder til innhold"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-13"]
tools: ["read", "edit", "bash"]
---

# FOM-23 · Kobling fra plan-noder til innhold

> Oppfølgingsnode fra FOM-13 snitt 5 (beslutning 4 i `plan/13`, punkt 4 i ADR-006).

## Mål
En plan-node får et valgfritt felt `touches`, først bare med id-er i fate-innholdet. Det erstatter fritekst som «Berører: WR-14, WR-15». Feltene og reglene for plan-noder står i [`docs/schema/plan-node.md`](../docs/schema/plan-node.md), og id-ene og deklarasjonen for fate-innhold i [`docs/schema/content.md`](../docs/schema/content.md). De gjentas ikke her. Ingen eksisterende regel for plan-noder blir svakere.

**Det noden bygger på:**
- **`fate check plan` leser frontmatter slik:**
  - `PlanChecker.check(at:reader:)` (`Sources/FateCore/Check/PlanChecker.swift`) lister `*.md` i én plan-katalog. Den kjører `NodeValidator.validate` per fil (F og I1), og bygger `PlanGraph` (G1–G5) bare når alle filene består.
  - `NodeValidator` avviser alle nøkler som ikke står i `FrontmatterKey` (`Sources/FateCore/Model/Values.swift`), med regelen F. I dag gir `touches` derfor F.
  - `plan-node.schema.json` har `additionalProperties: false`, og alle feltene er påkrevd. `SchemaDriftTests.påkrevdeFeltOgIngenAndre` krever at `required`, `properties` og `FrontmatterKey` er like.
  - `PlanNode` har ingen plass til felt utover de sju.
  - **Andre brukere av `PlanChecker.check`:** `fate gate` (`GateEngine`, over `PlanSnapshot` med bare `plan/`), `fate guard` (`GuardEngine`), `fate scan` (`Scanner`), `RepoSnapshot` (FateMonitor) og `PlanWriter`. Etter snitt 1 godtar de `touches` med riktig form, og ellers får de samme resultat som før.
  - **`PlanWriter`:** Den endrer bare `status` og `approved` med `FrontmatterPatch`. Den må beholde `touches` uendret.
- **Hvordan `fate content check` kan få tak i `touches`:**
  - `ContentChecker.check(root:reader:)` får roten av prosjektet, der `fate-content.json` ligger. Den gir `ContentReport.files` med `id` for hver innholdsfil som består CF-*.
  - Den leser ikke `plan/` i dag. CD3 sier bare at ingen katalog i `dirs` eller `log_dir` er `plan` eller ligger under `plan/`. CG4 må lese `plan/*.md` fra roten og hente `touches` fra frontmatter.
  - Plan-noder og fate-innhold har samme mønster for id (`NodeID.pattern` og `ContentSchema.idPattern`). En id i `touches` kan derfor ikke skilles fra en node-id på formen. Den kan bare slås opp blant innholdsfilene.
- **Det som mangler:**
  - Et valgfritt felt i skjemaet, i `FrontmatterKey`, `NodeValidator` og `PlanNode`. `SchemaDriftTests` må skille mellom påkrevde og valgfrie felt uten å slippe andre ukjente felt gjennom.
  - Regelen CG4 i `content.md` og i `ContentRule`, med eksempler i `docs/schema/content-examples/`. Et eksempel der er en prosjektrot, og et eksempel for CG4 trenger derfor også `plan/`.

## Snitt
Hvert snitt med en regel har eksempler og en rød test før koden.

- [ ] **Snitt 1: Feltet `touches` i frontmatter.**
  - `touches` er valgfritt. Finnes det, er det en liste av unike verdier som hver følger mønsteret for id. En tom liste (`touches: []`) er lov, som for `depends_on`.
  - Feltet står i `plan-node.schema.json` uten å være påkrevd, og i `FrontmatterKey`, `NodeValidator` og `PlanNode`. Formfeil gir F. `fate check plan` sjekker bare formen og slår ikke opp id-ene.
  - `SchemaDriftTests` sjekker de påkrevde og de valgfrie feltene hver for seg, og `additionalProperties` er fortsatt `false`.
  - Eksemplene i `docs/schema/examples/`: et nytt gyldig eksempel med `touches`, og ugyldige `F-*`-eksempler for `touches` som ikke er en liste, har en verdi som ikke er en id, eller har dupliserte verdier. De står i raden for F-* i tabellen «Regel → eksempel» i `plan-node.md`, sammen med raden for feltet i felttabellen.
  - En test viser at `PlanWriter` beholder `touches` når `status` eller `approved` endres.
  - Alle eksisterende eksempler gir samme resultat som før, og et annet ukjent felt gir fortsatt F. JSON-formen til `fate check`, `fate front` og `fate hasse` er uendret.
- [ ] **Snitt 2: CG4 i `fate content check`.**
  - CG4: hver id i `touches` i en plan-node under `plan/` er `id` til en innholdsfil som består CF-*. Regelen er en kant fra `plan/` til fate-innholdet, slik CG2 er en kant mellom innholdsfiler. Den sjekkes i gruppen CG, sammen med CG1–CG3.
  - En plan-fil som feiler F, gir ingen kanter til CG4. Formen meldes av `fate check plan`.
  - `ContentChecker` leser `plan/*.md` fra roten med den samme `RepoReader`. `ContentRule` får `cg4`.
  - **Det snittet må endre i testene og eksemplene:**
    - **Regelen:** `- **CG4:**` står under «Grafen (CG)» i `content.md`. `RuleCoverage.rules(in:)` (`ExampleCoverageTests.swift`) leser punktene `- **<regel>:**`, så `ExampleCoverageTests.innhold` krever et eksempel `invalid/CG4-*` i `docs/schema/content-examples/`.
    - **Låste tall:** `ExampleCoverageTests.reglene` låser antallet regler i `content.md` til 29, og det blir 30. Listen for `plan-node.md` (`F-*`, `I1`, `G1`–`G5`) er uendret.
    - **Eksemplene:**
      - Et ugyldig eksempel `invalid/CG4-*`, med `plan/` og en node der `touches` har en id som ikke finnes blant innholdsfilene. `ContentExampleTests` finner det med regelen i navnet (`ContentExamples.rule(in:)`) og krever nøyaktig CG4.
      - Et gyldig eksempel med `plan/`, enten i `valid/project-basic/` eller som et eget eksempel. `valid/project-basic/expected.json` endres ikke av CG4.
      - Raden CG1–CG3 i tabellen «Regel → eksempel» blir CG1–CG4.
    - **Golden-filene:** `rules_checked` i golden-filene for `fate content check` (`content-check-*.json`) får `CG4`, og `rules_skipped` i `content-check-invalid-CD1-undeclared-state.json` får den også. Filene lages på nytt med `FATE_UPDATE_GOLDEN=1`.
  - `fate check plan`, `docs/schema/examples/`, `PlanExampleGraphTests`, `fate gate`, `fate guard`, `fate scan` og FateMonitor endres ikke.
- [ ] **Snitt 3: Dokumentasjonen.**
  - `plan-node.md`: teksten «Alle felt er påkrevd» rettes, og `touches` får en forklaring ved siden av `depends_on`.
  - `content.md`: CG4 forklares ved siden av kanten for `requires`, og «Kontrollen: `fate content check`» nevner at `plan/` leses for `touches`.
  - `docs/begreper.md` får begrepet `touches`, og avgrenser det mot `depends_on` og `requires`.
  - README og `fate help` kontrolleres.

## Notat
- **Oppsett:** Noden kjøres med utfører og revisor etter [`docs/arbeidsmaate.md`](../docs/arbeidsmaate.md).
- **Avgjort av fate-eier:**
  - **Kommandoen (snitt 2):** Bare `fate content check` sjekker at id-ene i `touches` finnes. `PlanChecker.check` og `fate check plan` endres ikke utover feltets form i snitt 1, så `fate gate`, `fate guard`, `fate scan` og FateMonitor får samme resultat som før.
  - **Repo uten deklarasjon (snitt 1 og 2):** Ingen ny oppførsel. Formen på `touches` sjekkes med F i `fate check plan`, og `fate content check` gir exit 2 uten deklarasjon, som i dag.
  - **Vern:** `touches` vernes ikke i denne noden. Vernet av felt på en node med `approved: true` avgjøres for alle felt i issue #16.
  - **Ugyldig innhold (snitt 2):** En id regnes som funnet når innholdsfilen består CF-*, fordi en fil som feiler CF-*, ikke har noen gyldig id (CE2 i `content.md`). Andre brudd i innholdet meldes av kontrollen for seg.
  - **Regelnavnet (snitt 2):** CG4 i `content.md`, ikke G6. Regelen er en kant fra `plan/` til fate-innholdet, slik CG2 er en kant mellom innholdsfiler.
  - **JSON (snitt 1):** Ingen endring i JSON-formen til `fate check`, `fate front` eller `fate hasse`.
  - **Plan-filer som feiler F (snitt 2):** En plan-fil som feiler F, gir ingen kanter til CG4. Formen meldes av `fate check plan`, så samme feil gir ikke to brudd.
- **Utenfor noden:**
  - **Wrapped:** Flyttingen av «Berører:» i Wrapped til `touches` gjør fate-eier (ADR-006, konsekvensene).
  - **FateMonitor:** Visningen av `touches` hører til en senere node for FateMonitor.
  - **Forfatterens tekst:** Vakten for forfatterens tekst hører til FOM-14.

## Definition of Done
- [ ] **Snitt 1:** Følgende er oppfylt:
  - En plan-node med gyldig `touches`, også `touches: []`, består `fate check`.
  - Hvert ugyldige eksempel for `touches` avvises med nøyaktig F.
  - Et annet ukjent felt gir fortsatt F.
  - `SchemaDriftTests` sjekker påkrevde og valgfrie felt hver for seg.
  - `PlanWriter` beholder `touches`.
  - JSON-formen til `fate check`, `fate front` og `fate hasse` er uendret.
- [ ] **Snitt 2:** Følgende er oppfylt:
  - `invalid/CG4-*` i `docs/schema/content-examples/` avvises av `fate content check` med nøyaktig CG4.
  - Det gyldige eksempelet med `plan/` består med alle gruppene sjekket.
  - En id i `touches` som peker på en innholdsfil som feiler CF-*, gir CG4.
  - `ExampleCoverageTests` finner 30 regler i `content.md`.
  - `fate check plan` og `PlanExampleGraphTests` er uendret.
- [ ] **Snitt 3:** `plan-node.md` beskriver feltet `touches`, `content.md` beskriver CG4, og `docs/begreper.md` avgrenser `touches` mot `depends_on` og `requires`. README og `fate help` er kontrollert.
- [ ] Alle eksisterende plan-noder og eksempler gir samme resultat som før. Golden-filene er uendret, unntatt `rules_checked` og `rules_skipped` for `fate content check`. Eksisterende tester for `fate check`, `fate gate`, `fate guard`, `fate scan` og `fate merge` har uendret oppførsel.
- [ ] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0 etter hvert snitt.
