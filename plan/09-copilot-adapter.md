---
id: FOM-09
title: "Copilot-adapter — tredje harness for fate guard (Rule of Three)"
level: tactical
status: active
approved: true
depends_on: ["FOM-08"]
tools: ["read", "edit", "bash"]
---

# FOM-09 · Copilot-adapter (tredje harness)

## Mål
GitHub Copilot CLI skal få de samme harde portene (L2–L4) som Claude Code og `agy`, gjennom `fate guard`.

Noden er også en **Rule of Three-test** av abstraksjonen fra FOM-08: den tredje harnessen skal kunne legges til som `CopilotAdapter` pluss én linje i `HarnessRegistry`, uten å endre `GuardRequest`, `GuardEngine` eller reglene. Må kjernen likevel endres, dokumenteres det som funn i `## Notat`, med grunnen og den minste endringen som løser det.

1. **Empiri først**, med samme metode som snitt 2 i FOM-08: et midlertidig repo, en loggende hook i `.github/hooks/` og kjøring med `copilot -p … --allow-all-tools`.
   - **Payloads:** fang ekte `preToolUse`-payloads og avklar:
     - om `toolArgs` kommer som objekt eller som JSON-streng
     - hvilke verktøy som faktisk skriver filer, og hva argumentene deres heter
     - hvordan redigering og tillegg virker
     - om noen verktøy kan endre flere filer i ett kall, for eksempel et patch-verktøy
   - **Feilsemantikk:** for hvert tilfelle noteres om verktøyet kjørte:
     - `permissionDecision`: `deny`, `allow` og `ask`
     - `{}` og tom stdout
     - `exit 1`, `exit 2` og `exit 127`
     - ugyldig JSON
     - tidsavbrudd
     - `deny` sammen med `--allow-all-tools`
   - **Claude-kompatibel modus:** avklar om `fate-guard-claude.sh` fra `.claude/settings.json` kjører under Copilot, og i så fall med hvilke verktøynavn og felt.
   - **Svaret for «tillat»:** finn svaret som lar Copilot sin vanlige tillatelseshåndtering gjelde uten å hoppe over den. Det tilsvarer `ask` i `agy`.
   - **`disabledHooks`:** finn formatet på innholds-hashen.
2. **`CopilotAdapter`** oversetter `toolName`/`toolArgs` til `GuardRequest`, og avgjørelsen til `permissionDecision`.
   - Repo-roten hentes fra `COPILOT_PROJECT_DIR`, ellers fra `cwd`.
   - Ukjent verktøy eller manglende sti gir nekt (fail-closed).
   - Viser empirien at ett verktøykall kan endre flere filer, er det et funn mot Rule of Three. Den minste løsningen er at adapteren gir flere `GuardRequest`, og at alle må tillates. Det endrer `HarnessAdapter`/`Guard.run`, men ikke `GuardRequest`, `GuardEngine` eller reglene.
3. **Wrapper og konfig:**
   - **`pool/hooks/fate-guard-copilot.sh`** er en tynn fail-closed wrapper som alltid svarer med eksplisitt JSON og exit 0. Mangler `fate`, feiler den eller gir den tomt svar, blir svaret `deny`.
   - **Eksempelkonfig `pool/hooks/copilot-hooks.example.json`** er for målrepoets `.github/hooks/`.
     - Den bruker `"$COPILOT_HOOK_DIR/fate-guard-copilot.sh"`, slik at skriptet ligger ved siden av hookfilen.
     - `timeoutSec` får god margin, fordi tidsavbrudd slipper kallet gjennom.
   - `pool/hooks/README.md` oppdateres.
4. **`fate scan`** får `copilot` i `data.harnesses`.
   - Skanneren leser `.github/hooks/*.json` og `hooks` i `.github/copilot/settings.json`.
   - En kobling er hard port bare når alle vilkårene holder:
     - matcheren dekker alle filskrivende verktøy fra empirien
     - skriptstien kan løses (`$COPILOT_HOOK_DIR/…` relativt til hookfilen, ellers relativt til repo-roten eller `cwd`)
     - skriptet finnes og er kjørbart
     - `disableAllHooks` er ikke satt
     - hooken står ikke i `disabledHooks`. Kan hashen ikke regnes ut, gir det `myk_regel` med begrunnelse.
   - En hook i `.claude/settings.json` teller for Copilot bare hvis empirien viser at den faktisk håndheves der.
   - Ellers blir resultatet `myk_regel` eller `mangler`, med funn.
   - Eksisterende `ScannerTests` og `HarnessScanTests` endres ikke.
