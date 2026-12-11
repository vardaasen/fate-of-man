# FOM-13: Innhold og grafer som ikke er arbeid (research, 2026-12-11)

Forslag til kontrakt for FOM-13 snitt 1. Dette er kildemateriale, ikke regler: ingenting her gjelder før fate-eier har bestemt seg og snitt 2 har landet skjemaet, ADR-en og begrepene.

## Kilder

**Lest selv i denne økten:**
- Issue #3 (med kommentaren om krav til tilstander, kontroller, overganger og eierskap), #13, #24 (med kommentaren om rydding) og #26.
- `docs/schema/plan-node.md`, `docs/begreper.md`, `docs/decisions.md` og `docs/research/triagering-3-agenter.md`.
- Wrapped-prosjektet: alle 34 filer i `noder/`, alle 7 i `ruter/`, alle 17 i `plan/`, `scripts/graphs.py` og CLAUDE.md. Tallene om Wrapped under er talt fra filene, ikke hentet fra issuene.
- RailTrack: AGENTS.md (reglene 1–11), `plan/` (RT-06 og RT-20), `docs/02b-brukerreiser.md`, `docs/03-systemdokumentasjon.md`, `docs/00b-begreps-og-kodekart.md`, `docs/01-kundemote.md` (begynnelsen), `docs/progress.md` (søk) og kildene til hjelpediagrammene i `backlog/` (fremdrifts-Hasse som Mermaid, brukerflyt og systemdesign).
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
- **Kildestatus er fritekst** med minst ti former. «kontrollert», «kontrollert mot 20-F», «delvis», «delvis, må sjekkes», «må sjekkes», «sekundærkilder», «vitneutsagn», «essayistisk», «Spotifys egne tall» og «bygger på 3 og 4» blander tre ting som #3 holder atskilt:
  - kontrollen (`kilder`)
  - kildetypen (`kildetype`)
  - forutsetningene, som #3 sier uttrykkelig at ikke skal stå i `kildetype`

### RailTrack
- **Diagram som kode:** Hjelpediagrammene er Mermaid i Markdown (`flowchart`, `stateDiagram-v2`, `erDiagram`), gjort om til PNG for rapporten. De ligger i `docs/` og i en mappe i `backlog/` som ikke er versjonert. Hvilket verktøy som laget PNG-ene, er ikke kontrollert. I Wrapped er det `mmdc`.
- **Fire slags diagrammer:**
  - Fremdrifts-Hasse (planen, nedenfra og opp, med fargeklasser for ferdig, på fronten og venter).
  - Beslutningskart fra kundemøtet: Hasse-form med nivåene N0–N2, og nodetilstandene «avklart», «utelukket» og «åpen» merket ✓, – og ?.
  - Brukerreiser og use-cases (`UJ-01`–`UJ-06`, `UC-L1`–`UC-L4`).
  - Arkitektur: komponenter, tilstandsmaskinen for avvik og ER-modellen.
- **Id-er og sporbarhet:** Alt viktig har faste id-er (`BR-*`, `FR-*`, `END-*`, `UJ-*`, `UC-L*`, `TC-*`, `ADR-*`, `AVV-*`, `KI-*`). Hver brukerreise har en linje «Kravsporing: BR-…, FR-…», altså kanter fra innhold til innhold i fritekst, slik «Berører:» er i Wrapped.
- **Diagrammene styrte:**
  - Regel 10 i RailTrack sier at diagrammene er «ledende, ikke etterarbeid», og at ingen UI-endring implementeres før brukerreisen og diagrammet «er på plass og godkjent».
  - Dokumentet har en versjon i toppen (1.0 → 1.2), og endringer kom gjennom endringsbestillinger (`END-01`–`03`) før koding. Det er tilbakegang: diagrammet ble endret, og godkjenningen ble gitt på nytt.
  - Dette står i motsetning til #13, der diagrammene er «hjelpemidler som ikke styrer noe».
