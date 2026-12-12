# FOM-13: Innhold og grafer som ikke er arbeid (research, 2026-12-11)

Forslag til kontrakt for FOM-13 snitt 1. Dette er kildemateriale, ikke regler: ingenting her gjelder før fate-eier har bestemt seg og snitt 2 har landet skjemaet, ADR-en og begrepene.

## Kilder

**Lest selv i denne økten:**
- Issue #3 (med kommentaren om krav til tilstander, kontroller, overganger og eierskap), #13, #24 (med kommentaren om rydding) og #26.
- `docs/schema/plan-node.md`, `docs/begreper.md`, `docs/decisions.md` og `docs/research/triagering-3-agenter.md`.
- Wrapped-prosjektet: alle 34 filer i `noder/`, alle 7 i `ruter/`, alle 17 i `plan/`, `scripts/graphs.py` og CLAUDE.md. Tallene om Wrapped under er talt fra filene, ikke hentet fra issuene.
- RailTrack: AGENTS.md (reglene 1–11), `plan/` (RT-06 og RT-20), `docs/02b-brukerreiser.md`, `docs/03-systemdokumentasjon.md`, `docs/00b-begreps-og-kodekart.md`, `docs/01-kundemote.md` (beslutningskartet), `backlog/brukerflyt.md` og linje 91 i `docs/05-oppfolgingsmote.md` (fra et søk, resten av filen er ikke lest), `docs/progress.md` (søk) og kildene til hjelpediagrammene i `backlog/` (fremdrifts-Hasse som Mermaid, brukerflyt og systemdesign).
- Doorstop, et verktøy for krav som tekstfiler, i dokumentasjonen på doorstop.readthedocs.io (sidene om `item`, `document` og `tree`).

**Gjengitt fra andre, ikke lest selv:**
- Sphinx-Needs: bare et sammendrag fra et nettsøk, ikke dokumentasjonen selv. Dette er ikke kontrollert.
- Variant A–D i triageringen: bare slik `triagering-3-agenter.md` beskriver dem. Prosjektene selv er ikke lest.
- Doorstops «suspect links» og `doorstop clear`: sidene som beskriver dem, ble ikke lest (den ene lenken ga 404). Det som står om dem under, bygger bare på det `item`-siden sier om fingeravtrykk på lenker.

## 0. Det kildene viser

### Wrapped-prosjektet
- **Tekster:** 34 filer i `noder/` med `id: WR-n`, `tittel`, `kjede` (seks kjeder: penger, eierskap, wrapped, plattformmusikk, radio og historie) og `forutsetter`. Lesetid, sentralt problem, karakterer, belegg og kildestatus står i brødteksten. Alle 34 har «(ikke skrevet)» under `## Tekst`.
- **Forutsetninger:**
  - 11 tekster har forutsetninger, og 23 har ingen. Til sammen er det 12 kanter.
  - Av de 23 er 9 forutsetning for andre tekster (WR-1, 3, 4, 6, 8, 15, 18, 20, 24, 28; WR-3 har selv en forutsetning). 14 tekster har ingen kant i noen retning.
  - Den lengste kjeden er WR-1 → WR-3 → WR-5.
  - Bare én kant går mellom kjeder: WR-5 (radio) forutsetter WR-3 (penger).
  - Ingen forutsetning følger av en annen, så den transitive reduksjonen fjerner ingenting.
- **Ruter:** 7 filer i `ruter/` med `id`, `tittel`, `lesetid` og `tekster`.
  - Tekster og ruter deler navnerommet `WR-`.
  - WR-50 inneholder fire ruter (WR-40–43) og to tekster (WR-34, WR-24).
- **Ruter mot forutsetningene** (regnet ut med ~200 ord/min fra «om lag N ord» i tekstene, mot `lesetid` i ruten ±20 %):

  | Rute | Tekster (flatet ut) | Ord | Minutter mot `lesetid` | Forutsetning som mangler i ruten |
  | :--- | ---: | ---: | :--- | :--- |
  | WR-40 | 8 | 1 440 | 7,2 mot 5: `over` | WR-9 ← WR-8 |
  | WR-41 | 4 | 600 | 3,0 mot 5: `under` | – |
  | WR-42 | 6 | 1 140 | 5,7 mot 5: `innenfor` | WR-19 ← WR-18 |
  | WR-43 | 5 | 1 300 | 6,5 mot 5: `over` | WR-19 ← WR-18, WR-21 ← WR-20, WR-25 ← WR-24 |
  | WR-44 | 4 | 1 200 | 6,0 mot 8: `under` | WR-5 ← WR-3 og WR-4, WR-25 ← WR-24, WR-29 ← WR-28 |
  | WR-45 | 4 | 1 300 | 6,5 mot 8: `innenfor` | – |
  | WR-50 | 25 | 4 680 | 23,4 mot 15: `over` | som i underrutene; WR-24 står etter WR-25. WR-6 og WR-19 står to ganger |

  - WR-4, WR-8, WR-18 og WR-28 står ikke i noen rute, men alle fire er forutsetning for tekster som står i ruter.
  - Ordtallene er planlagte, fordi ingen tekst er skrevet. Etter #3 regnes `lesetid` av teksten selv. Tallene viser hva kontrollen vil finne, ikke hva den finner i dag.
- **Plan:** 17 noder (`PL-n`), alle med `status: backlog` og `approved: false`. «Berører:» står i brødteksten:
  - 12 noder lister WR-id-er. Hver utkast-node (PL-10–15) dekker nøyaktig alle tekstene i én kjede.
  - 5 noder har andre former: «alle kjeder» (PL-20, PL-21), «ruter/» (PL-22), «noder/, ruter/» (PL-31) og «–» (PL-30).
  - Ingen node peker på en rute ved id.