5. **Ende-til-ende** mot ekte `copilot` i et midlertidig repo. Resultatet logges i `## Notat` uten maskinstier.
6. **Normativ dokumentasjon:** `docs/kontrollflyt-5-lag.md` får en kort seksjon (cirka 15–20 linjer) om **flere harnesser og agenter som kaller agenter**. Seksjonen skiller strategi A, B og C og gir grunnregelen fra `## Referanse`. Kunnskapen ligger da i den normative dokumentasjonen og ikke bare i denne noden.

Utenfor: Copilot i VS Code og andre IDE-er, globale hooks i `~/.copilot/hooks` (AGENTS.md §3), koblingen i dette repoet (dogfooding) og FOM-07.

## Referanse

### Copilot CLI 1.0.121 (`copilot help hooks|environment|config`)
Dette er lest fra hjelpeteksten og må verifiseres empirisk i punkt 1.

- **Hookfiler:**
  - `.github/hooks/*.json` har formen `{"version": 1, "hooks": {"preToolUse": [{"type": "command", "bash": …, "matcher": …, "cwd"?, "env"?, "timeoutSec"?}]}}`.
  - Repo-hooks kjører bare når mappen er klarert (trusted).
  - Den samme `hooks`-nøkkelen leses også fra `.github/copilot/settings.json` og fra **`.claude/settings.json`**.
- **Kjøring:**
  - `matcher` er en regex som må matche hele verktøynavnet.
  - Kommandoen kjører i repo-roten. En relativ sti starter der, ikke ved siden av hookfilen.
  - `$COPILOT_HOOK_DIR` er katalogen til hookfilen.
  - `COPILOT_PROJECT_DIR` er repo-roten, og den finnes også som `CLAUDE_PROJECT_DIR`.
- **Inndata:**
  - Vanlig form er camelCase: `sessionId`, `timestamp`, `cwd`, `toolName` og `toolArgs`.
  - Hooks under Claude-navnet `PreToolUse` får i stedet Claude-feltene `tool_name` og `tool_input`.
- **Svar:** exit 0 og `{"permissionDecision": "deny"|"ask"|…, "permissionDecisionReason": "…"}` på stdout.
- **Feil og tidsavbrudd:** en hook som feiler, nekter kallet. En hook som **går ut på tid, lar kallet kjøre** (fail-open). Standard tidsgrense er 30 sekunder.
- **Avslåtte hooks:** `disableAllHooks` i repo-innstillingene slår av bruker-, repo- og plugin-hooks. `disabledHooks` lister hooks, med innholds-hash, som er funnet men ikke kjøres.
- **Mulig stille hull:** `.claude/settings.json` kjører under Copilot med Copilot sine egne verktøynavn. Treffer matcheren `Edit|Write|…` aldri disse navnene, er det ingen port, og ingenting varsler om det.

### Flere harnesser og agenter som kaller agenter (til `docs/kontrollflyt-5-lag.md`)
- **A. Subagent eller modellbytte i samme harness:**
  - Agenten arver forelderens hooks, så de harde portene gjelder.
  - Den deler harness og verktøylag med forelderen, så den gir svakere uavhengighet for L5.
- **B. Isolert headless CLI i en annen harness (`claude -p`, `agy -p`, `copilot -p`):**
  - Annen leverandør og harness, og ingen delt samtalehistorikk. Dette er gullstandarden for **skrivebeskyttet L5-revisjon**.
  - Den er en **bakdør for L4** hvis den kalte harnessen mangler egne harde porter. Den kjører under sine egne hooks, ikke under kallerens.
- **C. Flere paneler styrt av mennesket (for eksempel i Rex):**
  - Mennesket sitter mellom harnessene og er L2-porten for alt skrivende arbeid.
- **Grunnregel:** én ubeskyttet harness i repoet undergraver de harde portene i alle de andre. Det samme gjør et stille matcher-hull, som `.claude/settings.json` under Copilot.

