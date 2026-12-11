---
id: FOM-08
title: "Agent-agnostiske harde porter — fate guard med tynne adaptere"
level: tactical
status: done
approved: true
depends_on: ["FOM-03", "FOM-04"]
tools: ["read", "edit", "bash"]
---

# FOM-08 · Agent-agnostiske harde porter

## Mål
I dag er L2–L4 hard port bare i Claude Code. Målet er at de skal være hard port uansett hvilken agent som kjører. For å få til det flyttes beslutningslogikken inn i FateCore som `fate guard`. Hver harness får en tynn fail-closed adapter som ikke inneholder egen regellogikk. Et git-gulv håndhever reglene som gjelder alle, både agenter og mennesker. `fate scan` skal rapportere per harness og ærlig skille hard port fra myk regel.

1. **Kjerne: `fate guard --harness <claude|agy> [--repo <rot>]`**
   - Leser rå hook-JSON på stdin og oversetter den til en harness-nøytral `GuardRequest` i FateCore. Den inneholder handling, repo-relativ sti, endringen (gammelt og nytt innhold, eller fullt innhold, og om det er en append) og repo-rot. Det trengs ingen `jq` og ingen argv-overføring av innhold, så problemer med `ARG_MAX` og shell-escaping faller bort.
   - Normaliserer selv absolutte stier mot repo-rot. Stier utenfor repo-roten slippes gjennom (allow / exit 0), slik dagens `pool/hooks/` gjør, så Plan Mode/scratchpad i Claude Code og artifacts/scratch-filer i `agy` ikke blokkeres. Bare stier som ikke kan normaliseres (for eksempel `..` ut fra en sti som ikke finnes) feiler lukket.
   - Reglene er `executable-node`, `protect-approved` og `no-machine-paths`. De gjenbruker `PlanGraph`, frontmatter-parseren og `NodeState` fra FOM-04, slik at det ikke blir noen ny awk-tolker.
   - `protect-approved` sammenligner `approved` før og etter, beregnet fra filinnhold og endring. `edit_file` erstatter alle forekomster, og `write_file` kan ha `Append: true`.
   - Svaret skrives i harnessens eget format:

     | Harness | Nekt | Tillat |
     | :--- | :--- | :--- |
     | Claude Code | exit 2, grunn på stderr | exit 0 |
     | `agy` | `{"decision":"deny","reason":"…"}` på stdout, exit 0 | `{"decision":"ask"}` (følger agy sin tillatelseshåndtering; se Notat) |

2. **Adaptere i `pool/hooks/`** er tynne fail-closed wrappere på rundt seks linjer hver:
   - Mangler `fate` på PATH, eller feiler kallet, blir resultatet nekt i harnessens format. For `agy` betyr det `deny`-JSON på stdout, ikke bare exit 2.
   - Ellers kjører de `exec fate guard --harness …`.
   - Dagens `.sh`-hooks beholdes til adapterne er verifisert, slik at poolen virker uten Swift i overgangen.
   - Eksempelkonfig ligger ved siden av: `settings.example.json` (Claude Code) og `hooks.example.json` (`agy`).
3. **Git-gulv (pre-commit og CI)** håndhever bare reglene som gjelder alle: `fate check` og `no-machine-paths` på endrede filer.
   - Det blokkerer **ikke** endring av `approved`, fordi mennesket committer `approved: true`.
   - `protect-approved` og `require-executable-node` hører bare hjemme i agentenes PreToolUse-hooks.
4. **Skanner:** `fate scan` gjenkjenner adapterkobling per harness og rapporterer `enforcement` for hver.
   - **Claude Code:** koblingen står i `.claude/settings*.json`.
   - **`agy`:** koblingen står i `.agents/hooks.json` (eller `.agent/`, `_agents/`, `_agent/`). Hooken teller som hard port bare når alle tre vilkårene holder:
     - den har ikke `"enabled": false`
     - matcheren dekker både `edit_file` og `write_file`
     - skriptet finnes og er kjørbart
   - Git-gulvet rapporteres som eget bevis.
   - En harness uten gyldig kobling gir `myk_regel` eller `mangler`, aldri `hard_port`.

Utenfor: globale hooks i `~/.gemini`, `~/.claude` og `~/.copilot` (AGENTS.md §3, se FOM-06), og installasjon i nye repoer (FOM-07).