- **`scripts/graphs.py`** gjør i dag:
  - Sjekker at id-ene i `forutsetter`, `tekster` og «Berører» finnes, og at forutsetningene er uten sykel.
  - Tegner én Hasse-figur per kjede, der forutsetninger fra andre kjeder er stiplet, og en oversikt over hvilke kjeder plan-nodene berører.
  - Bruker `fate hasse --mermaid` for planen, og `mmdc` for PNG.
  - Sjekker ikke sykler i nøstede ruter, rekkefølgen i ruter, dobbeltforekomster eller tilstander. Det finnes ingen tilstander ennå.
- **Kildestatus er fritekst** med 16 ulike verdier. «kontrollert», «kontrollert mot 20-F», «delvis», «delvis, må sjekkes», «må sjekkes», «sekundærkilder», «vitneutsagn», «essayistisk», «Spotifys egne tall» og «bygger på 3 og 4» blander tre ting som #3 holder atskilt:
  - kontrollen (`kilder`)
  - kildetypen (`kildetype`)
  - forutsetningene, som #3 sier uttrykkelig at ikke skal stå i `kildetype`

### RailTrack
- **Diagram som kode:** Hjelpediagrammene er Mermaid i Markdown (`flowchart`, `stateDiagram-v2`, `erDiagram`), gjort om til PNG for rapporten. De ligger i `docs/` og i en mappe i `backlog/` som ikke er versjonert. Hvilket verktøy som laget PNG-ene, er ikke kontrollert. I Wrapped er det `mmdc`.
- **Fire slags diagrammer:**
  - Fremdrifts-Hasse (planen, nedenfra og opp, med fargeklasser for ferdig, på fronten og venter).
  - Beslutningskart fra kundemøtet: Hasse-form med nivåene N0–N3 og en sidenode (P), og nodetilstandene «avklart», «utelukket» og «åpen» merket ✓, – og ?.
  - Brukerreiser og use-cases (`UJ-01`–`UJ-06`, `UC-L1`–`UC-L4`).
  - Arkitektur: komponenter, tilstandsmaskinen for avvik og ER-modellen.
- **Id-er og sporbarhet:** Alt viktig har faste id-er (`BR-*`, `FR-*`, `END-*`, `UJ-*`, `UC-L*`, `TC-*`, `ADR-*`, `AVV-*`, `KI-*`). Hver brukerreise har en linje «Kravsporing: BR-…, FR-…», altså kanter fra innhold til innhold i fritekst, slik «Berører:» er i Wrapped.
- **Diagrammene styrte:**
  - Regel 10 i RailTrack sier at diagrammene er «ledende, ikke etterarbeid», og at ingen UI-endring implementeres før brukerreisen og diagrammet «er på plass og godkjent».
  - Brukerflyten har versjon i toppen: 1.0 i `backlog/brukerflyt.md` og 1.2 i `docs/02b-brukerreiser.md` («ledende brukerflyt oppdatert etter oppfølgingsmøte 2 med `END-01`, `END-02` og `END-03`, *før* implementasjon»). Endringene kom altså gjennom endringsbestillinger før koding. Det er tilbakegang: diagrammet ble endret, og godkjenningen ble gitt på nytt.
  - Dette står i motsetning til #13, der diagrammene er «hjelpemidler som ikke styrer noe».
- **Håndtegnet mot generert:** Fremdrifts-Hasse ble først skrevet for hånd i Mermaid med fargeklasser. RT-20 krever at diagrammet lages på nytt fra `fate hasse --mermaid`, med presiseringen at «`plan/` er eneste kilde til sannhet». Et håndtegnet diagram av noe som finnes som data, drev bort fra dataene.
- **Regler med nummer:** RailTrack viser til reglene med nummer («før koding (Regel 10)» i `docs/05-oppfolgingsmote.md`). Det er regel-id-er uten at noen kontroll leser dem. Triageringen fant 10 regler i prosa og ingen hard port (variant E).

### Doorstop (lest)
- Ett element per fil (YAML, eller Markdown med frontmatter), med id = prefiks + tall fra filnavnet, og dokumenter med `parent`.
- Feltet `reviewed` lagrer et SHA-256-fingeravtrykk av id-en, `text`, `ref` og lenke-id-ene da elementet sist ble gjennomgått. Et avvik mellom lagret og nåværende fingeravtrykk avslører endringer som ikke er gjennomgått.
- Hver lenke lagrer fingeravtrykket til forelderen, slik at en endring i forelderen kan oppdages hos barnet.
- Mønsteret svarer til kravet i #3 om at kontrollene nullstilles når teksten endres, uten at noen må huske å nullstille dem.

## 1. Begreper

Ordbruken følger `docs/begreper.md`: identifikatoren er begrepet der den finnes, ellers brukes fate-prefiks. Feltnavnene fra #3 (`tilstand`, `godtatt`, `skrevet-av` …) er identifikatorer i Wrapped-prosjektet, ikke i Fate. Om kontrakten skal bruke dem, eller engelske navn som i `plan-node.md`, er spørsmål 1 i del 6.