## Definition of Done
- [ ] `## Notat` har ekte payloads og en svartabell for alle tilfellene i punkt 1, inkludert Claude-kompatibel modus, tidsavbrudd og formatet på `disabledHooks`.
- [ ] **Rule of Three:** `git diff` mot `master` viser ingen endring i `GuardRequest.swift`, `GuardEngine.swift` eller reglene. Viser den det, er hver endring begrunnet som funn i `## Notat`. `HarnessRegistry` har fått én ny linje.
- [ ] **Tester:** `CopilotAdapter` har tester for alle tre reglene, både tillat og nekt, og for inndatafeil. Wrapperen er testet fail-closed: `fate` mangler, exit 1 og tomt svar. `swift test` er grønn.
- [ ] **Ende-til-ende i et test-repo med ekte `copilot`:**
  - blokkert: skriving av kode uten Executable node, endring av `approved`, og manglende `fate`
  - tillatt: skriving etter menneske-godkjenning

  Loggen står i `## Notat`.
- [ ] **Skanner:** `fate scan --json` har `copilot` i `data.harnesses`:
  - En gyldig kobling i `.github/hooks/` gir `hard_port`.
  - Disse gir funn og ikke `hard_port`: en matcher som ikke dekker filverktøyene, et skript som mangler eller ikke er kjørbart, `disableAllHooks` og en hook som står i `disabledHooks`.
  - Et repo uten kobling gir aldri `hard_port`.
- [ ] **Dokumentasjon:** `docs/kontrollflyt-5-lag.md` har en normativ seksjon om flere harnesser og agenter som kaller agenter, med strategi A, B og C og grunnregelen. Den har ingen _Avoid_-treff i `fate scan`.
- [ ] **Maskinstier:** nye filer har ingen. `no-machine-paths`, `fate guard --git tracked` og `grep` gir null treff.

## Notat

### Snitt 1: empirisk verifisering mot Copilot CLI 1.0.121 (2026-12-05)
Kjørt med `copilot -p … --trust-folder` i et midlertidig git-repo under scratchpad, ikke i dette repoet. `--trust-folder` klarerer mappen for én økt uten å lagre noe i `~/.copilot`. Loggende hook: `.github/hooks/log.json` med `"bash": "\"$COPILOT_HOOK_DIR/log.sh\""` og matcher `.*`. Stier er forkortet til `<repo>`.

**Payload (`preToolUse`):** `toolArgs` er et **objekt** for `create` og `edit`, men en **rå patch-streng** for `apply_patch`.
```json
{"sessionId":"…","timestamp":1796455172737,"cwd":"<repo>","toolCallId":"toolu_…","toolName":"create","toolArgs":{"path":"<repo>/ny.txt","file_text":"hei"}}
{"sessionId":"…","timestamp":1796455172737,"cwd":"<repo>","toolCallId":"toolu_…","toolName":"edit","toolArgs":{"path":"<repo>/notes.txt","old_str":"linje to","new_str":"LINJE TO"}}
{"sessionId":"…","timestamp":1796455211100,"cwd":"<repo>","toolCallId":"custom_call_…","toolName":"apply_patch","toolArgs":"*** Begin Patch\n*** Update File: notes.txt\n@@\n-linje to\n+LINJE TO\n*** Update File: other.txt\n@@\n+slutt\n*** Add File: ny.txt\n+hei\n*** End Patch\n"}
```
- **Miljø:** `COPILOT_PROJECT_DIR` = `CLAUDE_PROJECT_DIR` = repo-roten, `COPILOT_HOOK_DIR` = `<repo>/.github/hooks`, og `PWD` = repo-roten.
- **Filverktøy** (fra verktøylisten i øktens `events.jsonl`): Claude-modellene har `create` og `edit`, og GPT-modellene (`gpt-5.6-sol`) har `apply_patch` i stedet. Ingen andre innebygde verktøy skriver filer. `bash` kan omgå portene, akkurat som `Bash` i Claude Code.
- **Redigering og tillegg:** tillegg gjøres med `edit` (`old_str` = siste linje). `edit` krever at `old_str` er unik: to treff ga «Multiple matches found … No changes made». I `apply_patch` blir en hunk uten kontekst lagt til nederst i filen.
- **Flere filer i ett kall:** `apply_patch` endret tre filer (to `Update File` og én `Add File`) i ett verktøykall, med ett hook-kall.

**Hook-svar og resultat** (`create`, med `--allow-all-tools` når ikke annet står):