- **Håndtegnet mot generert:** Fremdrifts-Hasse ble først skrevet for hånd i Mermaid med fargeklasser. RT-20 krever at diagrammet lages på nytt fra `fate hasse --mermaid`, med presiseringen at «`plan/` er eneste kilde til sannhet». Et håndtegnet diagram av noe som finnes som data, drev bort fra dataene.
- **Regler med nummer:** RailTrack viser til reglene med nummer («før koding (Regel 10)»). Det er regel-id-er uten at noen kontroll leser dem. Triageringen fant 10 regler i prosa og ingen hard port (variant E).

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
| innholdstype | fate-begrep, blir identifikator (`content_type`) med koden | En deklarert sort fate-innhold, med egne felt, kanter, tilstander og overganger. I Wrapped: tekst og rute | Kan skilles fra `level` og `layer` |
| `forutsetter` / forutsetning | faguttrykk (relasjon), identifikator i Wrapped | *B* forutsetter *A* når leseren må ha lest *A* før *B*. Ikke arbeidsrekkefølge | Må ikke gjenbruke `depends_on`, fordi `eligible` og `executable` bygger på den |
| rute | fate-begrep, blir identifikator | Ordnet liste med id-er (tekster eller andre ruter) i lesefølge | En rute er ikke en kant i forutsetningsgrafen, men en sekvens |
| `tilstand` | identifikator (i innholdstypen) | Der innholdet står i sin egen tilstandsmaskin | Skilles fra `status` på `node` |
| overgang | faguttrykk | Et lovlig steg i tilstandsmaskinen, med krav og en eier | **Kollisjon:** #3 bruker «overganger» også om teksten *mellom* tekstene i en rute (`overganger-skrevet`). Forslag: kall den teksten «bindetekst», og la overgang bety bare tilstandsovergang, som i `plan-node.md` |
| tilbakegang | fate-begrep, fate-tilbakegang | En overgang bakover som *følger av* en endring (teksten eller en tekst i ruten er endret), ikke av en handling fra fate-eier | Det som skiller innhold fra `node`, som aldri går tilbake fra `done` |
| kontroll | identifikator i innholdstypen (`kilder`, `stil`, `lesetid`) | En vurdering av innholdet som agenten eller maskinen setter, og som slutter å gjelde når innholdet endres | |
| `godtatt` | identifikator | Liste over kontroller der fate-eier har godtatt avviket som kontrollen viser nå | Ikke det samme som `approved` (lov til å arbeide) eller `godkjent` (se under) |
| `godkjent` (tilstand) | identifikator i innholdstypen | Sluttilstanden der fate-eier har godtatt innholdet etter kontrollene | Nærmere `done` enn `approved`. _Avoid_-raden om «godkjent» gjelder ja fra en agent; her setter bare fate-eier den, og ordet brukes bare som identifikator |
| fate-fingeravtrykk | fate-begrep | SHA-256 av innholdets tekst, lagret når en kontroll ble satt. Avvik betyr at kontrollen ikke gjelder lenger | Fra Doorstop sitt `reviewed` |
| kobling fra node til innhold | fate-begrep, fate-kobling; blir identifikator (`touches`) med koden | At en `node` i `plan/` berører bestemte id-er i fate-innholdet | Erstatter «Berører:» i brødteksten |
| eier av et felt | fate-begrep | Hvem som kan sette feltet: fate-eier, agent eller maskin (beregnes og lagres ikke) | I Wrapped er forfatteren fate-eier, så kontrakten trenger ikke en egen forfatterrolle |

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
| `godkjent → til-kontroll` (tilbakegang) | Teksten er endret etter kontroll (fingeravtrykket stemmer ikke) | maskin, som følge av endringen |

| Felt | Eier | Ved endring av teksten |
| :--- | :--- | :--- |
| `tilstand` | fate-eier (agenten bare ved bestilt opprettelse) | `godkjent` → `til-kontroll` |
| `skrevet-av` | agent ved opprettelse; fate-eier setter `forfatter` eller `begge` | uendret |
| `kildetype`, `kilder`, `stil` | agent | `kilder` og `stil` → `ukontrollert` |
| `godtatt`, `lesetid-mål` | fate-eier | `godtatt` tømmes |
| `lesetid` | maskin (beregnes, lagres ikke) | beregnes på nytt |

### Rute

