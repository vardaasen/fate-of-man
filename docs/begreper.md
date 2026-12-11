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
Maskinell kontroll av hele diffen mellom hovedgrenen og en [fate-agentgren](#fate-agentgren) (`base..head`). Den avviser regelbrudd før de kommer inn i hovedgrenen, i stedet for å rulle tilbake etterpå. `fate merge` kjører `fate gate` før den fører grenen inn med fast-forward.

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

## Unngå (_Avoid_)
Begrepene under skal ikke brukes i dokumentasjon, plan-noder eller agentsvar. Bruk det foreslåtte begrepet i stedet.

| Unngå | Bruk i stedet | Hvorfor |
| :--- | :--- | :--- |
| «lag» alene | [kontroll-lag](#layer) eller [plannivå](#level) | Ordet er tvetydig mellom L1–L5 og strategisk/taktisk |
| «delvis hard», «halvhard», «myk port» | [`myk_regel`](#myk_regel-hard_port-og-mangler) eller [`hard_port`](#myk_regel-hard_port-og-mangler) | Håndhevingen er enten utenfor modellens skjønn eller ikke. Mellomting skjuler svakheter |
| «sak», «ticket», «oppgave» (om plan-enheter) | [`node`](#node) | Én enhet, ett navn |
| «godkjent» om ja fra en agent eller om en observasjon | [`approved`](#approved) | Bare fate-eier setter `approved` |
| «front» om alle noder uten innkommende kanter | [fate-front](#fate-front) | Ferdige noder skal ikke regnes med |

*Innføres med #23:* I første rad viser «Bruk i stedet» de tidligere navnene på `layer` og `level`, fordi en test leser den cellen bokstavelig.