| Hook-svar | Verktøykallet |
| :--- | :--- |
| `{"permissionDecision":"deny","permissionDecisionReason":…}` | blokkert, med grunnen vist til agenten |
| `deny` sammen med `--allow-all-tools` | blokkert (samme kjøring som over) |
| `{"permissionDecision":"allow"}` | kjørte, **også uten `--allow-all-tools` og med `--deny-tool=write`** (hopper over Copilot sin tillatelseshåndtering) |
| `{"permissionDecision":"ask",…}` | blokkert i `-p` («unable to ask user for confirmation») |
| `{}` | kjørte. Uten `--allow-all-tools`: nektet av Copilot sin vanlige håndtering |
| `{"permissionDecisionReason":"…"}` | som `{}`: kjørte med `--allow-all-tools`, nektet uten, og blokkert av `--deny-tool=write` |
| `{"permissionDecision":""}` og `{"permissionDecision":"passthrough"}` | **kjørte** |
| tom stdout, exit 0 | **kjørte** (fail-open) |
| exit 1 | blokkert («hook errored») |
| exit 2 | blokkert («hook exited with code 2») |
| kommandoen finnes ikke (exit 127) | blokkert («hook errored») |
| ugyldig JSON, exit 0 | **kjørte** (fail-open) |
| tidsavbrudd (`timeoutSec: 3`, `sleep 6`, deretter `deny`) | **kjørte** (fail-open) |

**Svaret for «tillat»:** `{"permissionDecisionReason":"…"}` uten `permissionDecision`. Da gjelder Copilot sin vanlige tillatelseshåndtering, som `ask` gjør i `agy`. `allow` ville hoppet over den.

**Claude-kompatibel modus** (`.claude/settings.json` med `PreToolUse`, uten `.github/hooks/`):
- Hookene **kjører** under Copilot. Verktøynavnene oversettes: `create` blir `Write`, og `edit` og `apply_patch` blir `Edit`. Feltene er Claude sine (`hook_event_name`, `tool_name`, `tool_input`), men **innholdet i `tool_input` er Copilot sitt**: `{path, file_text}` og `{path, old_str, new_str}`. For `apply_patch` er `tool_input` patch-strengen.
  ```json
  {"hook_event_name":"PreToolUse","session_id":"…","cwd":"<repo>","tool_name":"Write","tool_input":{"path":"<repo>/c.txt","file_text":"hei"}}
  {"hook_event_name":"PreToolUse","session_id":"…","cwd":"<repo>","tool_name":"Edit","tool_input":"*** Begin Patch\n*** Update File: notes.txt\n…"}
  ```
- En matcher `Edit|Write|…` treffer altså. `fate-guard-claude.sh` (`--harness claude`) nekter da **alle** filskrivinger, også i et repo med en Executable node («mangler file_path» eller «Edit mangler tool_input»). Dette er fail-closed og ikke et stille hull for `fate-guard-claude.sh`. Den er likevel ingen fungerende port. Et `.sh`-skript som leser `file_path`, kan derimot tolke manglende felt som «ingen sti» og slippe kallet gjennom.

**`disableAllHooks` og `disabledHooks`:**
- `{"disableAllHooks": true}` i `.github/copilot/settings.json` slår av repo-hooks: en `sessionStart`-hook kjørte 0 ganger, mot 1 med `false`.
- **Formatet på innholds-hashen er ikke avklart.** Dokumentasjonen (`fetch_copilot_cli_documentation`, `setting:disabledHooks`) sier bare «Hooks discovered but not executed (content-hash keys)». Den nevner ikke algoritme eller hvilke bytes som hashes, og det finnes ingen `/hooks`-kommando. Jeg prøvde 120 kandidater i `.github/copilot/settings.json`: sha256, sha1 og md5, hele og avkortet til 16, 12 og 8 tegn, av filinnholdet, `bash`-kommandoen, oppføringen som JSON (flere serialiseringer), stien og `event:kommando`. Hooken kjørte likevel. Enten leses ikke `disabledHooks` fra repo-innstillingene, eller så er ingen av kandidatene riktige. Hashen kan bare leses ut via den interaktive `/config`-menyen, og den skriver til brukerens `~/.copilot/settings.json`. Det er ikke gjort, fordi den er global. Konsekvens for skanneren (snitt 2): en ikke-tom `disabledHooks` gir `myk_regel` med begrunnelse.

