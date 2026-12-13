# Begreper

Dette er den eneste kilden til definisjoner av begrepene i Fate of Man. Andre dokumenter lenker hit i stedet for å gjenta definisjonene. De formelle predikatene og feltene i frontmatter er definert i frontmatter-skjemaet ([`docs/schema/plan-node.md`](./schema/plan-node.md), FOM-02).

Begrepene har tre slags navn:
- **Identifikator:** Finnes begrepet i koden, i JSON eller i CLI-en, er identifikatoren begrepet. Den skrives som kode, for eksempel `approved` eller `fate gate`.
- **fate-begrep:** Et vanlig ord som repoet gir en snevrere betydning, og som ikke har en identifikator, får prefikset `fate-`, for eksempel fate-front.
- **Faguttrykk:** Presise faguttrykk (poset, Hasse-kant, transitiv reduksjon, avhengighet) beholdes uten prefiks.

## Oversikt

| Begrep | Slag | Tidligere navn |
| :--- | :--- | :--- |
| [`node`](#node) | identifikator (`PlanNode`, `Diagnostic.node`) | |
| [avhengighet](#avhengighet) | faguttrykk (`depends_on`) | |
| [poset](#poset), [Hasse-kant](#hasse-kant), [transitiv reduksjon](#transitiv-reduksjon) | faguttrykk | |
| [fate-front](#fate-front) | fate-begrep (`fate front`) | front |
| [`eligible`](#eligible), [`executable`](#executable) | identifikator | Eligible, Executable |
| [`level`](#level) | identifikator | plannivå |
| [`approved`](#approved) | identifikator | menneske-godkjenning |
| [fate-eier](#fate-eier) | fate-begrep (unntak fra identifikatorregelen) | mennesket, eieren, brukeren |
| [fate-snitt](#fate-snitt) | fate-begrep | snitt |
| [`layer`](#layer) | identifikator (`layer`, `L1`–`L5`) | kontroll-lag |
| [`myk_regel`, `hard_port` og `mangler`](#myk_regel-hard_port-og-mangler) | identifikator | myk regel, hard port |
| [fate-stopp](#fate-stopp) | fate-begrep, innføres med #23 | Stopp-port |
| [fate-agentgren](#fate-agentgren) | fate-begrep | agent-gren |
| [hovedgren](#hovedgren) | identifikator (`--main`, `main_branch`) | |
| [`fate gate`](#fate-gate) | identifikator | grensekontroll |
| [fate-gulvet](#fate-gulvet) | fate-begrep | git-gulvet |
| [fate-isolasjon](#fate-isolasjon) | fate-begrep | OS-isolasjon |
| [`harness`](#harness) | identifikator (`--harness`, `harnesses`) | |
| [fate-pekerfil](#fate-pekerfil) | fate-begrep | pekerfil |
| [`contract_drift`](#contract_drift) | identifikator | kontraktsdrift |
| [`--pool`](#--pool) | identifikator (`--pool`, `FATE_POOL`) | pool |
| [`--profile`](#--profile) | identifikator (`--profile`, profilnavnene) | profil |
| [fate-innhold](#fate-innhold) | fate-begrep | innhold |
| [fate-innholdstype](#fate-innholdstype) | fate-begrep (`types` i `fate-content.json`) | |
| [`fate-content.json`](#fate-contentjson) | identifikator | |
| [forutsetning](#forutsetning) | faguttrykk (`requires`) | `forutsetter` |
| [`fate_text`](#fate_text) | identifikator | fate-tekst, forfatterens tekst |
| [`text_hash`](#text_hash) | identifikator | fate-tekstavtrykk |
| [`writers`](#writers) | identifikator | fate-felteier |
| [`state`](#state) | identifikator | `tilstand` |
| [`control`](#control) | identifikator (`kind: control`) | kontroll |
| [`accepted`](#accepted) | identifikator | `godtatt` |
| [fate-hendelseslogg](#fate-hendelseslogg) | fate-begrep (`log_dir`) | hendelseslogg |
| [fate-projeksjon](#fate-projeksjon) | fate-begrep | |
| [fate-tilbakegang](#fate-tilbakegang) | fate-begrep (`regress`) | tilbakegang |
| [bindetekst](#bindetekst) | faguttrykk, innføres med noden for ruter | «overganger» om tekst |
| [`examples`](#examples) | identifikator (`examples/`, `content-examples/`) | «fixture», «fasit» |
| [`golden`](#golden) | identifikator (`Golden/`) | «fasit» |

## Graf og plan

### `node`
En arbeidspakke i `plan/`: én Markdown-fil med YAML-frontmatter, et mål og en Definition of Done. I koden er den `PlanNode`, og diagnosene peker til den med `Diagnostic.node`.

### Avhengighet
`node` *B* avhenger av `node` *A* når *B* ikke kan påbegynnes før *A* er ferdig. Avhengighetene står i feltet `depends_on`. Hver `node` deklarerer sine sanne, direkte avhengigheter, også de som i tillegg følger indirekte via andre noder.

### Poset
En delvis ordnet mengde: nodene sammen med den transitive tillukningen av avhengighetene. Den må være asyklisk.

### Hasse-kant
En *dekkende* relasjon: *A* → *B* der det ikke finnes noen node *C* slik at *A* → *C* → *B*. Hasse-diagrammet viser bare disse kantene. `fate hasse` skriver dem ut.

### Transitiv reduksjon
Operasjonen som fjerner alle kanter som følger av andre kanter, slik at bare Hasse-kantene står igjen. Den utføres av motoren, ikke av den som skriver nodene.

### fate-front
Nodene som ikke er `done`, men der alle nodene i `depends_on` er `done`. Det er de nodene som er `eligible`, altså neste lovlige steg i grafen. `fate front` viser fate-fronten i to deler: nodene som er `executable`, og resten av dem som er `eligible`.

### `eligible`
En `node` med `status` ulik `done`, der alle nodene i `depends_on` har `status: done`. Den er synlig for [fate-eier](#fate-eier), slik at den kan godkjennes. Den formelle definisjonen står i [skjemaet](./schema/plan-node.md#predikater).

### `executable`
En `node` som er `eligible`, har `approved: true` og ikke har `status: paused`. Bare da får en agent arbeide på den. Den formelle definisjonen står i [skjemaet](./schema/plan-node.md#predikater).

### `level`
Om en `node` er `strategic` (retning, fundament, langsiktig verdi) eller `tactical` (konkret leveranse). `level` er ikke det samme som `layer`.

### `approved`
Feltet som sier at [fate-eier](#fate-eier) har gitt en agent lov til å arbeide på en `node`. Bare fate-eier setter `approved: true` og committer det. Det er ikke `approved` når en annen agent sier ja, eller når en observasjon, kritikk eller idé blir tolket som en ordre.

### fate-eier
Mennesket som eier repoet. Bare fate-eier setter `approved: true` og `status: done`, og bare fate-eier kjører `fate merge`. I koden heter rollen `Actor.human`, men den identifikatoren finnes bare inne i Swift-koden. Derfor er fate-eier et bevisst unntak fra regelen om at identifikatoren er begrepet.

### fate-snitt
Ett vertikalt snitt av en `node`: en avgrenset leveranse som verifiseres for seg, på sin egen [fate-agentgren](#fate-agentgren), før neste fate-snitt begynner. Nodene lister sine fate-snitt under `## Snitt`.

## Kontrollflyt

### `layer`
Ett av de fem ortogonale kontroll-lagene `L1`–`L5`, som regulerer hver sin feilmåte i agentisk koding. `fate scan` rapporterer dem under `layers`, og de er beskrevet i [`kontrollflyt-5-lag.md`](./kontrollflyt-5-lag.md). `layer` er ikke det samme som `level`.

### `myk_regel`, `hard_port` og `mangler`
Verdiene for `enforcement` i `fate scan`, som sier hvordan en kontroll håndheves:
- **`myk_regel`:** Kontrollen er uttrykt som tekst (i `AGENTS.md`, en prompt eller en skill) som agenten må velge å følge. Den er portabel og billig, men svikter under tidspress og i lang kontekst.
- **`hard_port`:** Kontrollen håndheves utenfor modellens skjønn, av harnessen, en hook, typesystemet eller en maskinell sjekk. Den holder uavhengig av hva modellen «tror».
- **`mangler`:** `fate scan` fant ikke noe bevis for kontrollen.

Det finnes ingen mellomting (se _Avoid_ under).

### fate-stopp
Rekkefølgen i `AGENTS.md` §2: diagnose, kort plan, stopp til fate-eier godkjenner, ett [fate-snitt](#fate-snitt) og verifisering. Den er `myk_regel`.

*Innføres med #23.* Til da heter overskriften i `AGENTS.md` §2 fortsatt «Stopp-port», fordi `fate scan` leter etter det ordet.

### fate-agentgren
En git-gren reservert for agentens commits. Hele diffen fra `git merge-base <hovedgren> <fate-agentgren>` til fate-agentgrenen er per definisjon agentens arbeid, og `fate gate` vurderer den etter agent-reglene.

### Hovedgren
Grenen `fate gate` og `fate merge` sammenligner med og fører fate-agentgrenen inn i. Den oppgis med `--main` og står som `main_branch` i JSON.

### `fate gate`
Maskinell kontroll av hele diffen mellom hovedgrenen og en [fate-agentgren](#fate-agentgren) (`base..head`). Den avviser regelbrudd før de kommer inn i hovedgrenen, i stedet for å rulle tilbake etterpå. `fate merge` kjører `fate gate` før den fører grenen inn med fast-forward. For [fate-innhold](#fate-innhold) håndhever den CB0–CB5 og kontrollen av `head` (CL1–CP), og skriver regelen som id-en i [`schema/content.md`](./schema/content.md#grensen-i-fate-gate-cb).

### fate-gulvet
Git-hookene `pre-commit` og `pre-merge-commit` fra `pool/git-hooks/`. De kjører `fate guard --git staged` og `fate gate`, og gjelder alle som committer, også fate-eier. De er `myk_regel`, fordi `--no-verify` overstyrer dem.

### fate-isolasjon
Agenten kjører i en isolert kjøretid der operativsystemet hindrer den i å skrive til hovedrepoet og dets `.git/`. Den arbeider i en egen klone og leverer bare commits, som fate-eier henter med `fate merge --from`. Mekanismen i dag er en macOS-VM med Tart ([`pool/isolation/tart/`](../pool/isolation/tart/README.md)). `git worktree` og en lokal klone uten isolasjon er ikke fate-isolasjon. Se [ADR-005](./decisions.md).

### `harness`
Verktøyet agenten kjører i, for eksempel Claude Code, `agy` eller GitHub Copilot CLI. `fate guard --harness` og `harnesses` i `fate scan` bruker navnet.

## Kontrakt og pool

### fate-pekerfil
En tynn inngangsfil for en bestemt `harness` (for eksempel `CLAUDE.md` eller `.github/copilot-instructions.md`) som bare peker til `AGENTS.md` og ikke har eget regelinnhold.

### `contract_drift`
Når to inngangsfiler gir ulike svar på det samme spørsmålet, typisk fordi en fate-pekerfil har duplisert innhold som senere er endret ett sted. `fate scan` rapporterer det under `contract_drift`.

### `--pool`
Den kuraterte, portable samlingen av skills, maler, profiler og hooks i `pool/`. Den er domenenøytral og uten maskinstier. `fate init` og `fate scan` finner den med `--pool` eller miljøvariabelen `FATE_POOL`.

### `--profile`
En ferdig kombinasjon av kontrakt og verktøy fra poolen, tilpasset én arbeidssituasjon: `lett`, `solo-ux` eller `fler-agent`. Hver profil er beskrevet i `pool/profiles/<navn>/PROFILE.md`.

## Innhold
Fate-innhold er definert normativt i [`schema/content.md`](./schema/content.md), og beslutningen står i [ADR-006](./decisions.md).

### fate-innhold
Filer med egne id-er, kanter og tilstander ved siden av `plan/`, som ikke er arbeid: tekstene i et skriveprosjekt, og senere ruter, hjelpediagrammer skrevet for hånd og regler. En innholdsfil er ikke en `node`. Den har ingen `depends_on`, er aldri `eligible` eller `executable` og står ikke på fate-fronten.

### fate-innholdstype
En deklarert sort fate-innhold, med katalogene, `fate_text`, feltene, tilstandene og overgangene. Typene står under `types` i [`fate-content.json`](#fate-contentjson). I Wrapped er tekster den første typen.

### `fate-content.json`
Deklarasjonen av fate-innholdet i roten av et prosjekts repo: hvilke kataloger som er innhold, hvilken fate-innholdstype hver har, og hvor loggene ligger (`log_dir`). Poolen gir bare en mal.

### Forutsetning
*B* har forutsetningen *A* (står i `requires`) når leseren må ha lest *A* før *B*. Det er ikke arbeidsrekkefølge og ikke en [avhengighet](#avhengighet). En tekst uten forutsetninger i noen retning står alene.

### `fate_text`
Den delen av en innholdsfil som er fate-eiers tekst: delen under overskriften i `fate_text.heading` (i Wrapped `## Tekst`). Den er grunnlaget for `text_hash` og lesetiden, og for vakten for forfatterens tekst i FOM-14. Notater i brødteksten og frontmatter er ikke `fate_text`.

### `text_hash`
SHA-256 av den normaliserte `fate_text`, skrevet som `sha256:` og 64 heksadesimale tegn, og lagret i hver hendelse. En vurdering gjelder bare for teksten med samme `text_hash`. Ikke det samme som `FileFingerprint`, som er SHA-256 av hele filen i minnet for å avvise skriving til en fil som er endret siden visningen, og som aldri lagres.

### `writers`
Hvem som kan sette et felt i fate-innholdet: `owner` (fate-eier) og/eller `agent`. Det er samtidig hvem som kan skrive hendelser som setter feltet. Felt som beregnes, har ingen `writers`.

### `state`
Der fate-innholdet står i sin egen tilstandsmaskin, med verdier som innholdstypen deklarerer (i Wrapped `skisse`, `utkast`, `til-kontroll` og `godkjent`). Ikke det samme som `status` på en `node`. «godkjent» er her en verdi som bare fate-eier setter, ikke et ja fra en agent (se _Avoid_).

### `control`
En vurdering av `fate_text` som agenten (eller fate-eier) setter, for eksempel `sources` og `style`. Den gjelder bare for teksten med samme `text_hash` og går ellers tilbake til `reset`. En kontroll som maskinen beregner og ikke lagrer, som lesetiden, har slaget `computed`.

### `accepted`
Listen over kontroller der fate-eier har godtatt avviket som kontrollen viser nå. Ikke det samme som `approved` (lov til å arbeide på en `node`) eller tilstanden `godkjent`.

### fate-hendelseslogg
Loggen der sannheten om `state`, `accepted`, kontrollene og verdifeltene står, én fil per innholds-id i `log_dir`. Hver hendelse har aktør, handling, id og `text_hash`. Hendelser legges bare til, og på en [fate-agentgren](#fate-agentgren) kan bare agentens hendelser legges til. `fate gate` er grensen.

### fate-projeksjon
Feltene i frontmatter som regnes ut av fate-hendelsesloggen. De gjør filen lesbar, men er ikke sannheten: står de der med en annen verdi enn loggen gir, er det et brudd, og loggen gjelder.

### fate-tilbakegang
At en vurdering slutter å gjelde fordi `fate_text` er endret etter at den ble gjort: tilstanden går tilbake (for tekster `godkjent` → `til-kontroll`, deklarert i `regress`), kontrollene blir `reset`, og `accepted` tømmes. Den lagres ikke, men utledes som den effektive verdien. En `node` går aldri tilbake fra `done`.

### Bindetekst
Teksten mellom tekstene i en rute. «Overgang» betyr bare tilstandsovergang, som i [skjemaet for plan-noder](./schema/plan-node.md#statusoverganger-typestate). Innføres med noden for ruter.

## Eksempler og tester

### `examples`
Eksemplene som viser hva skjemaene i `docs/schema/` betyr: mappene `valid/` og `invalid/` i [`examples/`](./schema/examples/) for plan-noder og i [`content-examples/`](./schema/content-examples/) for fate-innhold (engelsk faguttrykk: conformance suite). En implementasjon er riktig når den godtar hvert eksempel i `valid/` og avviser hvert eksempel i `invalid/` med nøyaktig regelen i navnet. Eksemplene finnes fordi en regel i tekst kan leses på flere måter, mens et eksempel bare kan godtas eller avvises. Testene i FateCore kjører hvert av dem. Eksemplene hører til Fate, ikke til prosjektene som bruker Fate: et prosjekt har sine egne filer og kjører `fate check` eller `fate content check` på dem.

### `golden`
Lagret utdata fra CLI-en, i `Tests/FateCoreTests/Golden/`, som ny kode må gi likt (engelsk faguttrykk: golden files). En endret `golden`-fil betyr endret utdata og må meldes. Ikke det samme som [`examples`](#examples): `golden` låser hva `fate` skriver, eksemplene låser hva skjemaet betyr.

## Unngå (_Avoid_)
Begrepene under skal ikke brukes i dokumentasjon, plan-noder eller agentsvar. Bruk det foreslåtte begrepet i stedet.

| Unngå | Bruk i stedet | Hvorfor |
| :--- | :--- | :--- |
| «lag» alene | [kontroll-lag](#layer) eller [plannivå](#level) | Ordet er tvetydig mellom L1–L5 og strategisk/taktisk |
| «delvis hard», «halvhard», «myk port» | [`myk_regel`](#myk_regel-hard_port-og-mangler) eller [`hard_port`](#myk_regel-hard_port-og-mangler) | Håndhevingen er enten utenfor modellens skjønn eller ikke. Mellomting skjuler svakheter |
| «sak», «ticket», «oppgave» (om plan-enheter) | [`node`](#node) | Én enhet, ett navn |
| «godkjent» om ja fra en agent eller om en observasjon | [`approved`](#approved) | Bare fate-eier setter `approved` |
| «front» om alle noder uten innkommende kanter | [fate-front](#fate-front) | Ferdige noder skal ikke regnes med |
| «fixture», «fixtures», «fixturen», «fixturene» | [`examples`](#examples) | Eksemplene har ett navn, identifikatoren |
| «fingeravtrykk» om `text_hash` | [`text_hash`](#text_hash) | `FileFingerprint` er fingeravtrykket som avviser skriving til en endret fil. `text_hash` er noe annet |
| «node» om innhold | [fate-innhold](#fate-innhold) | En `node` er arbeid. Fate-innhold er ikke arbeid |
| «overgang» om bindetekst | [bindetekst](#bindetekst) | «Overgang» betyr bare tilstandsovergang (ADR-006, beslutning 7) |

*Innføres med #23:* I første rad viser «Bruk i stedet» de tidligere navnene på `layer` og `level`, fordi en test leser den cellen bokstavelig.
