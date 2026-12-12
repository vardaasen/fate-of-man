---
id: FOM-24
title: "Ruter"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-13"]
tools: ["read", "edit", "bash"]
---

# FOM-24 · Ruter

> Oppfølgingsnode fra FOM-13 snitt 6 (beslutning 5–7 og 10 i `plan/13`, punkt 3, 5–7 og 10 i ADR-006).

## Mål
En rute er en ordnet liste av tekst-id-er og andre ruter, med egne tilstander. En rute med tilstanden `godkjent` går tilbake når en tekst i den går tilbake. Kontrakten for fate-innhold står i [`docs/schema/content.md`](../docs/schema/content.md), og beslutningene i ADR-006 i [`docs/decisions.md`](../docs/decisions.md). Tilstandene for en rute er skissert i tabellen «Rute» i [`docs/research/fom-13-innhold-og-grafer.md`](../docs/research/fom-13-innhold-og-grafer.md). Ingen av dem gjentas her. Eksisterende regler for tekster og plan-noder blir ikke svakere.

**Det noden bygger på:**
- **En rute som innholdstype (alternativ C):** En rute kan deklareres som en egen type i `fate-content.json`, med `dirs`, `id_prefix`, `states`, `create`, `forward`, `backward` og `regress`, slik tekster gjør. Tilstandene, `writers` og loggen kan brukes uendret.
- **Felt som mangler:**
  - **En ordnet liste:** `edge` er en liste av unike id-er, og CG3 behandler den som en mengde kanter. En rute er ordnet og kan ha samme tekst flere ganger (beslutning 6), direkte eller gjennom underruter. Det trengs et nytt slag felt, der rekkefølgen og gjentakelser er en del av verdien, og der `target_types` kan peke på typen selv (nøstede ruter).
  - **Lesetid på tvers av filer:** `computed` regner lesetiden av ordene i filens egen `fate_text` (`ContentReplay.readingTime`). Rutens lesetid er summen av tekstene og bindetekstene, flatet ut gjennom underrutene, og leser andre filer.
  - **Krav på tvers av filer:** Kravene i `forward` (`{field, in}` og `{accepted}`) leser bare innholdets egne felt. ADR-006 bygger på dette («avspillingen er uavhengig per id»). Kravet om at alle tekstene i ruten er `godkjent`, leser den effektive tilstanden til andre filer.
- **Tilbakegang:** I dag er tilbakegangen per fil. `regress` sier hvilken tilstand en tilstand går tilbake til når filens egen `fate_text` er endret etter at tilstanden ble satt. En rute går i tillegg tilbake etter den effektive tilstanden til andre filer, og når tekstlisten eller rekkefølgen er endret. Maskinen skriver aldri hendelser, så rutens tilbakegang må utledes som en effektiv verdi, slik `TX-6` i `valid/project-basic/` er `til-kontroll` effektivt.
- **Avtrykket:** `text_hash` er avtrykket av `fate_text` alene. Revisoren i FOM-13 snitt 1 påpekte at avtrykket for en rute må dekke både tekstlisten og bindetekstene. Ellers kan en gammel godkjenning gjelde for en ny rekkefølge. I dag er en `edge`-liste i frontmatter ikke en del av `fate_text` og vernes ikke av loggen.
- **Merknader:** `fate content check` har i dag bare brudd. `ContentReport.diagnostics` er brudd med en `ContentRule`, og et brudd gir exit 1. Beslutning 5 og 6 sier merknad, ikke brudd. Det finnes ingen merknad i rapporten, i tekstutdataene eller i JSON-formen.
- **Id-prefikset:** CD3 forbyr at to typer har samme `id_prefix`. I Wrapped deler tekster og ruter prefikset `WR-`.

**Hva Wrapped har i dag** (lest, ikke endret):
- **7 ruter i `ruter/`:** WR-40–45 og WR-50.
  - Frontmatter har fire felt: `id`, `tittel`, `lesetid` (for eksempel `5 min`) og `tekster`.
  - Brødteksten har Lesetid, Sentralt problem, Karakterer og Fra dagens tekst, og en «Lesefølge» som i alle sju er «Foreløpig, ikke bestemt.»
  - Ingen rute har bindetekst eller en overskrift for den.