| Foreslått begrep | Slag | Definisjon | Merknad |
| :--- | :--- | :--- | :--- |
| fate-innhold | fate-begrep | Filer med id, kanter og tilstander som ikke er arbeid: ingen `executable`, ingen `depends_on`, ingen fate-front | «innhold» alene er for vanlig til å bli en snevrere term |
| fate-innholdstype | fate-begrep, blir identifikator (`content_type`) med koden | En deklarert sort fate-innhold, med egne felt, kanter, tilstander og overganger. I Wrapped: tekst og rute | Kan skilles fra `level` og `layer` |
| `forutsetter` / forutsetning | faguttrykk (relasjon), identifikator i Wrapped | *B* forutsetter *A* når leseren må ha lest *A* før *B*. Ikke arbeidsrekkefølge | Må ikke gjenbruke `depends_on`, fordi `eligible` og `executable` bygger på den |
| fate-rute | fate-begrep, blir identifikator | Ordnet liste med id-er (tekster eller andre ruter) i lesefølge | En rute er ikke en kant i forutsetningsgrafen, men en sekvens |
| `tilstand` | identifikator (i innholdstypen) | Der innholdet står i sin egen tilstandsmaskin | Skilles fra `status` på `node` |
| overgang | faguttrykk | Et lovlig steg i tilstandsmaskinen, med krav og en eier | **Kollisjon:** #3 bruker «overganger» også om teksten *mellom* tekstene i en rute (`overganger-skrevet`). Forslag: kall den teksten «bindetekst», og la overgang bety bare tilstandsovergang, som i `plan-node.md` |
| fate-tilbakegang | fate-begrep | En overgang bakover som *følger av* en endring (teksten eller en tekst i ruten er endret), ikke av en handling fra fate-eier | Det som skiller innhold fra `node`, som aldri går tilbake fra `done` |
| kontroll | identifikator i innholdstypen (`kilder`, `stil`, `lesetid`) | En vurdering av innholdet som agenten eller maskinen setter, og som slutter å gjelde når innholdet endres | |
| `godtatt` | identifikator | Liste over kontroller der fate-eier har godtatt avviket som kontrollen viser nå | Ikke det samme som `approved` (lov til å arbeide) eller `godkjent` (se under) |
| `godkjent` (tilstand) | identifikator i innholdstypen | Sluttilstanden der fate-eier har godtatt innholdet etter kontrollene | Nærmere `done` enn `approved`. _Avoid_-raden om «godkjent» gjelder ja fra en agent; her setter bare fate-eier den, og ordet brukes bare som identifikator |
| fate-tekstavtrykk | fate-begrep | SHA-256 av fate-teksten (se fate-tekst), lagret sammen med hver vurdering: agentens kontroller og fate-eiers `tilstand` og `godtatt`. En vurdering med et annet avtrykk enn teksten har nå, gjelder ikke | Fra Doorstop sitt `reviewed`. Ikke det samme som fingeravtrykket i `PlanWriter` (ADR-003 og ADR-004, typen `FileFingerprint`, for eksempel `FileCheck.fingerprint`), som er SHA-256 av hele filen i minnet for stale-vern ved skriving og aldri lagres i filen |
| fate-tekst | fate-begrep | Den delen av en fil i fate-innholdet som er fate-eiers tekst, slik fate-innholdstypen deklarerer den (i Wrapped: delen under `## Tekst`; i en rute: bindetekstene). Grunnlaget for fate-tekstavtrykk, ordtallet til `lesetid` og vakten i FOM-14 | Resten av filen er frontmatter eller metadata med egne felteiere |
| fate-kobling (fra node til innhold) | fate-begrep; blir identifikator (`touches`) med koden | At en `node` i `plan/` berører bestemte id-er i fate-innholdet | Erstatter «Berører:» i brødteksten |
| fate-felteier | fate-begrep | Hvem som kan sette feltet: fate-eier, agent eller maskin (beregnes og lagres ikke) | I Wrapped er forfatteren fate-eier, så kontrakten trenger ikke en egen forfatterrolle |

## 2. Tilstander og overganger

Tilstandene og kontrollene er de fra #3. Det nye her er hvem som setter hva, uttrykt med fate-eier, agent og maskin, og hvordan tilbakegangen oppdages.

### Tekst

| Fra → til | Krav | Hvem |
| :--- | :--- | :--- |
| (ny) → `skisse` eller `utkast` | Bestilt av fate-eier | agent (`skrevet-av: agent`) eller fate-eier |
| `skisse → utkast` | Teksten finnes | fate-eier |
| `utkast → til-kontroll` | – | fate-eier |
| `til-kontroll → godkjent` | `kilder ∈ {kontrollert, gjelder-ikke}`, `stil == ren` eller `stil ∈ godtatt`, `lesetid == innenfor` eller `lesetid ∈ godtatt` | fate-eier |
| hvilken som helst → tidligere | – | fate-eier |
| `godkjent → til-kontroll` (tilbakegang) | Teksten er endret etter at fate-eier satte `godkjent` (avtrykket på `tilstand` stemmer ikke) | maskin, som følge av endringen |

| Felt | Eier | Ved endring av teksten |
| :--- | :--- | :--- |
| `tilstand` (med avtrykk fra `til-kontroll`) | fate-eier (agenten bare ved bestilt opprettelse) | `godkjent` → `til-kontroll` |
| `skrevet-av` | agent ved opprettelse; fate-eier setter `forfatter` eller `begge` | uendret |
| `kildetype`, `kilder`, `stil` | agent | `kilder` og `stil` → `ukontrollert` |
| `godtatt` (med avtrykk) | fate-eier | `godtatt` tømmes |
| `lesetid-mål` | fate-eier | uendret |
| `lesetid` | maskin (beregnes, lagres ikke) | beregnes på nytt |

### Rute

Rutene er en taktisk oppfølgingsnode etter FOM-13 (`plan/13`, punkt 3 under Mål), ikke en del av kontrakten i snitt 2. Tabellen er med som grunnlag for den noden og for å vise at kontrakten kan bære dem.