| Fra → til | Krav | Hvem |
| :--- | :--- | :--- |
| (ny) → `forslag` | – | agent eller fate-eier |
| `forslag → rekkefølge-bestemt` | – | fate-eier |
| `rekkefølge-bestemt → overganger-skrevet` | Bindetekstene finnes | fate-eier |
| `overganger-skrevet → godkjent` | Alle tekstene i ruten, også i underruter, er `godkjent`, og kontrollene av bindetekstene er oppfylt som for tekster | fate-eier |
| `godkjent → overganger-skrevet` (tilbakegang) | Bindetekstene er endret, eller en tekst i ruten har gått tilbake | maskin |
| `→ rekkefølge-bestemt` (tilbakegang) | Tekstlisten eller rekkefølgen er endret | maskin |

### Hvordan tilbakegangen oppdages
Overgangene kan, som for plan-noder, ikke sjekkes fra ett øyeblikksbilde. Tre måter:

1. **Fate-fingeravtrykk i filen (anbefalt):** Når agenten setter `kilder` eller `stil`, lagres SHA-256 av teksten sammen med kontrollen. `fate check` ser i ett øyeblikksbilde at fingeravtrykket ikke stemmer, og rapporterer kontrollene som utgått og tilstanden som tilbakegått.
   - **Gir:** Virker uten git, i hver harness og i fate-eiers egen editor. Er lik Doorstop sitt `reviewed`.
   - **Koster:** Agenten kan regne ut fingeravtrykket på nytt og skrive det inn. Derfor må `fate gate` avvise et nytt fingeravtrykk som ikke følger en ny verdi i `kilder` eller `stil` fra agenten.
2. **Bare git-diffen i `fate gate`** (ADR-005 punkt 6): Gaten ser at teksten er endret mellom base og head, og krever at kontrollene er nullstilt i samme diff.
   - **Gir:** Ingen nye felt.
   - **Koster:** Krever git, og Wrapped-prosjektet er ikke et git-repo i dag. Endringer fate-eier gjør på hovedgrenen, går ikke gjennom gaten.
3. **Utledet, ikke lagret:** Effektiv tilstand = lagret tilstand, med tilbakegang når fingeravtrykket ikke stemmer. Det er samme tanke som at `blocked` utledes og ikke lagres (`plan-node.md`). Skrivestien (FateMonitor, `fate tui`) skriver tilbakegangen inn når fate-eier rører filen neste gang. Dette er en del av alternativ 1, ikke et eget alternativ.

**Anbefaling:** 1 og 3 sammen, med 2 som kontroll i gaten der repoet er et git-repo.

## 3. Wrapped-prosjektet etter kontrakten

- **Tekstene (34):**
  - Får tilstanden `skisse`. Problem, karakterer og belegg er notert, men ingen tekst er skrevet.
  - `skrevet-av` kan ikke leses ut av filene og må settes av fate-eier.
  - `forutsetter` beholdes som det er. De 12 kantene gir en gyldig, asyklisk graf, og de 23 tekstene uten forutsetninger vises som enkeltstående, slik #3 og FOM-13 krever. Hasse-utlegget blir det samme som `graphs.py` tegner per kjede, men for hele mengden.
- **Kildestatus:** Fritekstfeltet må deles i `kilder` og `kildetype` ved overgangen. Forslag til mapping, som fate-eier må bekrefte:

  | Fritekst i dag | `kilder` | `kildetype` |
  | :--- | :--- | :--- |
  | «kontrollert», «kontrollert mot 20-F» | `kontrollert` | må vurderes per tekst |
  | «kontrollert (MBW gjengir Spotify)», «kontrollert (IFPI via MBW)» | `kontrollert` | `sekundær` |
  | «delvis», «delvis, må sjekkes» | `delvis` | må vurderes |
  | «må sjekkes» | `ukontrollert` | – |
  | «sekundærkilder» | uklart (kontrollert mot sekundærkilden?) | `sekundær` |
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
  - Det samme løses fem ganger: id, kanter, sykelsjekk, tilbakegang ved fingeravtrykk og eier per felt.
  - Ulike svar på det samme spørsmålet, som er feilen #26 beskriver.
  - Wrapped-prosjektet og RailTrack viser at tekster og brukerreiser har nøyaktig samme form: filer med id, kanter i fritekst og en godkjenning som må gis på nytt etter endring.

