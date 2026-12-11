# Hooks (fail-closed)

Tre `PreToolUse`-hooks for Claude Code som gjør utvalgte regler om til **harde porter** (se kontroll-lag L2–L4 i fate-of-man).

## Semantikk
| Exit-kode | Betydning |
| :--- | :--- |
| `0` | Verktøykallet tillates. |
| `2` | Verktøykallet blokkeres. Årsaken står på stderr og går tilbake til modellen. |
| alt annet | **Forekommer ikke.** Claude Code tolker andre koder som ikke-blokkerende. Derfor har hvert skript `set -Eeuo pipefail` og en `ERR`-trap som gjør enhver uventet feil om til exit 2. |

Hookene feiler lukket også i disse tilfellene:
- `jq` eller `git` mangler.
- JSON-en på stdin er ugyldig.
- `file_path` mangler.
- Filen ligger ikke i et git-repo.
- `plan/` kan ikke tolkes.

**Stier:** Repo-roten og filstien gjøres om til fysiske stier med `pwd -P`. For filer som ikke finnes ennå, brukes nærmeste eksisterende foreldrekatalog. Dermed blir en fil som er oppgitt via en symlenke, for eksempel `/tmp` mot `/private/tmp` på macOS, ikke feilaktig regnet som å ligge utenfor repoet. Bare filer **inne i** repoet vurderes. Skriving utenfor, for eksempel til harness-filer, tillates.

## Hookene
| Skript | Blokkerer når | Kontroll-lag |
| :--- | :--- | :--- |
| `require-executable-node.sh` | skriving i repoet utenfor `plan/*.md`, og ingen node i `plan/` er Executable, eller `plan/` mangler eller ikke kan tolkes | L2/L3 |
| `protect-approved.sh` | skriving til `plan/*.md` der innholdet *etter* endringen har en ny verdi for `approved`, er en ny node med `approved: true`, eller bryter I1 (`active`/`done` uten `approved: true`). En ny node må ha nøyaktig `approved: false` (hvitliste), og verdier sammenlignes uten omkringliggende whitespace | L2 |
| `no-machine-paths.sh` | ny tekst i repoet inneholder en personlig hjemmekatalog-sti (`/Users/<navn>`, `/home/<navn>`, `C:\Users\<navn>`) | L4 |

`lib/executable.sh <plan-katalog>` skriver ut Executable noder og brukes av `require-executable-node.sh`. Den tolker bare det smale formatet skjemaet tillater, og gir exit 2 ved alt annet. Den er ikke en validator: sykler og brudd på G4/G5 oppdages ikke. Det håndteres av `fate check` (FOM-04), som skal erstatte den.

## Samspill: ingen deadlock
`require-executable-node.sh` slipper **alltid** gjennom skriving til `plan/*.md`. Ellers kunne agenten aldri skrive en plan for mennesket å godkjenne når ingen node er Executable.

Vernet av `plan/` ligger i stedet i `protect-approved.sh`:
- Agenten kan opprette og redigere noder, men bare med `approved: false`.
- Agenten kan aldri endre `approved`.
- Agenten kan aldri sette `active` eller `done` uten godkjenning (I1).

Resultatet:
- Planlegging er alltid mulig.
- Utførelse krever menneske-godkjenning.
- Godkjenning kan bare gis av mennesket.

## Oppsett (Claude Code)
1. Kopier skriptene med `lib/` til `.claude/hooks/` i målrepoet. Bare `lett` kopierer en av dem (`no-machine-paths.sh`); `solo-ux` og `fler-agent` bruker wrapperne. Gjør dem kjørbare med `chmod +x`.
2. Flett [`settings.example.json`](./settings.example.json) inn i `.claude/settings.json`. (Skillen `install-guards` kobler wrapperne under, ikke `.sh`-hookene.)
3. Krav: `bash`, `jq` og `git` i `PATH`.

## `fate guard` (FOM-08): samme regler, uavhengig av harness
Reglene over finnes også i FateCore som `fate guard --harness <navn>`. Kommandoen leser rå hook-JSON på stdin og svarer i harnessens eget format. Wrapperne i denne katalogen er tynne og har ingen regellogikk.

