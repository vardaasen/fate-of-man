---
id: FOM-13
title: "Innhold ved siden av plan/: egne id-er, kanter og tilstander"
level: strategic
status: active
approved: true
depends_on: ["FOM-04"]
tools: ["read", "edit", "bash"]
---

# FOM-13 · Innhold som ikke er arbeid

> Fra issue vardaasen/fate-of-man#3. Løsningen avgjøres i nodens PR. Noden er strategisk: den lander kontrakten, en første kontroll og en ADR, og oppretter taktiske oppfølgingsnoder med `approved: false`.

## Mål
FateCore kjenner bare arbeid: noder i `plan/` med `depends_on` og statusene `backlog`, `active`, `paused` og `done`, der en node går fremover til `done`. Et skriveprosjekt har i tillegg innhold, altså tekstene arbeidet gjelder, og det trenger noe annet:

1. **Egne id-er og en forutsetningsgraf.** I Wrapped har 34 tekster i `noder/` feltet `forutsetter`, som sier hva leseren må ha lest først. Det er ikke arbeidsrekkefølge, og 23 av 34 tekster står alene; det er riktig at bare forutsetninger blir kanter, og at tekster uten forutsetninger vises som enkeltstående.
2. **Tilstander, overganger og eierskap.** Kravene til tilstander, overganger, kontroller, `godtatt` og hvem som setter hva, står i issue vardaasen/fate-of-man#3 og gjentas ikke her.
3. **Videre byggesteiner som taktiske oppfølgingsnoder.** Ruter (`ruter/`, inkludert tilstandene for ruter og tilbakegang når en tekst går tilbake), Hasse-utlegg av forutsetninger og kobling fra plan-noder til innhold (i dag fritekst som «Berører: WR-14, WR-15») skal ikke blokkere kontrakten, men opprettes av FOM-13 som egne taktiske noder med `approved: false`.
4. **Felles språk for grafer som ikke er arbeid.** Det samme behovet for egne id-er, kanter og tilstander som kan gå tilbake, finnes også i hjelpediagrammene for brukerreiser og arkitektur (#13, der «låst» likner `godtatt`), i banen per node (#24) og i regler med håndhevingsgrad og sammenheng (#26). Kontrakten lages for innholdet i Wrapped, men ADR-en skal si om diagrammene og reglene er innhold etter den samme kontrakten, eller egne typer, og hvorfor. Visningen hører til FateMonitor og avgjøres ikke her.

Målet for FOM-13 er å lande kontrakten slik at et prosjekt kan deklarere innhold ved siden av `plan/`, uten at modellen for plan-noder i `docs/schema/plan-node.md` blir svakere, og slik at FOM-14 kan bygge på kontrakten uten å vente på resten. Wrapped er testtilfellet. `scripts/graphs.py` i Wrapped gjør noe av dette i dag utenfor Fate.

## Snitt
- [x] **Snitt 1: Research og forslag til kontrakt.** Les issue #3, #13, #24 og #26, Wrapped (`noder/`, `ruter/`, `plan/` og `scripts/graphs.py`) og det fate-eier gir fra tidligere prosjekter. Lever et forslag i `docs/research/` med begrepene, tilstandene og overgangene, og et utkast til ADR. Ingen kode. Stopp til fate-eier har bestemt seg.
- [x] **Snitt 2: Kontrakten.** Skjemaet i `docs/schema/` med gyldige og ugyldige eksempler, ADR-en i `docs/decisions.md` og begrepene i `docs/begreper.md`, etter beslutningen fra snitt 1.
- [x] **Snitt 3: Kontrollen.** Den første kontrollen av innholdet, med en rød test per regel, og et syntetisk eksempel med samme struktur som Wrapped (beslutning 11). Før kontrollen bygges, sikres eksemplene fra snitt 2 (`docs/schema/content-examples/`) med to tester:
  1. **Hvert eksempel kjøres.** En test går gjennom alle mappene og krever at hvert eksempel i `valid/` godtas, og at hvert i `invalid/` avvises med nøyaktig regelen i mappenavnet. Testen erstatter skriptene som utføreren og revisoren brukte i snitt 2, og som ikke er i repoet. Regler som ikke kan bæres av et eksempel i git (symlenker, CL1), lages av testen selv.
  2. **Regler og eksempler dekker hverandre.** En test krever at hver regel i `docs/schema/content.md` har minst ett eksempel i `invalid/`, og at hvert eksempel viser til en regel som finnes. Det samme gjelder `docs/schema/plan-node.md` og `examples/`.
  3. **Ett navn på eksemplene.** Repoet bruker i dag tre navn på eksemplene («fixture», `examples` og «fasit»), og «fasit» brukes også om den lagrede utdataen i `JSONGoldenTests`. Etter regelen i `docs/begreper.md` er identifikatoren begrepet:
     - `examples` defineres i `docs/begreper.md`: mappene `valid/` og `invalid/` med eksempler som en implementasjon må godta eller avvise med regelen i mappenavnet (engelsk faguttrykk: conformance suite). Definisjonen forklarer enkelt hva eksemplene er, hvorfor de finnes, og at de hører til Fate og ikke til prosjektene som bruker Fate.
     - `golden` defineres for seg: lagret utdata fra CLI-en som ny kode må gi likt (engelsk faguttrykk: golden files).
     - «fixture» føres inn i _Avoid_-tabellen sammen med radene fra ADR-006, og byttes ut i dokumentene. `FixtureFileTests` får et navn som stemmer med `examples`.
Oppfølgingsnodene fra punkt 3 og 4 under Mål og fra ADR-006 lages med `approved: false`, én node per snitt, så hvert snitt har én ting revisoren kan vurdere. Noden for gaten kommer først, fordi loggene ikke er vernet på en fate-agentgren før CB-reglene finnes.
- [x] **Snitt 4: Noden «fate gate for innhold».** CB0–CB5 fra `docs/schema/content.md`, bygd på diff-motoren i `fate gate`, med de 12 eksemplene som venter i `content-examples/`. Avhenger av FOM-13 og FOM-16 (ADR-006). Issue #31 om kataloger som mangler, nevnes i noden som beslektet.
- [ ] **Snitt 5: Noden for kobling fra plan-noder til innhold.** Det valgfrie feltet `touches` med id-er og grafregelen for det (beslutning 4).
- [ ] **Snitt 6: Noden for ruter.** Ordnede lister med tekst-id-er, nøstede ruter, tilstandene for ruter, tilbakegang når en tekst går tilbake, og spørsmålene som er utsatt i beslutning 5–7.
- [ ] **Snitt 7: Noden for Hasse-utlegg av forutsetninger.** Nedenfra og opp, der bare forutsetninger blir kanter og tekster uten forutsetninger vises som enkeltstående.
- [ ] **Snitt 8: Noden for hjelpediagrammer skrevet for hånd.** En egen innholdstype etter ADR-006, med «låst» som sluttilstand (#13).
- [ ] **Snitt 9: Noden for reglene.** En egen innholdstype etter ADR-006, med graden som felt av slaget `computed` og «følger av» og «støtter» som `edge` (#26).

## Beslutninger før snitt 2
Fate-eier har besvart spørsmålene i del 6 av `docs/research/fom-13-innhold-og-grafer.md` (snitt 1, PR #28). Numrene følger spørsmålene. Snitt 2 og 3 bygger på disse, og ADR-en i snitt 2 begrunner dem.

1. **Feltnavn:** Kontrakten bruker engelske feltnavn, som `docs/schema/plan-node.md`. Tilstandene (`skisse`, `utkast`, `godkjent` …) er verdier som innholdstypen deklarerer, så Wrapped beholder sine navn.
2. **Deklarasjon:** Innholdstypene og hvilke kataloger som er fate-innhold, deklareres i en fil i prosjektets repo. Poolen gir bare en mal.
3. **Kjerne:** Alternativ C. Kjernen leser innholdstypene som data. FOM-13 bygger bare det tekster trenger.
4. **Kobling fra node til innhold:** Et valgfritt felt `touches` i plan-noden, først bare med id-er. Hører til oppfølgingsnoden.
5. **Ruter og forutsetninger:** Utsatt til oppfølgingsnoden for ruter. Utgangspunkt: en forutsetning som mangler eller kommer etter, gir en merknad, ikke et brudd.
6. **Samme tekst flere ganger i en rute:** Utsatt til ruter. Utgangspunkt: en merknad, og lesetiden telles hver gang teksten leses.
7. **Bindetekst:** Teksten mellom tekstene i en rute heter bindetekst, og «overgang» betyr bare tilstandsovergang. Nytt navn på `overganger-skrevet` avgjøres i noden for ruter.
8. **Kontroll av egen tekst:** `fate gate` avviser kontroller på fate-tekst som er endret i samme diff. Teksten kontrolleres da fra en annen gren eller av fate-eier. Wrapped blir et git-repo, lokalt og uten krav om remote; det gjør fate-eier selv.
9. **«Låst» i #13:** Det samme som `godkjent`. Diagrammer er hjelpemidler og styrer ikke arbeidet.
10. **Rekkevidde:** Snitt 2 og 3 lander bare tekster med forutsetninger. Ruter, diagrammer og regler blir taktiske noder.
11. **Eksempel:** Et lite syntetisk eksempel med samme struktur som Wrapped, uten ekte navn. Wrapped brukes som manuell akseptansetest lokalt og versjoneres ikke i fate-of-man.
12. **Metadata i brødteksten:** Sentralt problem, Karakterer, Belegg og Fra dagens tekst er notater som ikke telles med i fate-teksten. Kildestatus blir `kilder` og `kildetype`, og Lesetid blir `lesetid-mål`, med engelske feltnavn etter beslutning 1.
13. **Lagring av tilstand:** Alternativ 4. Sannheten er en hendelseslogg som bare kan få nye hendelser, og frontmatter er en projeksjon av den. Loggen ligger i filer i git. Aktøren følger av grenen, slik `approved` gjør i dag: hendelsene til fate-eier kommer fra hovedgrenen, og på en fate-agentgren kan bare agentens hendelsestyper legges til, uten at eksisterende hendelser endres eller slettes. `fate gate` er grensen; vakten trengs ikke for loggen, så linje 188 i research-fila rettes i ADR-en. En egen identitet per agent, eventuelt i en database, er en senere utvidelse.

## Definition of Done
- [ ] Et prosjekt kan deklarere innhold ved siden av `plan/` (egne id-er, kanter og tilstander i samsvar med kravene i issue vardaasen/fate-of-man#3). Kontrakten er normativt beskrevet i `docs/schema/`, med gyldige og ugyldige eksempler.
- [ ] En første kontroll av innholdet, tilsvarende `fate check plan`, avviser ukjente id-er, sykler og ugyldige tilstandsoverganger. Hver regel har et eksempel i `invalid/`.
- [ ] `swift test` kjører alle eksemplene for innhold, og en test sikrer at reglene i skjemaene og eksemplene dekker hverandre, både for innhold og for plan-noder.
- [ ] Et syntetisk eksempel med samme struktur som Wrapped passerer kontrollen (beslutning 11), der bare forutsetninger blir kanter og tekster uten forutsetninger står som enkeltstående.
- [ ] Beslutningen er logget som ADR i `docs/decisions.md`, og nye begreper står i `docs/begreper.md`. ADR-en sier om hjelpediagrammene (#13) og reglene (#26) er innhold etter kontrakten, eller egne typer.
- [ ] FOM-13 oppretter taktiske noder i `plan/` med `approved: false` for:
  - ruter (ordnede lister med tekst-id-er, inkludert nøstede ruter, tilstandene for ruter og regelen om at en godkjent rute går tilbake når en tekst i den går tilbake)
  - Hasse-utlegg av forutsetninger (nedenfra og opp, der bare forutsetninger blir kanter og tekster uten forutsetninger vises som enkeltstående)
  - kobling fra plan-noder til innhold
  - «fate gate for innhold» (CB0–CB5, ADR-006)
  - hjelpediagrammer skrevet for hånd og reglene, som egne innholdstyper (ADR-006)
- [ ] `swift test` er grønn, og eksisterende tester for plan-noder har uendret oppførsel. Et testnavn kan endres etter punkt 3 i snitt 3.