| Fra → til | Krav | Hvem |
| :--- | :--- | :--- |
| (ny) → `forslag` | – | agent eller fate-eier |
| `forslag → rekkefølge-bestemt` | – | fate-eier |
| `rekkefølge-bestemt → overganger-skrevet` | Bindetekstene finnes | fate-eier |
| `overganger-skrevet → godkjent` | Alle tekstene i ruten, også i underruter, er `godkjent`. Kontrollene av bindetekstene er oppfylt etter de samme vilkårene som for tekster. Rutens `lesetid` (summen av tekstene og bindetekstene) er `innenfor` mot rutens `lesetid-mål`, eller `lesetid ∈ godtatt` | fate-eier |
| `godkjent → overganger-skrevet` (tilbakegang) | En tekst i ruten har gått tilbake | maskin |
| `godkjent → overganger-skrevet` (tilbakegang) | Bindetekstene er endret. I tillegg blir kontrollene av bindetekstene `ukontrollert`, og `godtatt` tømmes | maskin |
| `overganger-skrevet` eller `godkjent` → `rekkefølge-bestemt` (tilbakegang) | Tekstlisten eller rekkefølgen er endret. En rute i `forslag` eller `rekkefølge-bestemt` blir stående | maskin |

Merknad fra revisoren til oppfølgingsnoden: Avtrykket for en rute må dekke både tekstlisten (hvilke tekster og i hvilken rekkefølge) og bindetekstene. Dekker det bare bindetekstene, oppdages ikke tilbakegangen til `rekkefølge-bestemt` med avtrykk. Da kan en gammel godkjenning gjelde for en ny rekkefølge.

### Hva som er fate-eiers tekst
FOM-14 (`plan/14`) avhenger av at kontrakten sier både hvor innholdet ligger og hva i filen som er forfatterens tekst. Det må derfor stå i fate-innholdstypen:
- **Fate-teksten** er en deklarert del av filen. I Wrapped er det delen under `## Tekst` for en tekst, og bindetekstene for en rute. Den har ingen egen seksjon i rutene ennå; de har bare `## Lesefølge`.
- **Frontmatter** har felt med hver sin felteier (tabellen over).
- **Metadata i brødteksten:** En tekst i Wrapped har seks punkter før `## Tekst`: Lesetid, Sentralt problem, Karakterer, Belegg, Fra dagens tekst og Kildestatus. De er verken fate-tekst eller frontmatter i dag. Forslag:
  - Kildestatus blir `kilder` og `kildetype` i frontmatter.
  - Lesetid blir `lesetid-mål`.
  - Sentralt problem, Karakterer, Belegg og Fra dagens tekst blir enten frontmatter-felt med fate-eier som eier, eller notater uten eier som ikke telles med i avtrykket.
  - Valget er spørsmål 12.
- **Ordtallet** til `lesetid`, avtrykket og vakten i FOM-14 regnes av fate-teksten alene. Ellers ville en endring i Belegg nullstille kildekontrollen og telle med i lesetiden.

### Hvordan tilbakegangen oppdages
Overgangene kan, som for plan-noder, ikke sjekkes fra ett øyeblikksbilde. Fire måter:

1. **Fate-tekstavtrykk i filen (anbefalt):** Hver vurdering lagres med avtrykket av fate-teksten den ble gjort på. Det gjelder agentens kontroller (`kilder`, `stil`) og like mye fate-eiers egne vurderinger: `tilstand` fra `til-kontroll` og fremover, og `godtatt`. En vurdering gjelder bare når avtrykket er lik avtrykket av teksten nå. `fate check` ser det i ett øyeblikksbilde.
   - **Hvorfor også fate-eiers vurderinger:** Har bare kontrollene avtrykk, kan agenten gjenopplive en gammel godkjenning. Forløp: teksten er `godkjent` med `godtatt: [stil]` og avtrykk H1. Fate-eier endrer teksten (H1 → H2) i editoren, og filen skrives ikke tilbake. Agenten kontrollerer på nytt og lagrer H2 på `kilder` og `stil`. Da stemmer alle kontrollene, og teksten ser `godkjent` ut, med gammel `godtatt` på nye stilflagg, uten at fate-eier har godkjent den endrede teksten. Med eget avtrykk H1 på `tilstand` og `godtatt` er de fortsatt utgått.
   - **Regelen i `fate gate`** (på en fate-agentgren) håndhever fate-felteier, altså tabellen over:
     - **Eksisterende filer:** Hvert felt fate-eier eier (`tilstand`, `godtatt`, `lesetid-mål`, og `skrevet-av` etter opprettelse), er uendret fra base, både verdien og avtrykket. Det tilsvarer `protect-approved`.
     - **Nye filer:** `tilstand` er `skisse` eller `utkast`, `godtatt` er tom, og ingen av fate-eiers vurderinger har avtrykk. Det tilsvarer at nye noder har `approved: false` (ADR-005).
     - **Kontroller som er nye eller endret i diffen:** Avtrykket må være lik avtrykket gaten selv regner ut av fate-teksten på head. Gaten krever ikke at verdien er ny: en ny kontroll som bekrefter `kilder: kontrollert` på endret tekst, er lovlig.
     - **Agenten endrer fate-teksten og setter kontroller i samme diff:** Gaten ser både base og head og kan avvise et kontrollavtrykk i en diff der fate-teksten er endret. Om det skal tillates, er altså et valg, ikke en teknisk grense. Tillates det, blir teksten likevel ikke `godkjent` før fate-eier setter `tilstand` med nytt avtrykk. Valget er spørsmål 8.
   - **Gir:** Virker uten git, i hver harness og i fate-eiers egen editor. Er lik Doorstop sitt `reviewed`.
   - **Koster:** Flere felt i frontmatter (ett avtrykk per vurdering), og avtrykket blir feil hvis avgrensningen av fate-teksten endres.
2. **Bare git-diffen i `fate gate`** (ADR-005 punkt 6): Gaten ser at teksten er endret mellom base og head, og krever at kontrollene er nullstilt i samme diff.
   - **Gir:** Ingen nye felt.
   - **Koster:** Krever git, og Wrapped-prosjektet er ikke et git-repo i dag. Endringer fate-eier gjør på hovedgrenen, går ikke gjennom gaten.
