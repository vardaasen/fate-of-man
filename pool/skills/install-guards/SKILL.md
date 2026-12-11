---
name: install-guards
description: Koble og verifiser den harde porten (fate guard) i Claude Code, agy og Copilot CLI og git-gulvet, etter `fate init` med en fate-of-man-profil. Fletter oppsett som `fate init` hoppet over. Startes bare av mennesket, fordi den endrer harness-oppsettet.
disable-model-invocation: true
metadata:
  control-layer: "L4"
---

# Installer porter (kontroll-lag L4)

`fate init` kopierer wrapperne og oppsettet. Filer som fantes fra før, hoppes over, og da er porten ikke koblet. Denne skillen fullfører koblingen og verifiserer den. Den endrer harness-oppsettet og kan derfor bare startes av mennesket.

## Fremgangsmåte
1. **Sjekk forutsetningene:** Repoet er et git-repo, og `fate` finnes i `PATH` (eller `FATE_BIN` er satt). Mangler `fate`, stopper du og sier det: wrapperne blokkerer da alle filskrivinger.
2. **Kjør `fate scan --json`** og les `harnesses`. Målet er `hard_port` på L2–L4 for `claude_code`, `agy` og `copilot`, og på L3–L4 for `git`. Hvert funn (`hook_missing`, `hook_not_executable`, `matcher_incomplete`, `hook_disabled`, `legacy_wiring`) peker på filen som må rettes.
3. **Rett det som mangler**, én harness av gangen:
   - **Claude Code:** `.claude/hooks/fate-guard-claude.sh` (kjørbar) skal være koblet i `.claude/settings.json` som `PreToolUse` med matcher `Edit|Write|MultiEdit|NotebookEdit` og kommandoen `"$CLAUDE_PROJECT_DIR"/.claude/hooks/fate-guard-claude.sh`. Finnes `.claude/settings.json` fra før, fletter du bare inn denne hooken. Eksisterende innstillinger beholdes.
   - **`agy`:** `.agents/hooks.json` skal koble `./hooks/fate-guard-agy.sh` (relativt til `.agents/`) med matcher `edit_file|write_file`.
   - **Copilot CLI:** en fil i `.github/hooks/` skal koble `"$COPILOT_HOOK_DIR/fate-guard-copilot.sh"` med matcher `create|edit|apply_patch` og god margin på `timeoutSec`. Repo-hooks kjører bare i en klarert mappe.
   - **Git-gulv:** `.githooks/pre-commit` (kjørbar) og lokal `core.hooksPath` satt til `.githooks`. Er lokal `core.hooksPath` allerede satt til noe annet, spør du mennesket i stedet for å endre den. Globale git-innstillinger endres aldri.
   - Finnes det allerede en hook med samme matcher, viser du konflikten og spør i stedet for å overskrive.
4. **Advar før aktivering:** Er ingen node i `plan/` Executable, blokkerer porten all skriving utenfor `plan/`. Si det, og la mennesket bekrefte.
5. **Verifiser:** Kjør `fate scan` på nytt og vis tabellen over harnesser. Send et testkall (hook-JSON på stdin) til `.claude/hooks/fate-guard-claude.sh` som skal gi exit 2, for eksempel skriving utenfor `plan/` uten Executable node. Vis resultatet.

## Grenser (si dem høyt)
- Skallkommandoer er ikke dekket (`Bash` i Claude Code, `run_command` i `agy`, `bash` i Copilot), så for eksempel `sed -i` kan omgå porten.
- Porten sjekker at *en eller annen* node er Executable, ikke at endringen hører til den.
- I Copilot CLI slipper et tidsavbrudd kallet gjennom, og `disableAllHooks` slår av repo-hooks.
- Git-gulvet kan overstyres bevisst med `git commit --no-verify`.
