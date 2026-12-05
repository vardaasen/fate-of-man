# Global detektor (`SessionStart`)

Maler for en skrivebeskyttet varsler som kjører når en agentøkt starter i Claude Code, Copilot CLI eller `agy`. Den sier fra når et git-repo mangler lokal kontrollflyt (`AGENTS.md`) eller har kontraktsdrift i pekerfilene. Ellers er den helt stille.

Globale harness-oppsett skal **bare** kjøre en slik detektor og aldri auto-redigere repoer ([`AGENTS.md`](../../AGENTS.md) §3). Ingenting her installeres automatisk, heller ikke av `fate init`. Du kopierer filene selv.

## Oppførsel
| Situasjon | Utdata |
| :--- | :--- |
| Mappe uten `.git` (også over mappen) | ingenting |
| Sunt git-repo | ingenting |
| Git-repo uten `AGENTS.md` | `` fate: <repo> mangler lokal kontrollflyt (ingen AGENTS.md) – se `fate init --profile lett` `` |
| Pekerfil med eget regelinnhold eller uten lenke til `AGENTS.md` | `` fate: <repo> har kontraktsdrift i CLAUDE.md (has_list) – kjør `fate scan` `` |
| `fate` mangler eller feiler | ingenting (økten starter som vanlig) |

- **Én linje:** Linjen nevner bare repoets navn, aldri hele stien.
- **Manglende pekerfil er ikke drift:** Repoet bruker bare ikke den harnessen.
- **Rask:** Detektoren leser bare `.git`, `AGENTS.md` og pekerfilene. Den kjører ikke full `fate scan`.
- **Exit-kode:** Alltid 0, så øktstarten blokkeres aldri.

## Filer
| Fil | Til |
| :--- | :--- |
| [`fate-detect.sh`](./fate-detect.sh) | Tynn wrapper rundt `fate detect --harness <navn>` (bruker `FATE_BIN`, ellers `fate` i `PATH`). Den feiler **åpent og stille**, i motsetning til `fate guard`, som feiler lukket: dette er en varsler, ikke en port |
| [`claude-settings.sessionstart.example.json`](./claude-settings.sessionstart.example.json) | Flettes inn i `~/.claude/settings.json`. Wrapperen legges i `~/.claude/hooks/` |
| [`copilot-hooks.sessionstart.example.json`](./copilot-hooks.sessionstart.example.json) | Legges som `~/.copilot/hooks/fate-detect.json`. Wrapperen legges i `~/.copilot/hooks/` |
| [`agy-hooks.sessionstart.example.json`](./agy-hooks.sessionstart.example.json) | Gruppen `fate-detect` flettes inn i `~/.gemini/config/hooks.json` ved siden av gruppene som finnes. Wrapperen legges i `~/.gemini/config/hooks/` |

Gjør wrapperen kjørbar med `chmod +x`. Ta sikkerhetskopi av den globale filen før du fletter.

## Format per harness
Verifisert empirisk 2026-12-05 (se `## Notat` i `plan/06-rex-tui-pane.md`):

| Harness | Hendelse | Leser katalog fra | Varsel | Stille |
| :--- | :--- | :--- | :--- | :--- |
| Claude Code | `SessionStart` | `cwd` | ren tekst på stdout | ingenting |
| Copilot CLI | `sessionStart` | `cwd` | `{"additionalContext": "…"}` (ren tekst ignoreres) | ingenting |
| `agy` | `SessionStart` i en navngitt gruppe, flat liste uten `matcher` | `cwd`, ellers `workspacePaths[0]` (hooken kjører i `.agents/`) | `{"injectSteps":[{"systemMessage":{"systemMessage":"…"}}]}` | `{}` |

## Testprosedyre (uten å røre globale filer)
Hver harness leser det samme formatet på prosjektnivå. Test derfor i midlertidige mapper:
1. Lag fire mapper: et git-repo uten `AGENTS.md`, et sunt git-repo (med `AGENTS.md` og en `CLAUDE.md` som bare peker), en mappe uten `.git`, og et git-repo der `FATE_BIN` peker på en fil som ikke finnes.
2. Legg malen på prosjektnivå i hver mappe, og bytt `$HOME/...` med en egen variabel, for eksempel `$FATE_E2E`. Da sjekker du også at harnessen ekspanderer variabler i kommandoen.
   - Claude Code: `.claude/settings.json`.
   - Copilot CLI: `.github/hooks/fate-detect.json`.
   - `agy`: `.agents/hooks.json`.
3. Kjør med `FATE_E2E=<katalog med fate-detect.sh>`:
   - Claude Code: `claude -p`.
   - Copilot CLI: `copilot --trust-folder -p`, som klarerer mappen for én økt uten å lagre noe.
   - `agy`: `agy -p`.

   Be modellen gjengi linjer som begynner med `fate:`. Bare repoet uten `AGENTS.md` skal gi en linje.
4. Et loggende `FATE_BIN`-shim viser at hooken faktisk kjørte, også der den var stille.