3. **Utledet, ikke lagret:** Effektiv tilstand = lagret tilstand, med tilbakegang når avtrykket på en vurdering ikke stemmer. Det er samme tanke som at `blocked` utledes og ikke lagres (`plan-node.md`). Skrivestien (FateMonitor, `fate tui`) skriver tilbakegangen inn når fate-eier rører filen neste gang. Dette er en del av alternativ 1, ikke et eget alternativ.
   - **Tilbakerulling:** Ruller agenten fate-teksten tilbake til en tidligere godkjent versjon, stemmer avtrykket igjen, og den lagrede godkjenningen gjelder på nytt. Teksten fate-eier skrev senere, går da tapt uten å bli vurdert. Avtrykket kan ikke se dette. Det lukkes av vakten for forfatterens tekst i FOM-14 (`plan/14`), som avviser endringer i fate-teksten som fate-eier ikke har bedt om. Kontrakten her trenger derfor ingen egen regel for det.
4. **Hendelseslogg, med frontmatter som projeksjon:** Sannheten er en logg over hendelser som bare kan legges til. Hver hendelse har en aktør, en handling, en id og et avtrykk, for eksempel «fate-eier satte WR-3 til `godkjent` på H1» eller «agent kontrollerte `kilder` på WR-3 på H2». `tilstand`, `godtatt` og kontrollene i frontmatter regnes ut fra loggen. En agent som skriver `tilstand: godkjent` i frontmatter, endrer derfor ikke tilstanden. Projeksjonen stemmer bare ikke med loggen, og `fate check` melder det.
   - **Regelen i `fate gate`** utledes av tabellen over felteiere, som blir en tabell over hvilke hendelser hver aktør kan skrive:
     - fate-eier kan skrive hendelser om `tilstand`, `godtatt`, `lesetid-mål` og `skrevet-av`;
     - agenten kan skrive hendelser om opprettelse i første tilstand og om kontrollene (`kilder`, `stil`, `kildetype`);
     - maskinen skriver ingen hendelser, fordi den regner ut det som ikke lagres.

     På en fate-agentgren kan bare hendelser av agentens typer legges til, og ingen hendelse kan endres eller slettes. Gaten sjekker at loggen på base er et prefiks av loggen på head, og at de nye hendelsene har agenttyper.
   - **Forløp 1 fra revisoren** (agenten gjenoppliver en gammel godkjenning etter at fate-eier har endret teksten fra H1 til H2): Loggen har bare «fate-eier satte `godkjent` på H1». Agentens nye kontroller på H2 gir ingen godkjenning på H2, fordi bare fate-eier kan skrive den hendelsen. Projeksjonen viser `til-kontroll`.
   - **Forløp 2 fra revisoren** (agenten endrer verdien i et felt fate-eier eier, men beholder avtrykket): Det finnes ingen verdi i frontmatter å endre som teller. En ny hendelse om `tilstand` fra agenten avvises av gaten, og en endret hendelse bryter kravet om at loggen bare kan legges til.
   - **Hva som står igjen:**
     - **Tilbakerulling:** Ruller agenten fate-teksten tilbake til H1, stemmer «fate-eier satte `godkjent` på H1» igjen, akkurat som i alternativ 1. Det lukkes av FOM-14.
     - **Egen kontroll av egen tekst:** Agenten kan fortsatt kontrollere fate-tekst den selv har endret (spørsmål 8).
     - **Aktøren:** Uten en troverdig aktør kan agenten skrive en hendelse og påstå at fate-eier skrev den. Da hviler alt på gatens regel om at agenten bare legger til hendelser på en fate-agentgren, ikke på hendelsen selv.
     - **Utenfor gaten:** Endringer på hovedgrenen går ikke gjennom gaten, som i alternativ 2.
   - **Lagring** (velges ikke her):
     - *Filer i git* (for eksempel én loggfil per innhold eller én for hele prosjektet). **Gir:** Ingen ny tjeneste. Loggen følger repoet og diffen, og gaten kan sjekke prefikset med git-verktøyene den allerede har. **Koster:** Krever git, og Wrapped-prosjektet er ikke et git-repo i dag. Det kan bli flettekonflikter når to grener legger til hendelser i samme fil, og vernet mot endring og sletting finnes bare i gaten, ikke i lagringen.
     - *Database.* **Gir:** Lagringen kan selv nekte endring og sletting, og den kan gi hver aktør egne rettigheter. Den virker også uten git. **Koster:** En tjeneste som må kjøre, sikkerhetskopieres og nås fra hver harness. Loggen følger heller ikke repoet, så en gren og loggen kan gli fra hverandre. Det er også en ny avhengighet for et verktøy som i dag bare leser filer.
   - **Aktør:** Signaturen i git skiller ikke aktører i dag. Alle commits er signert med fate-eiers nøkkel, også de som agenter har skrevet, og flere agenter har bidratt. Aktøren må derfor stå i hendelsen, og den må gjøres troverdig på en av to måter:
     - *En skrivevei som setter aktøren:* Hendelser skrives bare gjennom Fate (`fate tui`, FateMonitor for fate-eier, og en egen kommando for agenter). Skriveveien setter aktøren ut fra hvem som kaller, og vakten avviser direkte skriving til loggen. **Krever:** at skriveveien kan skille fate-eier fra agenten, for eksempel ved at fate-eiers vei krever en handling i et grensesnitt som agenten ikke når. Det krever også at vakten dekker loggen i alle harnesser.
     - *En egen identitet per agent:* Hver agent har en egen nøkkel eller en egen bruker i databasen, og hendelsene signeres eller skrives med den. **Krever:** at nøklene administreres og holdes unna andre agenter og at fate-eiers nøkkel ikke er tilgjengelig for agenter. Med git må commits eller hendelser signeres per agent, noe som ikke gjøres i dag. Med en database trengs pålogging per agent.
   - **Gir**, sammenlignet med 1 og 3: Tilstanden kan ikke settes ved å skrive i frontmatter, og gate-regelen blir én enkel regel (bare legg til, bare egne hendelsestyper) i stedet for en regel per felt. Loggen gir også historikk: hvem som vurderte hva, på hvilket avtrykk.
   - **Koster**, sammenlignet med 1 og 3: Det blir en ny lagring ved siden av filene, og projeksjonen kan gli fra loggen. Fate-eier kan ikke lenger sette tilstand bare ved å redigere frontmatter i sin egen editor, men må bruke skriveveien. En troverdig aktør krever også arbeid som ikke finnes i dag.

