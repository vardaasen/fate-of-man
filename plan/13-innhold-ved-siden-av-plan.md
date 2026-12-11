---
id: FOM-13
title: "Innhold ved siden av plan/: egne id-er, kanter og tilstander"
level: strategic
status: backlog
approved: false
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
- [ ] **Snitt 1: Research og forslag til kontrakt.** Les issue #3, #13, #24 og #26, Wrapped (`noder/`, `ruter/`, `plan/` og `scripts/graphs.py`) og det fate-eier gir fra tidligere prosjekter. Lever et forslag i `docs/research/` med begrepene, tilstandene og overgangene, og et utkast til ADR. Ingen kode. Stopp til fate-eier har bestemt seg.
- [ ] **Snitt 2: Kontrakten.** Skjemaet i `docs/schema/` med gyldige og ugyldige fixtures, ADR-en i `docs/decisions.md` og begrepene i `docs/begreper.md`, etter beslutningen fra snitt 1.
- [ ] **Snitt 3: Kontrollen.** Den første kontrollen av innholdet, med en rød test per regel, og Wrapped eller en anonymisert kopi som fixture.
- [ ] **Snitt 4: Oppfølgingsnodene.** De taktiske nodene med `approved: false` fra punkt 3 under Mål, og fra punkt 4 der ADR-en gjør diagrammer eller regler til innhold.

## Definition of Done
- [ ] Et prosjekt kan deklarere innhold ved siden av `plan/` (egne id-er, kanter og tilstander i samsvar med kravene i issue vardaasen/fate-of-man#3). Kontrakten er normativt beskrevet i `docs/schema/`, med gyldige og ugyldige fixtures.
- [ ] En første kontroll av innholdet, tilsvarende `fate check plan`, avviser ukjente id-er, sykler og ugyldige tilstandsoverganger. Hver regel har en fixture i `invalid/`.
- [ ] Wrapped (eller en anonymisert kopi i fixtures) passerer kontrollen, der bare forutsetninger blir kanter og tekster uten forutsetninger står som enkeltstående.
- [ ] Beslutningen er logget som ADR i `docs/decisions.md`, og nye begreper står i `docs/begreper.md`. ADR-en sier om hjelpediagrammene (#13) og reglene (#26) er innhold etter kontrakten, eller egne typer.
- [ ] FOM-13 oppretter taktiske noder i `plan/` med `approved: false` for:
  - ruter (ordnede lister med tekst-id-er, inkludert nøstede ruter, tilstandene for ruter og regelen om at en godkjent rute går tilbake når en tekst i den går tilbake)
  - Hasse-utlegg av forutsetninger (nedenfra og opp, der bare forutsetninger blir kanter og tekster uten forutsetninger vises som enkeltstående)
  - kobling fra plan-noder til innhold
- [ ] `swift test` er grønn, og eksisterende tester for plan-noder er uendret.
