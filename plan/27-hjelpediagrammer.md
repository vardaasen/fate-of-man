---
id: FOM-27
title: "Hjelpediagrammer skrevet for hånd"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-13"]
tools: ["read", "edit", "bash"]
---

# FOM-27 · Hjelpediagrammer skrevet for hånd

> Oppfølgingsnode fra FOM-13 snitt 8 (beslutning 9 i `plan/13`, «Hjelpediagrammer (#13) og regler (#26)» i ADR-006, issue #13).

## Mål
Hjelpediagrammer skrevet for hånd, som brukerreiser, beslutningskart og arkitektur tegnet for hånd, er fate-innhold med en egen innholdstype. «Låst» er sluttilstanden, og tilbakegangen ved endring er den samme som for tekster. Diagrammene er hjelpemidler og styrer ikke arbeidet (beslutning 9). Kontrakten står i [`docs/schema/content.md`](../docs/schema/content.md), og avgrensningen i ADR-006 i [`docs/decisions.md`](../docs/decisions.md). De gjentas ikke her.

**Modellen: én fil per diagram** (avgjort av fate-eier, se `## Notat`):
- **Id-er:** Én innholdsfil og én id per diagram, med eget `id_prefix` for typen.
- **Kanter:** Diagrammet, med bokser, kanter, rekkefølge og merkelapper, står i `fate_text`, for eksempel som Mermaid-kilde i en kodeblokk. Kjernen ser ikke kantene, og CG2 og CG3 sjekker dem ikke. Det godtas, fordi diagrammene ikke styrer arbeidet.
- **Loggen og tilbakegangen:** Én logg per diagram. En endret boks eller kant gir et nytt `text_hash`, og `låst` går tilbake etter `regress`, som for tekster.

**Det typen bruker uendret:**
- **Deklarasjonen:** En type i `fate-content.json` med egne `dirs`, eget `id_prefix`, `states` som slutter med `låst`, `create`, `forward`, `backward` og `regress`. «Låst» er en tilstandsverdi som `godkjent`, og kjernen kjenner ikke navnet.
- **Låsing:** Samme modell som tekstene i `content-examples/fate-content.json`. `writers` for `state` er `owner`, så bare fate-eier flytter tilstanden, låser og låser opp med `backward: any_earlier`. `create.writers` har både `agent` og `owner`, så agenten kan opprette et diagram i en tilstand fra `create.states` og endre diagramteksten fritt. `writers` gjelder hele feltet `state`. Det innføres ikke `writers` per tilstand eller per overgang.
- **Kontrollen:** `fate content check` sjekker typen med CL–CP som andre typer, med CT4 for en aktør utenfor `writers`.
- **Ingen ny regel:** Det trengs ingen ny regel i `ContentRule` og ikke noe nytt slag felt. Antallet regler som `ExampleCoverageTests.reglene` låser, og golden-filene for `fate content check` er derfor uendret. Innfører et snitt likevel en regel, skal det snittet si hvilke låste tall og golden-filer som endres.

**Det som mangler:**
- **Eksempler:** Det finnes ingen type for diagrammer i eksemplene. Den felles deklarasjonen `docs/schema/content-examples/fate-content.json` beskriver tekster. Et eksempel for diagrammer har derfor sin egen deklarasjon, som avviker med vilje («Deklarasjonen i eksemplene» i `content.md`).
- **Testen av `expected.json`:** Bare `valid/project-basic/expected.json` testes (`ContentExampleTests.projectBasicStemmerMedExpectedJSON`). Et eksempel for diagrammer med sin egen `expected.json` blir ikke sjekket uten en endring i testen.

**Forkastet alternativ: én fil per element.** Hver boks er en innholdsfil med kanter i `edge`-felt, slik tekstene i Wrapped har `forutsetter`. CG2 ville sjekket kantene, men `edge` står i frontmatter og er ikke en del av `text_hash`. En endret kant ville derfor ikke gitt tilbakegang fra `låst`. Det ville også krevd avtrykk for kantene, et krav på tvers av filer for å låse hele diagrammet (som snitt 7 i FOM-24) og et nytt slag felt for rekkefølge og merkelapper. Fate-eier forkastet det fordi modellen med én fil per diagram gir tilbakegangen uten noe nytt i kontrakten.

## Snitt
Hvert snitt med en regel har eksempler i `docs/schema/content-examples/` og en rød test før koden. Ingen snitt er ventet å gi en ny regel.

- [ ] **Snitt 1: Typen for diagrammer og «låst».**
  - Et gyldig eksempel med sin egen deklarasjon og en type for diagrammer. `states` slutter med `låst`, `writers` for `state` er `owner`, `backward` er `any_earlier`, og `regress` fra `låst` er som for tekster. Eksempelet har en brukerreise med en sykel og et beslutningskart med merkede kanter, begge som Mermaid-kilde.
  - **Mermaid i `fate_text`:** Etter «`text_hash`» i `content.md` er `fate_text` linjene etter overskriften fra `fate_text.heading`, til neste ATX-overskrift utenfor en kodeblokk med like mange eller færre `#`. En kodeblokk med Mermaid under overskriften blir derfor en del av `fate_text` og `text_hash`, med linjene som åpner og lukker blokken. En linje i blokken som ser ut som en overskrift, avslutter ikke seksjonen. En blokk som ikke lukkes, varer til slutten av filen og tar med alt etter den.
  - **Normaliseringen:**
    - *Det som fjernes:* BOM, CRLF og CR alene (blir LF), mellomrom og tabulatorer på slutten av linjene, og tomme linjer først og sist.
    - *Mermaid:* Ingen av delene endrer betydningen av Mermaid-kilden, fordi Mermaid ikke bruker blanktegn på slutten av linjen eller tomme linjer først og sist.
    - *Innrykk:* Innrykk og mellomrom inne i linjen beholdes. Derfor gir en endring i innrykket et nytt avtrykk og tilbakegang, selv om Mermaid tegner det samme. Det gir tilbakegang for mye, aldri for lite.
    - *Prosa utenfor blokken:* Prosa under samme overskrift er også en del av `fate_text`. To mellomrom på slutten av en linje (hardt linjeskift i Markdown) fjernes, så en endring bare i dem gir ikke tilbakegang.
  - **Testen av `expected.json`:** `ContentExampleTests` utvides slik at `expected.json` sjekkes i hvert gyldige eksempel som har en, ikke bare i `valid/project-basic/`. Eksempelet for diagrammer har sin egen `expected.json` med `state` og `effective_state`.
  - **Låsing:** Låsing fra `agent` gir nøyaktig CT4 i et ugyldig eksempel.
- [ ] **Snitt 2: Endring og opplåsing.**
  - Et låst diagram der en kant i Mermaid-kilden er endret, har `regress[låst]` som effektiv tilstand i `expected.json`.
  - Et låst diagram der bare blanktegn på slutten av linjene eller tomme linjer først og sist er endret, er fortsatt `låst` effektivt.
  - I et gyldig eksempel låser fate-eier opp med `backward`, agenten endrer diagramteksten, og fate-eier flytter tilstanden og låser på nytt. Den effektive tilstanden er `låst` igjen ved det nye avtrykket.
- [ ] **Snitt 3: Dokumentasjonen.**
  - `content.md` beskriver typen for diagrammer, «låst» og Mermaid i `fate_text`, og sier at `expected.json` sjekkes i hvert gyldige eksempel som har en.
  - `docs/begreper.md` får hjelpediagram og avgrenser det mot diagrammer hentet fra kode og mot Hasse-diagrammet for plan-noder.
  - README og `fate help` kontrolleres.

## Notat
- **Oppsett:** Noden kjøres med utfører og revisor etter [`docs/arbeidsmaate.md`](../docs/arbeidsmaate.md).
- **Avgjort av fate-eier:**
  - **Modellen:** Én fil per diagram. Kantene står i `fate_text`, for eksempel som Mermaid-kilde, så en endret kant gir tilbakegang gjennom `text_hash` uten noe nytt i kontrakten. Det trengs ikke noe krav på tvers av filer, og FOM-27 avhenger ikke av FOM-24. At kjernen ikke ser kantene, og at CG2 og CG3 ikke sjekker dem, godtas, fordi diagrammene ikke styrer arbeidet.
  - **Låsing (snitt 1):** `writers` for `state` er `owner`. Bare fate-eier flytter tilstanden, låser, og låser opp med `backward`. `create.writers` har både `agent` og `owner`, så agenten kan opprette et diagram i en tilstand fra `create.states` og endre diagramteksten fritt. Det innføres ikke `writers` per tilstand eller per overgang (rettelse fra fate-eier etter runde 2).
  - **Sykler og rekkefølge:** Faller bort med modellen. Rekkefølge og merkelapper står i diagramteksten, og det trengs ikke noe nytt slag felt.
  - **Avvik mot koden:** Hører ikke til denne noden (se «Utenfor noden»).
  - **Diagrammer for fate-of-man:** Ikke i denne noden (se «Utenfor noden»).
- **Utenfor noden:**
  - **Avvik mot koden:** Avvik mellom et håndtegnet arkitekturdiagram og det som er avledet av `Package.swift` er et funn etter ADR-006. Løsningen er ikke avgjort, og saken står i issue #39. En kodeblokk som ikke lukkes i `fate_text`, står i issue #40.
  - **Diagrammer for fate-of-man:** fate-of-man får ikke egne diagrammer eller sin egen `fate-content.json` i denne noden. Det avgjøres når FOM-21 er levert, fordi CB-reglene da verner loggene på agentgrenene.
  - **FateMonitor:** Visningen av diagrammene i FateMonitor (spørsmål 4 i #13) hører til en senere node.
  - **Plan og diagrammer:** Koblingen fra plan-noder til diagrammene hører til FOM-23 (`touches`).
  - **Utlegget:** Utlegget hører til FOM-25 og FOM-26.
  - **Reglene:** Reglene (#26) hører til snitt 9 i FOM-13.
  - **Banen per node:** Banen per node (#24) er ikke innhold (ADR-006).

## Definition of Done
- [ ] **Snitt 1:** Følgende er oppfylt:
  - Et gyldig eksempel med en type for diagrammer, `låst` som sluttilstand og Mermaid-kilde i `fate_text` består `fate content check`.
  - `ContentExampleTests` sjekker `expected.json` i hvert gyldige eksempel som har en, og eksempelet for diagrammer stemmer med sin.
  - Låsing fra `agent` avvises med nøyaktig CT4.
- [ ] **Snitt 2:** Følgende er oppfylt:
  - En endret kant i Mermaid-kilden gir `regress[låst]` som effektiv tilstand.
  - En endring bare i blanktegn på slutten av linjene eller tomme linjer først og sist gir det ikke.
  - Fate-eier kan låse opp med `backward`, og låse på nytt etter at agenten har endret diagramteksten.
  - Alt er vist med eksempler og `expected.json`.
- [ ] **Snitt 3:** `content.md` og `docs/begreper.md` beskriver hjelpediagrammene. README og `fate help` er kontrollert.
- [ ] Det er ingen ny regel i `ContentRule`. `ExampleCoverageTests.reglene` og golden-filene for `fate content check` er uendret, og det er den felles deklarasjonen i `content-examples/` også. Alle eksisterende eksempler for innhold og plan-noder gir samme resultat som før.
- [ ] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0 etter hvert snitt.