| Wrapper | Harness | Konfig |
| :--- | :--- | :--- |
| `fate-guard-claude.sh` | Claude Code | [`settings.fate-guard.example.json`](./settings.fate-guard.example.json) |
| `fate-guard-agy.sh` | `agy` | [`hooks.example.json`](./hooks.example.json) i `.agents/`. Wrapperen kopieres til `.agents/hooks/`, og kommandoen er relativ til `.agents/` |
| `fate-guard-copilot.sh` | GitHub Copilot CLI | [`copilot-hooks.example.json`](./copilot-hooks.example.json) i `.github/hooks/`. Wrapperen kopieres til samme katalog, og kommandoen bruker `$COPILOT_HOOK_DIR` |

- **Fail-closed i Claude Code:** mangler `fate` (`FATE_BIN`, ellers `fate` i `PATH`), eller avslutter den med noe annet enn 0 eller 2, blokkerer wrapperen med exit 2.
  - **Matcher:** `settings.fate-guard.example.json` kobler `fate-guard-claude.sh` på `PreToolUse` med `Edit|Write|MultiEdit|NotebookEdit`. `Bash` er ikke dekket.
- **Fail-closed i `agy`:** wrapperen svarer alltid med JSON og exit 0. Ved feil svarer den `{"decision":"deny",…}`.
  - **Tillat:** `{"decision":"ask"}`, slik at `agy` sin egen tillatelseshåndtering gjelder. `allow` ville hoppet over den.
  - **Tomt svar** ville sluppet kallet gjennom i `agy`, så wrapperen gjør det om til `deny`.
  - **Matcher:** `edit_file|write_file` er de to filverktøyene `agy` har. `run_command` er ikke dekket.
  - Se `## Notat` i FOM-08 for den empiriske verifiseringen.
- **Fail-closed i Copilot CLI:** wrapperen svarer alltid med JSON og exit 0. Alt som ikke er et svar fra `fate guard` (som begynner med `{"permissionDecision`), blir `{"permissionDecision":"deny",…}`.
  - **Tillat:** et svar med bare `permissionDecisionReason`, slik at Copilot sin egen tillatelseshåndtering gjelder. `allow` ville hoppet over den, også `--deny-tool`. `ask` nekter i `-p`-modus.
  - **Copilot slipper kallet gjennom** ved `{}`, tom stdout, ugyldig JSON og **tidsavbrudd**. Wrapperen fanger de tre første. Tidsavbrudd kan den ikke fange, så `timeoutSec` må ha god margin.
  - **Matcher:** `create|edit|apply_patch`. Claude-modeller bruker `create`/`edit`, og GPT-modeller bruker `apply_patch`, som kan endre flere filer i ett kall. Da må alle filene tillates. `bash` er ikke dekket.
  - **Klarert mappe:** repo-hooks kjører bare når mappen er klarert (trusted). `disableAllHooks` i `.github/copilot/settings.json` slår dem av.
  - **`.claude/settings.json` kjører også under Copilot**, men med andre verktøydata. Verktøynavnene oversettes til `Write`/`Edit`, men feltene er Copilot sine (`path`, `old_str`), og for `apply_patch` er `tool_input` en streng. `fate-guard-claude.sh` nekter da alle filskrivinger. Det er fail-closed, men ingen fungerende port: bruk `fate-guard-copilot.sh` i `.github/hooks/`.
  - Se `## Notat` i FOM-09 for den empiriske verifiseringen.
- **Krav:** `fate` i `PATH`, eller `FATE_BIN`. Verken `jq` eller `git` trengs.
- **Én forskjell fra `.sh`-hookene:** frontmatter i `plan/*.md` som ikke kan tolkes etter endringen, blokkeres, fordi `approved` da ikke kan verifiseres.

Profilene `solo-ux` og `fler-agent` installerer wrapperne (`fate init`). `.sh`-hookene er reserve for repoer uten `fate`, og `lett` bruker bare `no-machine-paths.sh`.