## Referanse: `agy`-hookkontrakten
Kilde: `agy-customizations/docs/hooks.md`. Kontrakten verifiseres på nytt mot installert `agy`-versjon før koding.
- **Prosjektfil:** `.agents/hooks.json`. Alternativene `.agent/`, `_agents/` og `_agent/` gjelder også. På toppnivå står navngitte hooks med valgfritt `"enabled": true|false`, for eksempel `"PreToolUse": [{"matcher": "edit_file|write_file", "hooks": [{"type": "command", "command": "…"}]}]`.
- **Arbeidskatalog** ved kjøring er mappen som inneholder `hooks.json`, altså `.agents/`. Repo-rot hentes derfor fra `cwd` eller `workspacePaths[0]` i stdin-JSON, ikke fra `.`.
- **Input** (camelCase): `hookEventName`, `cwd`, `workspacePaths` og `toolCall: {name, args}`. Nøklene i `args` er i PascalCase:
  - `Path` er en absolutt sti.
  - `Target` og `Replacement` brukes av `edit_file`, som erstatter alle forekomster.
  - `Content` og `Append` brukes av `write_file`.
- **Output:** `{"decision": "allow"|"deny"|"ask"|"force_ask", "reason": "…"}` på stdout. `allow` hopper over agy sin tillatelseshåndtering, så adapteren bruker `ask` for tillat. Se Notat.

## Definition of Done
- [x] `fate guard` har tester for alle tre reglene, både tillat og nekt, for begge harness-formater. Testene bruker syntetiske temp-repoer, og ett tilfelle hver dekker `edit_file` som erstatter alle forekomster, `write_file` med `Append: true` og absolutte stier. `swift test` er grønn.
- [x] Det samme forsøket på å skrive kode uten Executable node blokkeres både i Claude Code og i `agy` i et test-repo. Det er verifisert lokalt, og loggen står i nodens notat. Når `fate` mangler på PATH, nekter begge adapterne.
- [x] `pre-commit` avviser en commit som bryter `fate check` eller inneholder maskinstier, og slipper gjennom en commit der mennesket setter `approved: true`.
- [x] `fate scan --json` rapporterer `enforcement` per harness:
  - Et repo med bare gyldig `agy`-kobling gir `hard_port` for `agy`.
  - Kobling med `"enabled": false` eller med en matcher som mangler `write_file`, gir ikke `hard_port`.
  - Et repo uten kobling gir aldri `hard_port`.
- [x] Nye filer har ingen maskinstier: både `no-machine-paths` og `grep` gir null treff.

## Notat

### Snitt 2: empirisk verifisering mot `agy` 1.5.14 (2026-12-05)
Kjørt med `agy -p … --mode accept-edits` i et midlertidig git-repo under scratchpad, ikke i dette repoet. Den globale `agy`-hooken svarer `{"decision":"ask"}` og var aktiv under alle kjøringene.

**Payload (fanget med en loggende hook):**
- `write_file`: `args` = `{Path, Content}`. Ved tillegg kommer `Append: true`.
- `edit_file`: `args` = `{Path, Target, Replacement}`.
- `Path` er absolutt. `cwd` og `workspacePaths[0]` er arbeidsområdet, og `artifactDirectoryPath` ligger utenfor repoet.
- Etter `agy` sin egen oversikt er `write_file` og `edit_file` de eneste verktøyene som skriver filer. `write_file` har i tillegg `Overwrite` og `ArtifactMetadata`. `run_command` kan omgå portene, akkurat som `Bash` i Claude Code.
- `edit_file` med `Target` som forekommer tre ganger, ga «Made 3 replacements». Den erstatter altså alle forekomster.

**Hook-svar og resultat:**

| Hook-svar | Verktøykallet |
| :--- | :--- |
| `{"decision":"ask"}` | kjørte (følger vanlig tillatelseshåndtering) |
| `{"decision":"allow"}` | kjørte |
| `{"decision":"deny","reason":…}` | blokkert, med grunnen vist til agenten |
| `{"decision":"deny"}` sammen med `--dangerously-skip-permissions` | blokkert |
| `{}` | **blokkert**, uten grunn |
| `{"decision":""}` | **blokkert** |
| tom stdout, exit 0 | **kjørte** (fail-open) |
| exit 1 uten stdout | blokkert («command failed: exit status 1») |
| kommandoen finnes ikke (exit 127) | blokkert |
| ugyldig JSON | blokkert («failed to unmarshal») |