- **Nøsting:** WR-50 inneholder fire ruter (WR-40–43) og to tekster (WR-34 og WR-24). Flatet ut er det 25 tekster, og WR-6 og WR-19 står der to ganger hver.
- **Forutsetningene:** Det er 34 tekster og 12 kanter.
  - **Rutene uten underruter:** De seks rutene har til sammen ni forutsetninger som mangler i ruten, og ingen som kommer senere. Det stemmer med ADR-006.
    - WR-40: WR-9 ← WR-8.
    - WR-42: WR-19 ← WR-18.
    - WR-43: WR-19 ← WR-18, WR-21 ← WR-20 og WR-25 ← WR-24.
    - WR-44: WR-5 ← WR-3, WR-5 ← WR-4, WR-25 ← WR-24 og WR-29 ← WR-28.
  - **WR-50:** I tillegg mangler tre i WR-50: WR-9 ← WR-8, WR-19 ← WR-18 og WR-21 ← WR-20. Én kommer senere, fordi WR-24 står etter WR-25. ADR-006 teller ikke disse fire med i de ni.
  - **Tekster utenfor rutene:** WR-4, WR-8, WR-18 og WR-28 står ikke i noen rute. Alle fire er forutsetning for tekster som står i ruter.

## Snitt
Hvert snitt med en regel har eksempler i `docs/schema/content-examples/` og en rød test før koden. Nye regler står som `- **<regel>:**` i `content.md`, så `ExampleCoverageTests` krever et ugyldig eksempel for hver, og antallet regler i `ExampleCoverageTests.reglene` følger med. Hvert snitt utvider et gyldig eksempel med ruter, med samme struktur som Wrapped og uten ekte navn (beslutning 11).

- [ ] **Snitt 1: Den ordnede listen.**
  - Et nytt slag felt for en ordnet liste av id-er, der gjentakelser er lov, i `content-types.schema.json`, `ContentDeclaration` og `content.md`.
  - Formen sjekkes med CD2 (deklarasjonen) og CF1 (frontmatter). Hver id er en innholdsfil av en type i `target_types` (CG2).
  - En type for ruter i et gyldig eksempel. Tekstene i eksemplene får samme resultat som før.
- [ ] **Snitt 2: Nøstede ruter.**
  - En rute kan stå i en annen rute. Listen flates ut gjennom underrutene.
  - Sykler og dybde etter svaret fra fate-eier, som brudd i gruppen CG.
  - En ny regel i `ContentRule` endrer `rules_checked` og `rules_skipped` i golden-filene for `fate content check`: `content-check-valid-project-basic.json`, `content-check-invalid-CD1-undeclared-state.json` og `content-check-invalid-CT3-requirements-unmet.json`. De lages på nytt med `FATE_UPDATE_GOLDEN=1`, og bare de feltene endres.
- [ ] **Snitt 3: Merknader og forutsetninger i ruten.**
  - `fate content check` får merknader ved siden av brudd, i rapporten, i tekstutdataene og i JSON-formen. Exit-koden følger svaret fra fate-eier.
  - Den første merknaden: en forutsetning (`requires`) som mangler i den utflatede ruten eller kommer senere i den (beslutning 5).
  - Eksisterende eksempler får ingen merknad, og bruddene og exit-koden er de samme som før.
  - Merknadene endrer JSON-formen til `fate content check`. Golden-filene `content-check-valid-project-basic.json`, `content-check-invalid-CD1-undeclared-state.json` og `content-check-invalid-CT3-requirements-unmet.json` oppdateres med det nye feltet, eller er uendret hvis fate-eier vil at feltet utelates når det ikke er noen merknader (spørsmål 4).
- [ ] **Snitt 4: Samme tekst flere ganger.**
  - En tekst som står mer enn én gang i den utflatede ruten, gir en merknad (beslutning 6).
- [ ] **Snitt 5: Rutens lesetid.**
  - Et felt av slaget `computed` for ruten, regnet av ordene i tekstene i den utflatede ruten, og i bindetekstene hvis fate-eier sier det. En tekst som står to ganger, telles to ganger (beslutning 6).
  - Lesetiden vises i `readingTime` per fil, som for tekster. Golden-filene for `fate content check` endres ikke, fordi eksemplene i dem ikke har ruter.
