# Kontrollflyt i fem `layer` (`L1`–`L5`)

Agentisk koding svikter på ulike måter, og ingen enkelt mekanisme dekker alle. Fate of Man skiller derfor mellom fem ortogonale **`layer`** ([begreper](./begreper.md#layer)). Hvert `layer` svarer på sitt eget spørsmål og beskytter mot sin egen feilmåte. `layer`-ene utfyller hverandre og konkurrerer ikke.

## Grunnprinsipp: `myk_regel` vs. `hard_port`
Hvert `layer` kan håndheves med en [`myk_regel`](./begreper.md#myk_regel-hard_port-og-mangler) eller en [`hard_port`](./begreper.md#myk_regel-hard_port-og-mangler). Kontroller som er `myk_regel`, er billige og portable, men faller ut under tidspress, i lang kontekst og når brukeren skriver i uformell tone. Kontroller som er `hard_port`, er dyrere å sette opp, men holder uansett hva modellen «tror». Et `layer` er bare så sterkt som den svakeste håndhevingen det faktisk har. Dokumentasjonen skal derfor alltid oppgi hvilken av de to det er snakk om.

## L1 — Intensjon & invarianter
- **Spørsmål:** Hva skal bygges, og hva er ufravikelig forbudt?
- **Feilmåte:** Intensjonsdrift, scope creep og brudd på grunnregler.
- **Håndheving i dag:** `myk_regel`. Kontrakten i [`AGENTS.md`](../AGENTS.md) §1 og §3, `Mål` og `Definition of Done` i hver plan-node, og et felles domenespråk i [`begreper.md`](./begreper.md). Domenespråket har en egen _Avoid_-liste, slik at samme ting alltid får samme navn.

## L2 — Fase- og godkjenningsport
- **Spørsmål:** *Når* får agenten skrive?
- **Feilmåte:** Agenten handler før fate-eier har satt `approved`, for eksempel når en observasjon eller idé blir tolket som en ordre.
- **Håndheving i dag:** Stopp-porten i [`AGENTS.md`](../AGENTS.md) §2 og feltet `approved` i plan-nodene.

> **Merk:** Stopp-porten i `AGENTS.md` §2 er alene en **`myk_regel`**. Den er tekst som modellen kan glemme eller overtolke. `hard_port` på L2 krever støtte i kjøretiden, for eksempel at harnessen blokkerer skriving (Plan Mode), at en skill bare kan startes av fate-eier (`disable-model-invocation: true`), eller at `approved` sjekkes maskinelt før arbeid starter (FOM-04/FOM-05). Før én av disse er på plass, er L2 kun så sterk som agentens etterlevelse.

## L3 — Arbeidspakker & avhengigheter
- **Spørsmål:** I hvilken rekkefølge, og hvordan overlever tilstanden mellom sesjoner?
- **Feilmåte:** Arbeid startes før forutsetningene er ferdige, og konteksten går tapt mellom sesjoner.
- **Håndheving i dag:** `myk_regel` (strukturert i filer). `plan/*.md` danner et [poset](./begreper.md#poset) med eksplisitte avhengigheter, men [fate-fronten](./begreper.md#fate-front) regnes foreløpig ut for hånd. Når FOM-04 beregner fate-fronten maskinelt, er det fortsatt ikke en `hard_port`. Å beregne og vise fate-fronten blokkerer ikke modellen. Den blir først en `hard_port` når beregningen er koblet til en blokkerende sjekk eller hook som stopper arbeid på noder som ikke er `executable`.

## L4 — Deterministisk runtime- og sikkerhetsport
- **Spørsmål:** Hva er fysisk blokkert, uansett hva modellen tror?
- **Feilmåte:** Farlige verktøykall og uventet kodekjøring (OWASP Agentic `ASI02`/`ASI05`).
- **Håndheving i dag:** Ingen i dette repoet. Fail-closed hooks samles i `pool/` (FOM-03).

## L5 — Uavhengig verifikasjon
- **Spørsmål:** Stemmer både teknikken og intensjonen?
- **Feilmåte:** Agenten rapporterer selv at noe er ferdig uten bevis, og den som verifiserer, gir etter for press (pleasing).
- **Håndheving i dag:** `myk_regel`. Verifiseringssteget i Stopp-porten. `hard_port`-kontroller kommer med skjema-fixtures (FOM-02) som FateCore-testene skal bestå (FOM-04).

## Flere harnesser og agenter som kaller agenter
`hard_port`-kontroller på L2–L4 sitter i én harness av gangen. `fate guard` gir hver harness de samme reglene, men bare der hooken faktisk er koblet: Claude Code, `agy` og GitHub Copilot CLI har hver sin wrapper i [`pool/hooks/`](../pool/hooks/README.md). Når en agent starter en annen agent, avgjør strategien hvilke porter som gjelder.

- **A. Subagent eller modellbytte i samme harness.**
  - Agenten arver forelderens hooks, så `hard_port`-kontrollene gjelder.
  - Den deler harness og verktøy med forelderen. Den gir derfor svakere uavhengighet på L5.
- **B. Isolert headless CLI i en annen harness** (`claude -p`, `agy -p`, `copilot -p`).
  - Den har en annen leverandør og harness, og ingen delt samtalehistorikk. Dette er gullstandarden for skrivebeskyttet revisjon på L5.
  - Den kjører under sine egne hooks, ikke under kallerens. Mangler den kalte harnessen egne `hard_port`-kontroller, er den en bakdør forbi L4.
- **C. Flere paneler styrt av fate-eier**, for eksempel i Rex.
  - fate-eier sitter mellom harnessene og er porten på L2 for alt skrivende arbeid.

**Grunnregel:** én harness uten egne porter i repoet etterlater et hull i den harnessen, og det samme gjør et stille matcher-hull. Eksempel: GitHub Copilot CLI kjører også hookene i `.claude/settings.json`, men med sine egne argumentfelt, så de virker ikke som port der. `fate scan` viser derfor håndhevingen per harness (`data.harnesses`), skilt fra den samlede håndhevingen per `layer` (`data.layers`).

## Hvordan `fate scan` regner samlet håndheving (ADR-005)
Hvert bevis i `fate scan` har et eksplisitt dekningsfelt (`coverage` i `ScanModel.swift`):
- `all_actors`: dekker alle aktører og skriveveier (for eksempel `AGENTS.md`, `docs/begreper.md`, `plan/`, testkataloger og CI-workflow i `.github/workflows/`).
- `harness`: dekker én bestemt harness og én mekanisme (`file_tools` for filverktøy-hooks, eller `skill_invocation` for Claude Code-skills med `disable-model-invocation: true`).
- `git_hook`: dekker én lokal git-hook (`commit` for `pre-commit` eller `merge_commit` for `pre-merge-commit`).

Regelen i `Scanner.layerEnforcement` er: et `layer` er `mangler` når det ikke har bevis, og blir `hard_port` bare når det finnes minst ett bevis med både `hard_port` og dekning `all_actors`. Ellers blir `layer`-et `myk_regel`.

Filverktøy-portene i Claude Code (`Edit`, `Write`, `MultiEdit`, `NotebookEdit`), `agy` (`edit_file`, `write_file`) og GitHub Copilot CLI (`create`, `edit`, `apply_patch`) gir `hard_port` på sin egen rad i `data.harnesses`, fordi de er en `hard_port` for harnessens egne filverktøy. Siden dekningen er `harness` (`file_tools`) og ikke `all_actors`, løfter de ikke L2–L4 samlet til `hard_port` alene.

| Kilde i `data.harnesses` | `layer` | Dekning i `fate scan` | Håndheving på raden |
| :--- | :--- | :--- | :--- |
| Claude Code (`fate-guard-claude.sh`) | L2–L4 | `harness` (`file_tools`, samt `skill_invocation` for human-only skills) | `hard_port` når filverktøy-matcherne og foreløpig `PostToolUse` på `Bash` er gyldig koblet |
| `agy` (`fate-guard-agy.sh`) | L2–L4 | `harness` (`file_tools`) | `hard_port` når `edit_file` og `write_file` er gyldig koblet |
| GitHub Copilot CLI (`fate-guard-copilot.sh`) | L2–L4 | `harness` (`file_tools`) | `hard_port` når `create`, `edit` og `apply_patch` er gyldig koblet |
| fate-gulvet (`pre-commit`, `pre-merge-commit`) | L2–L4 | `git_hook` (`commit` på L3–L4, `merge_commit` med `fate gate` på L2–L4) | `myk_regel` (`--no-verify` overstyrer og fate-isolasjon kan ikke kontrolleres statisk) |

*Merknad om Claude Code:* Frem til FOM-18 sjekker `Scanner.swift` fortsatt at `fate-guard-claude.sh` også har `PostToolUse` på `Bash`; manglende filverktøy-matcher eller manglende `PostToolUse` for `Bash` der gir `matcher_incomplete` og `myk_regel` på Claude Code-raden. `agy` og Copilot CLI krever bare filverktøy-matchere.

## Midlertidig skallvakt i Claude Code (fjernes i FOM-18)
Frem til FOM-18 kjører skallvakten fra FOM-12 fortsatt i **Claude Code**, der `Bash` dekkes med to koblinger på samme wrapper (`fate-guard-claude.sh`):
- **`PreToolUse` på `Bash`:** En fail-closed hvitliste av lesende eller ufarlige kommandoer (`ShellAllowlist.swift`, uten `swift test` fordi den kjører vilkårlig kode) slipper gjennom uten `executable` node. Alt annet krever en `executable` node før det får kjøre. En rask forhåndssjekk i `PreToolUse` blokkerer åpenbare brudd på kommandoteksten (`plan/`, maskinstier, `--no-verify`, hook-oppsett), men denne tekstsjekken er eksplisitt en **heuristikk**, ikke hovedvernet (`cd plan`, variabler og eksisterende skript går forbi den).
- **`PostToolUse` på `Bash` (etterkontroll, hovedvernet):** `PreToolUse` tar et fullt øyeblikksbilde av `plan/*.md` og SHA-256-sjekksummer for resten av arbeidstreet (utenfor git-sporing). I `PostToolUse` sammenlignes faktisk tilstand på disk:
  - Brudd i **`plan/*.md`** (endret `approved`, ny node uten `approved: false`, slettet plan-fil, I1-brudd eller maskinsti) **rulles tilbake** til øyeblikksbildet og rapporteres som blokkerende feil.
  - Brudd i **resten av arbeidstreet** (`no-machine-paths` eller endring uten `executable` node) **nektes og rapporteres**, men **rulles ikke tilbake**.

**Kjente grenser for skallvakten:**
- **Parallelle skallkall og bakgrunnsprosesser:** Flere samtidige `Bash`-kall eller bakgrunnsprosesser kan endre filer i arbeidstreet samtidig og blande seg inn i sjekksum-differansen i `PostToolUse`. Derfor rulles aldri filer utenfor `plan/*.md` tilbake.
- **Øyeblikksbilde i `.git/fate-guard/`:** Øyeblikksbildet ligger i `.git/fate-guard/` og kan i prinsippet endres mellom `PreToolUse` og `PostToolUse`.

## Lokal isolasjon og git-grensen (ADR-005)
Invariantene i hovedrepoet håndheves lokalt ved git-grensen med `fate gate` og `fate merge --from` kombinert med fate-isolasjon:
- **fate-isolasjon er forutsetningen for `hard_port` ved git-grensen:** Agentprosessen skal fysisk ikke kunne skrive til hovedrepoet eller hovedrepoets `.git/`. Den arbeider i sin egen klone med skrivebeskyttet lesetilgang til hovedgrenen for `fetch` og `rebase`, og leverer bare commits ut. Foreløpig mekanisme er T2 med Tart (macOS-VM); se [`pool/isolation/tart/README.md`](../pool/isolation/tart/README.md).
- **`git worktree` og uisolerte kloner er bare bekvemmelighet:** En worktree deler `.git/` med hovedrepoet, og en lokal klone uten fate-isolasjon har fortsatt skrivetilgang til hovedrepoet. Ingen av dem er isolasjon. Når `.git` er en fil (worktree), leser ikke `GitFloor.scan` utenfor repo-roten og gir i stedet en merknad.
- **Statisk `fate scan` rapporterer `myk_regel`:** Skanneren leser bare filer i repoet og kan ikke kontrollere fate-isolasjon ved kjøring. Kontroller som hviler på isolasjon eller lokale git-hooks, rapporteres derfor som `myk_regel` på L2–L4, aldri `hard_port`.

**Kjente grenser utenfor `fate gate` og filverktøy-portene:**
- **Hooks lastes ved øktstart:** En endret hook-konfigurasjon gjelder først i neste økt.
- **Verktøy utenfor filverktøy-matcherne:** Skallkall, bakgrunnsprosesser, `run_workflow` i `agy` og skrivende MCP-verktøy dekkes ikke av filverktøy-portene; det er fate-isolasjonen og `fate gate` som stopper regelbrudd før de når hovedgrenen.
- **Filer utenfor repo-roten:** Slippes gjennom i filverktøy-portene i dag (egen node: FOM-14).
- **Harness- og git-grenser:** Tidsavbrudd i Copilot CLI feiler åpent, Copilot-hooks krever klarert mappe, `git commit --no-verify` og `git merge --no-verify` overstyrer git-hooks, `git merge --ff-only` kjører ikke `pre-merge-commit` (bruk `fate merge`), og et globalt `core.hooksPath` overstyrer `.git/hooks`.

## Videre lesning
- Kildegrunnlag, situasjonsmatrise og de seks miljøene står i [`research/`](./research/).