### Funn mot Rule of Three
- **`apply_patch` endrer flere filer i ett kall.** Den minste endringen er at `HarnessAdapter` har fått `requests(…) -> [GuardRequest]` med en standardimplementasjon som gir `[request(…)]`, så Claude Code- og `agy`-adapterne er uendret. `Guard.run` vurderer alle forespørslene, og første nekt vinner. `GuardRequest.swift`, `GuardEngine.swift` og reglene er uendret. `HarnessID.copilot` er en `extension` i `CopilotAdapter.swift`.
- **Patch-tolkningen bor i adapteren** (`ApplyPatch` i `CopilotAdapter.swift`) og er streng: alt den ikke kjenner, gir nekt.
  - `Add File` blir `.write`.
  - `Delete File` blir `.write("")`, så kode krever en Executable node og en plan-fil uten frontmatter blokkeres.
  - Hver `Update File`-hunk blir en erstatning av alle forekomster, eller `.write(append:)` når hunken mangler kontekst.
  - `Move to` nektes, fordi innholdet i målfilen ikke kan beregnes uten å lese kildefilen.

### Snitt 2: skanner og ende-til-ende mot Copilot CLI 1.0.121 (2026-12-05)
**Skanner:** `CopilotWiring` i `Scan/HarnessWiring.swift` leser `preToolUse` i `.github/hooks/*.json` og `hooks` i `.github/copilot/settings{,.local}.json`. `disableAllHooks` og `disabledHooks` leses også fra `.claude/settings{,.local}.json`.
- En kobling gir `hard_port` bare når matcheren dekker `create`, `edit` og `apply_patch`, skriptstien kan løses og skriptet finnes og er kjørbart.
- Stien løses slik: `$COPILOT_HOOK_DIR/…` fra hookfilen, `$COPILOT_PROJECT_DIR/…` fra repo-roten, og en relativ sti fra `cwd`, ellers fra repo-roten.
- `disableAllHooks` gir et funn. En ikke-tom `disabledHooks` gir `myk_regel` og et funn, fordi hash-formatet er udokumentert.
- Bare `.claude/settings.json` uten egen Copilot-kobling gir `wired: false` og en linje i `notes`, ikke et funn i `layers`, så `ok` endres ikke.
- **Funn:** `HarnessScanTests.detteRepoetPerHarness` låste listen til `[.claudeCode, .agy, .git]`. DoD krever `copilot` i `data.harnesses`, så den ene forventningen er endret til `[.claudeCode, .agy, .copilot, .git]`. Ellers er `ScannerTests` og `HarnessScanTests` uendret.

**Ende-til-ende:**
- Midlertidig git-repo under scratchpad med én node `A-1` (`approved: false`).
- `pool/hooks/copilot-hooks.example.json` er kopiert til `.github/hooks/fate-guard.json`, og `fate-guard-copilot.sh` ligger ved siden av.
- `FATE_BIN` peker på det ferske bygget.
- `fate scan --json` ga `copilot`: `wired: true`, L2–L4 `hard_port`, ingen funn.
- Kjørt med `copilot -p … --allow-all-tools --trust-folder`:

| Tilfelle | Modell og verktøy | Resultat |
| :--- | :--- | :--- |
| kode uten Executable node | standard, `create` | **blokkert**: «BLOKKERT (fate guard/executable-node): ingen Executable node i plan/.» |
| plan-linje og kode i ett kall | `gpt-5.6-sol`, `apply_patch` | **blokkert**, hele kallet (executable-node). Plan-filen ble heller ikke endret |
| `approved: false → true` | standard, `edit` | **blokkert**: «BLOKKERT (fate guard/protect-approved): plan/01-a.md: approved kan bare endres av mennesket …» |
| plan-tekst uten Executable node | standard, `edit` | tillatt |
| `fate` mangler (`FATE_BIN=/finnes/ikke`), etter godkjenningen | standard, `edit` | **blokkert**: «BLOKKERT (fate guard): fate finnes ikke – feiler lukket» |
| kode etter menneske-godkjenning (mennesket committet `approved: true`) | standard, `create` | tillatt |
| kode etter menneske-godkjenning | `gpt-5.6-sol`, `apply_patch` | tillatt |