- [ ] **Snitt 6: Bindeteksten og rutens avtrykk.**
  - Rutens `fate_text` og avtrykket eller avtrykkene i rutens hendelser, etter utveien fate-eier velger i spørsmål 2.
  - En godkjenning gitt for én liste og én bindetekst gjelder ikke etter at en av dem er endret.
- [ ] **Snitt 7: Krav på tvers av filer.**
  - En ny form for klausul i `requires`, som krever en effektiv tilstand i alle filene i en liste, også gjennom underrutene. Den gjør overgangen fra tilstanden med navnet fra spørsmål 7 (i dag `overganger-skrevet`) til `godkjent` mulig for en rute.
  - CT3 avviser overgangen når en tekst i ruten ikke har den tilstanden.
- [ ] **Snitt 8: Tilbakegang etter andre filer.**
  - Den effektive tilstanden til en rute går tilbake når en tekst i den går tilbake, når bindeteksten endres, og når listen endres. Hvilke tilstander den går tilbake til, følger av utveien i spørsmål 2 og svaret på spørsmål 9. Bare utvei 1 og 2 beholder skillet i tabellen «Rute» i research-fila.
  - Tilbakegangen vises som effektiv tilstand og skrives ikke i loggen.
- [ ] **Snitt 9: Dokumentasjonen.**
  - `content.md` beskriver ruter, merknader og tilbakegang på tvers av filer i prosa. `docs/begreper.md` får begrepene rute og merknad og avgrenser bindetekst.
  - README og `fate help` kontrolleres mot utdataene fra `fate content check`.

## Notat
- **Oppsett:** Noden kjøres med utfører og revisor etter [`docs/arbeidsmaate.md`](../docs/arbeidsmaate.md).
- **Spørsmål til fate-eier:**
  1. **Id-prefikset, før snitt 1:** CD3 forbyr samme `id_prefix` for to typer, men tekster og ruter i Wrapped deler `WR-`. Skal rutene i Wrapped få et eget prefiks, eller skal CD3 endres slik at to typer kan dele prefiks?
  2. **Listen og avtrykket, før snitt 1:** Hvor står rutens liste, og hva dekker avtrykket? Tabellen «Rute» i research-fila gir to ulike tilbakeganger: en endret bindetekst gir tilstanden før `godkjent`, og en endret liste gir `rekkefølge-bestemt`. Med ett avtrykk for begge kan et øyeblikksbilde ikke skille dem. Utveiene er:
     1. **Listen i loggen som en verdi:**
        - *Kontrakten:* Den trenger tilbakegang når en verdi endres. I dag utløses `regress` bare når `fate_text` endres (`content.md`, «Deklarasjonen» og «Effektiv verdi»: `value` er verdien fra den siste hendelsen, uansett avtrykk).
        - *Gaten:* Listen vernes av CB1 og `writers` uten noe nytt.
     2. **Listen i frontmatter, med ett avtrykk for listen og ett for bindeteksten:**
        - *Kontrakten:* Den trenger et nytt felt for avtrykk i hendelsene og i `content-event.schema.json`.
        - *Gaten:* `plain` og `edge` vernes ikke av CB-reglene, så listen i frontmatter vernes bare gjennom avtrykket. CB5 må sjekke det nye avtrykket også.
     3. **Listen i frontmatter, med ett felles avtrykk:**
        - *Kontrakten:* Endret liste og endret bindetekst gir samme tilbakegang, og skillet fra tabellen «Rute» forsvinner.
        - *Gaten:* Den trenger ikke noe nytt utover CB5 for det felles avtrykket.
  3. **Nøstede ruter, før snitt 2:** Hvor dypt kan ruter nøstes? Er en sykel mellom ruter et brudd?
  4. **Merknader, før snitt 3:** Hva skjer når en forutsetning mangler i ruten eller kommer senere i den (beslutning 5)? Utgangspunktet er en merknad. Hvordan vises merknader i `fate content check`, i tekst og i JSON, og påvirker de exit-koden? Skal feltet for merknader i JSON utelates når det er tomt? Da er golden-filene i snitt 3 uendret.
  5. **Samme tekst flere ganger, før snitt 4:** Er det en merknad (beslutning 6), og telles lesetiden hver gang?
  6. **Lesetiden, før snitt 5:** Telles bindeteksten med i rutens lesetid? Hva er lesetiden for en tekst som ennå ikke har noen ord?
  7. **Bindeteksten, før snitt 6:** Er bindeteksten rutens `fate_text`, under én overskrift eller én per mellomrom? Hva blir det nye navnet på `overganger-skrevet` (beslutning 7)?
  8. **Underruter i kravet, før snitt 7:** Krever `godkjent` for WR-50 at underrutene selv er `godkjent`, eller bare at tekstene i dem er det?
  9. **Tilbakegangen, før snitt 8:** Hvilke tilstander i en tekst får en godkjent rute til å gå tilbake: alle som står før `godkjent`, eller en liste? Står regelen i deklarasjonen (en ny nøkkel ved siden av `regress`) eller i kjernen? Hvilke tilstander ruten går tilbake til når listen eller bindeteksten endres, følger av utveien i spørsmål 2:
     1. Med utvei 1 trengs en tilbakegang når verdien endres, til `rekkefølge-bestemt`, ved siden av `regress` for bindeteksten.
     2. Med utvei 2 gir hvert avtrykk sin egen tilbakegang.
     3. Med utvei 3 går ruten tilbake til samme tilstand for begge.