### Git-gulv (alle, også mennesker)
- **`pool/git-hooks/pre-commit`** kjører `fate check plan` og `fate guard --git staged`, samt `fate gate` når `MERGE_HEAD` finnes (konfliktmerge eller `--no-commit`). Ved vanlige commits brukes bare regler som gjelder alle (`no-machine-paths`), slik at mennesket kan committe `approved: true`. Mangler `fate`, stoppes commiten, og `--no-verify` overstyrer bevisst.
- **`pool/git-hooks/pre-merge-commit`** kjører `fate gate` ved merge-commits (`git merge --no-ff`). For `--ff-only` er `fate merge` veien inn.
- **Oppsett:** `fate init` kopierer git-hookene til `.githooks/` og setter lokal `core.hooksPath` til `.githooks` når den ikke er satt fra før (lokal config går foran global). For hånd: kopier filene til `.git/hooks/` og gjør dem kjørbare, eller bruk `git config --local core.hooksPath <katalog>`. Et globalt `core.hooksPath` overstyrer `.git/hooks`.
- **`pool/ci/fate.yml`** er en CI-mal med `fate check` og `fate guard --git tracked`. Den bygger `fate` fra repo-variabelen `FATE_REPO`.

## Oppgradering fra før FOM-18
Repoer som ble satt opp med `solo-ux` eller `fler-agent` før FOM-18, har en eldre Claude Code-kobling: `Bash` i `PreToolUse`-matcheren og en `PostToolUse`-oppføring på `Bash`, begge til `fate-guard-claude.sh`. Med dagens `fate` nekter vakten da alle `Bash`-kall, og meldingen sier at koblingen er fra før FOM-18. `fate scan` gir funnet `legacy_wiring` på Claude Code-raden og avslutter med feil.

Slik retter du det i `.claude/settings.json` (og `.claude/settings.local.json` hvis den kobler wrapperen):
1. Fjern `Bash` fra `PreToolUse`-matcheren, så den er `Edit|Write|MultiEdit|NotebookEdit`.
2. Fjern `PostToolUse`-oppføringen som peker til `fate-guard-claude.sh`.
3. Kjør `fate scan` og sjekk at `legacy_wiring` er borte.

Fasiten er [`settings.fate-guard.example.json`](./settings.fate-guard.example.json). Endringen må gjøres av mennesket, fordi agenten ikke kan kjøre `Bash` før den er gjort.

## Rollen til filverktøy-portene (ADR-005)
Filverktøy-portene (`PreToolUse`/`preToolUse` med `fate guard`) er fortsatt en **hard port** for harnessens egne filverktøy og stopper regelbrudd tidlig mens agenten arbeider. Invariantene i hovedrepoet hviler likevel ikke på disse portene alene, men på lokal OS-isolasjon (egen klone uten skrivetilgang til hovedrepoet) og grensekontrollen `fate gate` / `fate merge` ved git-grensen.

## Grenser
- **Dekning per harness:** Filverktøy-portene i Claude Code, `agy` og Copilot CLI dekker bare harnessens egne filverktøy. Skallkommandoer og andre skriveveier stoppes i stedet av OS-isolasjonen og `fate gate` ved git-grensen.
- **Endret hook-oppsett:** I Claude Code slo en endret `.claude/settings.json` inn i den pågående økten (observert i FOM-18 snitt 1). For `agy` og Copilot CLI er det ikke kontrollert, så regn med at en endring kan kreve en ny økt.
- **Andre verktøy og filer utenfor repoet:** Verktøy utenfor filverktøy-matcherne (for eksempel `run_workflow` eller skrivende MCP-verktøy) og filer utenfor repo-roten dekkes ikke her.
- **Grov sjekk i `executable-node`:** Den sjekker at *en eller annen* node er Executable, ikke at endringen hører til den noden.
- **`.sh`-hookene er bare verifisert i Claude Code.** For `agy`, bruk `fate-guard-agy.sh`. For Copilot CLI, bruk `fate-guard-copilot.sh`.