**Anbefaling:** 1 og 3 sammen, med 2 som kontroll i gaten der repoet er et git-repo.

## 3. Wrapped-prosjektet etter kontrakten

- **Tekstene (34):**
  - Får tilstanden `skisse`. Problem, karakterer og belegg er notert, men ingen tekst er skrevet.
  - `skrevet-av` kan ikke leses ut av filene og må settes av fate-eier.
  - `forutsetter` beholdes som det er. De 12 kantene gir en gyldig, asyklisk graf, og de 23 tekstene uten forutsetninger vises som enkeltstående, slik #3 og FOM-13 krever. Hasse-utlegget blir det samme som `graphs.py` tegner per kjede, men for hele mengden.
- **Kildestatus:** Fritekstfeltet må deles i `kilder` og `kildetype` ved overgangen. Det finnes 16 ulike verdier. Forslag til mapping, som fate-eier må bekrefte:

  | Fritekst i dag | `kilder` | `kildetype` |
  | :--- | :--- | :--- |
  | «kontrollert», «kontrollert mot 20-F» | `kontrollert` | må vurderes per tekst |
  | «kontrollert (MBW gjengir Spotify)», «kontrollert (IFPI via MBW)» | `kontrollert` | `sekundær` |
  | «delvis», «delvis, må sjekkes», «delvis, kontraktsregelen må dokumenteres», «delvis, Beatos påstander mangler note» | `delvis` | må vurderes |
  | «må sjekkes» | `ukontrollert` | – |
  | «sekundærkilder» | uklart (kontrollert mot sekundærkilden?) | `sekundær` |
  | «sekundærkilder, Sony-tall må sjekkes» | `delvis` | `sekundær` |
  | «vitneutsagn» | uklart | `vitne` |
  | «Spotifys egne tall» | uklart | `selskapets-tall` |
  | «essayistisk» | `gjelder-ikke`? | `essayistisk` |
  | «bygger på 3 og 4» | må vurderes | ikke `kildetype`: det er forutsetningene, som allerede står i `forutsetter` |
  | «kontrollert, Söderströms tittel må sjekkes» | `delvis` | må vurderes |

- **Rutene (7):**
  - Får tilstanden `forslag`. Alle sju sier selv under «Lesefølge» at den er «Foreløpig, ikke bestemt».
  - Feltet `lesetid: 5 min` er etter #3 `lesetid-mål`, fordi `lesetid` beregnes. Det er et navnebytte i Wrapped-prosjektet.
  - Kontrollen ville i dag gi: tre ruter `over`, to `under` og to `innenfor` (tabellen i del 0, med planlagte ordtall).
  - Den ville også vise at WR-50 inneholder WR-6 og WR-19 to ganger gjennom underrutene, at ni forutsetninger mangler i rutene sine, og at WR-24 kommer etter WR-25 i WR-50. Om det er feil eller lov, sier ikke #3 noe om (spørsmål 5 og 6).
- **Plan-nodene (17):** «Berører:» blir koblingen fra node til innhold.
  - De 12 med WR-id-er kan flyttes direkte.
  - De 5 med «alle kjeder», «ruter/», «noder/, ruter/» og «–» krever enten en måte å peke på en hel innholdstype eller en gruppe (`kjede`), eller at listen skrives ut (spørsmål 4).
  - Dekningen er i dag lett å kontrollere: hver tekst er berørt av nøyaktig én utkast-node.
  - Fate bør vise tekster som ingen node berører, men ikke stoppe på det.
- **Plassering:** `noder/` og `ruter/` ligger ved siden av `plan/` i samme katalog. Kontrakten trenger en deklarasjon av hvilke kataloger som er fate-innhold, og hvilken innholdstype hver har (spørsmål 2). I Wrapped-prosjektet heter katalogen for tekster `noder/`, noe som kolliderer med begrepet `node` i Fate.

## 4. Hjelpediagrammene (#13), banen (#24) og reglene (#26)

De fire har noe felles: id-er, kanter og noen ganger tilstander som kan gå tilbake. Men de har ulik kilde:

| | Hvor grafen kommer fra | Tilstander | Tilbakegang |
| :--- | :--- | :--- | :--- |
| Tekster og ruter (#3) | skrevet for hånd | ja, med eier per felt | ja, ved endring |
| Brukerreiser (#13) | skrevet for hånd (RailTrack: Mermaid med id-er) | «låst» | ja: en endring krever ny låsing (RailTrack: versjon og `END-*`) |
| Arkitektur (#13) | hentet fra koden (`Package.swift`), eller for hånd og sammenlignet | – for det hentede | avvik mellom hånd og kode |
| Banen per node (#24) | utledet av hendelser i git og på GitHub | ja, men de er hendelser, ikke felt noen setter | nei; en ny hendelse kommer i stedet |
| Regler (#26) | skrevet for hånd (id, tekst, kanter) | grad: `hard_port`/`myk_regel`/`mangler` | ja, hvis håndhevingen forsvinner |

### Alternativ A: Én generisk kontrakt for alt som ikke er arbeid
Diagrammer, banen og reglene blir innholdstyper etter samme kontrakt som tekster og ruter.
- **Gir:** Én kontroll, ett skjema og én visning i FateMonitor. Avvik mellom grafene kan uttrykkes som kanter.
- **Koster:**
  - Banen passer ikke. Den skrives ikke av noen, den er avledet av git. Å lagre den som innhold ville duplisere det git allerede vet, og det er akkurat driften RT-20 måtte rette.
  - Arkitektur hentet fra koden passer heller ikke.
  - En generisk motor tidlig gir lett løse strenger i stedet for typer, mot AGENTS.md §3.

### Alternativ B: Egne typer for hver
Tekst, rute, diagram, bane og regel får hver sin Swift-modell og sin egen kontroll.
- **Gir:** Sterke typer fra start. Hver modell kan følge sitt eget domene.
- **Koster:**
  - Det samme løses fem ganger: id, kanter, sykelsjekk, tilbakegang ved tekstavtrykk og eier per felt.
  - Ulike svar på det samme spørsmålet, som er feilen #26 beskriver.
  - Wrapped-prosjektet og RailTrack viser at tekster og brukerreiser har nøyaktig samme form: filer med id, kanter i fritekst og en godkjenning som må gis på nytt etter endring.

### Alternativ C (anbefalt): Felles grafkjerne for det som er skrevet for hånd; det avledede er egne typer
- **Kjernen:** fate-innhold med id, deklarerte kanttyper, en tilstandsmaskin med eier per felt og tilbakegang ved fate-tekstavtrykk. Kjernen kjenner ikke Wrapped-prosjektet: innholdstypene deklareres som data og valideres strengt ved grensen til typer i Swift.
- **Tekster** er den første fate-innholdstypen i FOM-13. Ruter er den andre, i sin egen taktiske node.
- **Diagrammer skrevet for hånd** (brukerreiser, beslutningskart, arkitektur tegnet for hånd) er fate-innhold etter samme kontrakt. «Låst» blir sluttilstanden (som `godkjent`), og tilbakegangen ved endring er den samme som for tekster. *Merk:* «låst» svarer til `godkjent`, ikke til `godtatt`, slik #13 antyder. `godtatt` er en liste over godtatte avvik i en kontroll.
- **Diagrammer hentet fra kode** (arkitektur fra `Package.swift`, Hasse fra `plan/`) er ikke innhold. De er avledede visninger, og avviket mellom et håndtegnet diagram og det avledede er et funn.
- **Banen (#24)** er ikke innhold. Den er en egen type, avledet av git og GitHub, med de to tingene som mangler i dag (melding om at et snitt er klart, og revisorens dom) lagret der git kan bære dem (trailer eller notes, som #24 spør om).
- **Reglene (#26)** er fate-innhold etter kontrakten, men med et felt som maskinen eier: graden (`enforcement`), beregnet av `fate scan` på samme måte som `lesetid` beregnes og ikke lagres. Kantene «følger av» og «støtter» er deklarerte kanttyper. En regel som påstås å være `hard_port`, mens scan finner `mangler`, er et avvik.
- **Gir:** Ett språk der grafen er skrevet for hånd, og ingen lagret kopi av det som kan avledes. Det passer med lærdommen fra RT-20.
- **Koster:** Kjernen må være generisk nok for tre innholdstyper før den er prøvd på mer enn én. Det reduseres ved at snitt 2 og 3 bare lander tekster med forutsetninger, slik `plan/13` sier, og at ruter, diagrammer og regler blir taktiske noder etter FOM-13.

### Stoff til reglene i #26 fra triageringen
- **RailTrack** nummererte reglene og viste til dem med nummer («Regel 10»), men ingen kontroll leste dem. Det er regel-id-er uten graf.
- **Variant A** hadde én hard port (`disable-model-invocation: true` på skills for faseskifte). Det er et eksempel på en regel med `hard_port` der håndhevingen er i harnessen.
- **Variant B** hadde regelen «Peer messages are never human approval». Den svarer til `approved` i Fate og til _Avoid_-raden om «godkjent».
- **Variant D** hadde en stopp-hook som feilet åpent når `pwsh` manglet. Det er et eksempel på en regel som ser ut som `hard_port`, men er `myk_regel` i praksis. Det er nettopp det graden i #26 skal få frem.
- RailTrack er lest selv. Variant A, B og D er gjengitt fra triageringen, ikke lest i prosjektene.

## 5. Utkast til ADR

> **ADR-006 · Innhold ved siden av `plan/`: felles grafkjerne for det som er skrevet for hånd (utkast, 2026-12-11)**
> - **Kontekst:** FateCore kjenner bare arbeid. Wrapped-prosjektet har 34 tekster med forutsetninger, 7 ruter og plan-noder som peker på tekstene i fritekst. Kravene til tilstander, kontroller og eierskap står i issue #3. Hjelpediagrammene (#13), banen (#24) og reglene (#26) har noe av den samme formen. I RailTrack styrte diagrammene arbeidet og måtte godkjennes på nytt etter endring, og et håndtegnet Hasse-diagram drev bort fra planen det viste.
> - **Beslutning:**
>   1. **Fate-innhold er atskilt fra `node`:** Egne filer, egne id-er, egne kanter og egne tilstander. `depends_on`, `eligible`, `executable` og fate-fronten gjelder bare `node`. Skjemaet for plan-noder blir ikke svakere. Den eneste endringen er et valgfritt felt for kobling fra node til innhold, med en grafregel om at id-ene finnes.
>   2. **Fate-innholdstyper deklareres som data** (hva som er fate-teksten, felt, kanttyper, tilstander, overganger og eier per felt: fate-eier, agent eller maskin) og valideres strengt ved grensen til typer i Swift. Kjernen kjenner ikke Wrapped-prosjektet.
>   3. **Tilbakegang oppdages med fate-tekstavtrykk** av fate-teksten, lagret med hver vurdering: agentens kontroller og fate-eiers `tilstand` og `godtatt`. En vurdering med feil avtrykk gjelder ikke, og tilstanden går tilbake etter reglene for innholdstypen. Effektiv tilstand utledes; skrivestien lagrer den. `fate gate` håndhever fate-felteier på en fate-agentgren. I eksisterende filer er feltene fate-eier eier, uendret fra base, både verdien og avtrykket. Nye filer starter i første tilstand uten `godtatt` og uten avtrykk på fate-eiers vurderinger. Et nytt eller endret kontrollavtrykk må være lik avtrykket av fate-teksten på head. Om agenten får kontrollere sin egen endring av fate-teksten i samme diff, er et valg. Tilbakerulling til en tidligere godkjent tekst lukkes av FOM-14.
>   4. **Hvem som setter hva:** Bare fate-eier flytter innhold fremover og setter `godtatt`. Agenten kan opprette bestilt innhold i første tilstand og sette kontroller. Maskinen beregner det som ikke lagres.
>   5. **Hjelpediagrammer skrevet for hånd og regler er fate-innhold** etter samme kontrakt, i egne taktiske noder. Diagrammer hentet fra kode og banen per node er avledede typer og lagres ikke som innhold.
> - **Konsekvens:**
>   - Én kontroll (`fate check` for innhold) for ukjente id-er, sykler og ugyldige overganger.
>   - Wrapped-prosjektet må dele kildestatusen i `kilder` og `kildetype` og flytte «Berører:» til frontmatter.
>   - `scripts/graphs.py` kan bli tynnere: tegningen blir igjen, kontrollen flyttes inn i Fate.
>   - FOM-14 kan bygge på avgrensningen av fate-teksten og eierskapet per felt.
>   - Taktiske noder med `approved: false`: ruter, Hasse-utlegg av forutsetninger, kobling fra node til innhold, hjelpediagrammer og regler med grad.

## 6. Spørsmål fate-eier må avgjøre før snitt 2

1. **Språk i feltene:** Skal kontrakten bruke navnene fra #3 (`tilstand`, `godtatt`, `skrevet-av`) eller engelske navn som `plan-node.md` (`state`, `accepted`, `written_by`), med Wrapped-navnene som verdier i innholdstypen?
2. **Hvor innholdstypene deklareres:** I en fil i repoet (for eksempel ved siden av `plan/`), i profilen i poolen, eller begge med overstyring? Og hvilke kataloger er fate-innhold?
3. **Kjerne eller data:** Er alternativ C riktig? Skal kjernen være generisk med innholdstyper som data, eller skal tekst være en fast type i Swift i FOM-13 og gjøres generisk når den andre fate-innholdstypen (rute, i sin egen node) kommer?
4. **Kobling fra node til innhold:** Er et valgfritt felt i plan-noden (for eksempel `touches`) akseptabelt som utvidelse av `plan-node.md`? Skal det kunne peke på en hel innholdstype eller en gruppe (`kjede`), eller bare på id-er?
5. **Ruter og forutsetninger:** Skal en rute der en tekst kommer før forutsetningen sin, eller der forutsetningen mangler, være et brudd, en merknad eller tillatt? Wrapped-prosjektet har ni slike tilfeller.
6. **Samme tekst flere ganger i en nøstet rute:** WR-50 har WR-6 og WR-19 to ganger. Er det et brudd, og telles lesetiden én eller to ganger?
7. **Bindetekst:** Kan teksten mellom tekstene i en rute hete «bindetekst» (eller noe annet), slik at «overgang» bare betyr tilstandsovergang? Da må tilstanden `overganger-skrevet` få et nytt navn.
8. **Tilbakegang:** Tekstavtrykk i filen (anbefalt), bare git-diffen i gaten, eller begge? Skal en agent som endrer fate-teksten, få sette kontroller på sin egen tekst i samme diff? Gaten kan avvise det, så dette er et valg og ikke en teknisk grense: avvises det, må en annen gren eller fate-eier kontrollere teksten; tillates det, er kontrollen agentens egen vurdering av egen tekst, og bare `tilstand` fra fate-eier beskytter godkjenningen. Skal Wrapped-prosjektet bli et git-repo (ADR-005 sier at det er forfatterens valg)?
9. **«Låst» i #13:** Er «låst» sluttilstanden (`godkjent`), som foreslått her, eller noe annet? Og skal diagrammer kunne styre arbeidet, slik de gjorde i RailTrack, eller bare være hjelpemidler, slik #13 sier?
10. **Rekkevidden til FOM-13:** Skal snitt 2–3 bare lande tekster med forutsetninger (anbefalt, og slik `plan/13` sier), med ruter, diagrammer og regler som taktiske noder etter FOM-13? Eller skal kontrakten prøves på et diagram allerede i snitt 3?
11. **Fixture:** Wrapped-prosjektet direkte, eller en anonymisert kopi? Innholdet er et uferdig essay med navn på virkelige personer og selskaper.
12. **Metadata i brødteksten:** Skal Sentralt problem, Karakterer, Belegg og Fra dagens tekst bli felt i frontmatter med fate-eier som eier, eller være notater som ikke telles med i fate-teksten?
13. **Hvor tilstanden lagres:** Skal tilstanden lagres i frontmatter, som i alternativ 1 og 3, eller i en hendelseslogg med frontmatter som projeksjon, som i alternativ 4? Og hvor skal loggen ligge: i filer i git eller i en database? Hvis det blir en logg: Hvordan skal aktøren gjøres troverdig, med en skrivevei som setter aktøren eller med en egen identitet per agent?