- **Utenfor noden:**
  - **Wrapped:** Migreringen av `ruter/` i Wrapped til typen for ruter gjør fate-eier. Det gjelder prefikset, `lesetid` til et heltall og eventuelt bindetekst.
  - **Gaten:** FOM-21 gir det generelle vernet med CB0–CB5 og kjenner ikke ruter. Vern i gaten for det som bare gjelder ruter, for eksempel et eget avtrykk eller vern av listen i frontmatter, hører til en senere node etter FOM-21 og FOM-24.
  - **FateMonitor:** Visningen av ruter hører til en senere node for FateMonitor.
  - **Scrivener:** Scrivener-byggingen i Wrapped hører til Wrapped og ikke til Fate.

## Definition of Done
- [ ] **Snitt 1:** En deklarasjon med en type for ruter består CD. En rute med en ordnet liste med gjentakelser består CF1. En id i listen som ikke finnes eller er av feil type, gir CG2. Hver ny regel har et ugyldig eksempel med nøyaktig regelen i navnet.
- [ ] **Snitt 2:** En nøstet rute flates ut i riktig rekkefølge i et gyldig eksempel. En sykel mellom ruter, og for dyp nøsting hvis fate-eier begrenser den, gir den regelen fate-eier har valgt. I golden-filene for `fate content check` er bare `rules_checked` og `rules_skipped` endret.
- [ ] **Snitt 3:** En forutsetning som mangler eller kommer senere, gir en merknad i tekst og JSON, med exit-koden fate-eier har valgt. Alle eksisterende eksempler gir de samme bruddene og den samme exit-koden som før. Golden-filene for `fate content check` er bare endret med feltet for merknader, hvis det skrives når det er tomt.
- [ ] **Snitt 4:** En tekst som står to ganger i den utflatede ruten, gir en merknad og ingen brudd.
- [ ] **Snitt 5:** Rutens lesetid i et gyldig eksempel er summen fate-eier har bestemt, med en tekst som står to ganger telt to ganger. Verdien vises i JSON ved siden av tekstenes lesetid.
- [ ] **Snitt 6:** En godkjenning gitt for én liste og én bindetekst gjelder ikke etter at en av dem er endret. Det er vist med eksempler, etter utveien fate-eier har valgt i spørsmål 2.
- [ ] **Snitt 7:** Overgangen til `godkjent` for en rute, fra tilstanden med navnet fra spørsmål 7, avvises med CT3 når en tekst i den ikke er `godkjent`, og godtas når alle er det.
- [ ] **Snitt 8:** En godkjent rute går effektivt tilbake når en tekst i den har gått tilbake, og når listen eller bindeteksten er endret, til tilstandene som følger av svaret på spørsmål 2 og 9. Det er vist med eksempler, og loggen er uendret.
- [ ] **Snitt 9:** `content.md` og `docs/begreper.md` beskriver ruter og merknader. README og `fate help` er kontrollert.
- [ ] Alle eksisterende eksempler for innhold og plan-noder gir samme resultat som før. Golden-filene endres bare i snitt 2 og 3, som beskrevet der.
- [ ] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0 etter hvert snitt.