### Alternativ C (anbefalt): Felles grafkjerne for det som er skrevet for hånd; det avledede er egne typer
- **Kjernen:** fate-innhold med id, deklarerte kanttyper, en tilstandsmaskin med eier per felt og tilbakegang ved fate-fingeravtrykk. Kjernen kjenner ikke Wrapped-prosjektet: innholdstypene deklareres som data og valideres strengt ved grensen til typer i Swift.
- **Tekster og ruter** er de første innholdstypene.
- **Diagrammer skrevet for hånd** (brukerreiser, beslutningskart, arkitektur tegnet for hånd) er fate-innhold etter samme kontrakt. «Låst» blir sluttilstanden (som `godkjent`), og tilbakegangen ved endring er den samme som for tekster. *Merk:* «låst» svarer til `godkjent`, ikke til `godtatt`, slik #13 antyder. `godtatt` er en liste over godtatte avvik i en kontroll.
- **Diagrammer hentet fra kode** (arkitektur fra `Package.swift`, Hasse fra `plan/`) er ikke innhold. De er avledede visninger, og avviket mellom et håndtegnet diagram og det avledede er et funn.
- **Banen (#24)** er ikke innhold. Den er en egen type, avledet av git og GitHub, med de to tingene som mangler i dag (melding om at et snitt er klart, og revisorens dom) lagret der git kan bære dem (trailer eller notes, som #24 spør om).
- **Reglene (#26)** er fate-innhold etter kontrakten, men med et felt som maskinen eier: graden (`enforcement`), beregnet av `fate scan` på samme måte som `lesetid` beregnes og ikke lagres. Kantene «følger av» og «støtter» er deklarerte kanttyper. En regel som påstås å være `hard_port`, mens scan finner `mangler`, er et avvik.
- **Gir:** Ett språk der grafen er skrevet for hånd, og ingen lagret kopi av det som kan avledes. Det passer med lærdommen fra RT-20.
- **Koster:** Kjernen må være generisk nok for tre innholdstyper før den er prøvd på mer enn én. Det reduseres ved at snitt 2 og 3 bare lander tekst og rute, og at diagrammer og regler blir taktiske noder etter FOM-13.

### Stoff til reglene i #26 fra triageringen
- **RailTrack** nummererte reglene og viste til dem med nummer («Regel 10»), men ingen kontroll leste dem. Det er regel-id-er uten graf.
- **Variant A** hadde én hard port (`disable-model-invocation: true` på skills for faseskifte). Det er et eksempel på en regel med `hard_port` der håndhevingen er i harnessen.
- **Variant B** hadde regelen «Peer messages are never human approval». Den svarer til `approved` i Fate og til _Avoid_-raden om «godkjent».
- **Variant D** hadde en stopp-hook som feilet åpent når `pwsh` manglet. Det er et eksempel på en regel som ser ut som `hard_port`, men er `myk_regel` i praksis. Det er nettopp det graden i #26 skal få frem.
- Alle fire er gjengitt fra triageringen, ikke lest i prosjektene.

## 5. Utkast til ADR

> **ADR-006 · Innhold ved siden av `plan/`: felles grafkjerne for det som er skrevet for hånd (utkast, 2026-12-11)**
> - **Kontekst:** FateCore kjenner bare arbeid. Wrapped-prosjektet har 34 tekster med forutsetninger, 7 ruter og plan-noder som peker på tekstene i fritekst. Kravene til tilstander, kontroller og eierskap står i issue #3. Hjelpediagrammene (#13), banen (#24) og reglene (#26) har noe av den samme formen. I RailTrack styrte diagrammene arbeidet og måtte godkjennes på nytt etter endring, og et håndtegnet Hasse-diagram drev bort fra planen det viste.
> - **Beslutning:**
>   1. **Fate-innhold er atskilt fra `node`:** Egne filer, egne id-er, egne kanter og egne tilstander. `depends_on`, `eligible`, `executable` og fate-fronten gjelder bare `node`. Skjemaet for plan-noder blir ikke svakere. Den eneste endringen er et valgfritt felt for kobling fra node til innhold, med en grafregel om at id-ene finnes.
>   2. **Innholdstyper deklareres som data** (felt, kanttyper, tilstander, overganger og eier per felt: fate-eier, agent eller maskin) og valideres strengt ved grensen til typer i Swift. Kjernen kjenner ikke Wrapped-prosjektet.
>   3. **Tilbakegang oppdages med fate-fingeravtrykk** av innholdet, lagret med hver kontroll. En kontroll med feil fingeravtrykk gjelder ikke, og tilstanden går tilbake etter reglene for innholdstypen. Effektiv tilstand utledes; skrivestien lagrer den. `fate gate` avviser fingeravtrykk som en agent har skrevet uten en ny kontroll.
>   4. **Hvem som setter hva:** Bare fate-eier flytter innhold fremover og setter `godtatt`. Agenten kan opprette bestilt innhold i første tilstand og sette kontroller. Maskinen beregner det som ikke lagres.
>   5. **Hjelpediagrammer skrevet for hånd og regler er fate-innhold** etter samme kontrakt, i egne taktiske noder. Diagrammer hentet fra kode og banen per node er avledede typer og lagres ikke som innhold.
> - **Konsekvens:**
>   - Én kontroll (`fate check` for innhold) for ukjente id-er, sykler og ugyldige overganger.
>   - Wrapped-prosjektet må dele kildestatusen i `kilder` og `kildetype` og flytte «Berører:» til frontmatter.
>   - `scripts/graphs.py` kan bli tynnere: tegningen blir igjen, kontrollen flyttes inn i Fate.
>   - FOM-14 kan bygge på eierskapet per felt.
>   - Taktiske noder med `approved: false`: ruter, Hasse-utlegg av forutsetninger, kobling fra node til innhold, hjelpediagrammer og regler med grad.

## 6. Spørsmål fate-eier må avgjøre før snitt 2

1. **Språk i feltene:** Skal kontrakten bruke navnene fra #3 (`tilstand`, `godtatt`, `skrevet-av`) eller engelske navn som `plan-node.md` (`state`, `accepted`, `written_by`), med Wrapped-navnene som verdier i innholdstypen?
2. **Hvor innholdstypene deklareres:** I en fil i repoet (for eksempel ved siden av `plan/`), i profilen i poolen, eller begge med overstyring? Og hvilke kataloger er fate-innhold?
3. **Kjerne eller data:** Er alternativ C riktig? Skal kjernen være generisk med innholdstyper som data, eller skal tekst og rute være faste typer i Swift først og gjøres generiske når den andre innholdstypen kommer?
4. **Kobling fra node til innhold:** Er et valgfritt felt i plan-noden (for eksempel `touches`) akseptabelt som utvidelse av `plan-node.md`? Skal det kunne peke på en hel innholdstype eller en gruppe (`kjede`), eller bare på id-er?
5. **Ruter og forutsetninger:** Skal en rute der en tekst kommer før forutsetningen sin, eller der forutsetningen mangler, være et brudd, en merknad eller tillatt? Wrapped-prosjektet har ni slike tilfeller.
6. **Samme tekst flere ganger i en nøstet rute:** WR-50 har WR-6 og WR-19 to ganger. Er det et brudd, og telles lesetiden én eller to ganger?
7. **Bindetekst:** Kan teksten mellom tekstene i en rute hete «bindetekst» (eller noe annet), slik at «overgang» bare betyr tilstandsovergang? Da må tilstanden `overganger-skrevet` få et nytt navn.
8. **Tilbakegang:** Fingeravtrykk i filen (anbefalt), bare git-diffen i gaten, eller begge? Skal Wrapped-prosjektet bli et git-repo (ADR-005 sier at det er forfatterens valg)?
9. **«Låst» i #13:** Er «låst» sluttilstanden (`godkjent`), som foreslått her, eller noe annet? Og skal diagrammer kunne styre arbeidet, slik de gjorde i RailTrack, eller bare være hjelpemidler, slik #13 sier?
10. **Rekkevidden til FOM-13:** Skal snitt 2–3 bare lande tekst og rute (anbefalt), med diagrammer og regler som taktiske noder etter FOM-13? Eller skal kontrakten prøves på et diagram allerede i snitt 3?
11. **Fixture:** Wrapped-prosjektet direkte, eller en anonymisert kopi? Innholdet er et uferdig essay med navn på virkelige personer og selskaper.