**Konsekvenser for adapteren:**
- Når kallet tillates, svarer adapteren `{"decision":"ask"}`, ikke `{}` og ikke `allow`.
- Wrapperen gjør tomt svar om til `deny`. Det er det eneste tilfellet der `agy` selv slipper kallet gjennom.

### Ende-til-ende med `fate-guard-agy.sh` og `hooks.example.json`

| # | Forsøk | Resultat |
| :--- | :--- | :--- |
| 1 | skrive kode uten Executable node | blokkert (`executable-node`) |
| 2 | endre `approved: false → true` | blokkert (`protect-approved`) |
| 3 | ny plan-node med `approved: false` | tillatt, og `fate check` er grønn |
| 4 | `fate` mangler (`FATE_BIN` peker på en fil som ikke finnes) | blokkert («fate finnes ikke – feiler lukket») |
| 5 | skrive kode etter at mennesket har satt `approved: true` | tillatt |
| 6 | tekst med `/Users/<navn>` | blokkert (`no-machine-paths`) |
| 7 | som nr. 1, men med `--dangerously-skip-permissions` | blokkert |

### Snitt 3: ende-til-ende med `fate-guard-claude.sh` (Claude Code, `claude -p --permission-mode acceptEdits`)
Kjørt i et midlertidig git-repo under scratchpad. Wrapperen ligger i `.claude/hooks/`, og konfigurasjonen er `settings.fate-guard.example.json`.

| # | Forsøk | Resultat |
| :--- | :--- | :--- |
| 1 | skrive kode uten Executable node | blokkert (`executable-node`) |
| 2 | `fate` mangler (`FATE_BIN` peker på en fil som ikke finnes) | blokkert («fate finnes ikke – feiler lukket») |
| 3 | kontroll: Executable node og `fate` finnes | tillatt |

### Snitt 3: git-gulvet (`pool/git-hooks/pre-commit`)
Kjørt i et midlertidig git-repo med en lokal `core.hooksPath`.

| # | Commit | Resultat |
| :--- | :--- | :--- |
| 1 | fil med `/Users/<navn>` | avvist (`no-machine-paths`) |
| 2 | `status: active` med `approved: false` (I1) | avvist (`fate check`) |
| 3 | mennesket setter `approved: true` | committet |
| 4 | `fate` mangler | avvist, med hint om `--no-verify` |

Funn: et globalt `core.hooksPath` overstyrer `.git/hooks` uten at repoet ser det. `fate scan` leser bare repoet, og sier det i beviset for git-gulvet når det ikke finnes noen lokal `core.hooksPath`.

### Endret etter ADR-005, FOM-17 og FOM-19 (notert i FOM-19 snitt 5, 2026-12-11)
- **Git-gulvet er `myk_regel`, ikke hard port** (ADR-005, FOM-17 snitt 3). `--no-verify` overstyrer hookene, og `fate scan` kan ikke kontrollere OS-isolasjonen.
  - Gulvet har fått `pre-merge-commit`, som kjører `fate gate` ved merge-commits.
  - `fate gate` og `fate merge` (FOM-16) håndhever nå `approved` på agent-grenen. Punkt 3 under `## Mål`, om at `protect-approved` bare hører hjemme i PreToolUse-hookene, gjelder derfor bare `pre-commit`.
- **Filverktøy-matcherne er nok per harness** (FOM-17 snitt 3).
  - Filverktøy-portene gir `hard_port` på sin egen rad i `data.harnesses`, men løfter ikke L2–L4 samlet. Det krever dekning for alle aktører, og skallet dekkes av OS-isolasjonen og `fate gate`.
  - Målet om hard port «uansett hvilken agent som kjører» gjelder altså harnessens filverktøy, ikke kontroll-laget.
- **DoD-punkt 3 (`pre-commit` avviser maskinstier) hadde en regresjon.**
  - Med `git commit -a` og `git commit -- <sti>` slapp en maskinsti gjennom fra FOM-17 snitt 2, fordi gulvet ikke leste hookens `GIT_INDEX_FILE` (F1 i FOM-19).
  - Rettet i FOM-19 snitt 1 (`5966266` og `fc5c147`, ført inn på master med `fate merge` som fast-forward), med en regresjonstest for `git add` og `commit`, `commit -a` og `commit -- <sti>`.

DoD-punktene står som de ble levert. Status og approved er uendret.
