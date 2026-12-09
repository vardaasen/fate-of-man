# Profil: fler-agent

Som `solo-ux`, pluss regler for eierskap, godkjenning og overlevering mellom flere agenter.

## Kopiering
Kjør `fate init --profile fler-agent --pool <pool>` i roten av målrepoet (eller sett `FATE_POOL`). Kommandoen kopierer radene i tabellen, beholder `fom:profil`-blokkene som nevner **fler-agent**, fjerner markørene og fyller inn `{{PROSJEKT}}`. Filer som finnes fra før, hoppes over og listes; bare `--force` overskriver. `--dry-run` viser planen uten å skrive.

Uten `fate` kopierer du radene for hånd på samme måte og fyller ut de andre `{{…}}`-feltene.

Alle lenker i malene peker til stier som finnes i målrepoet etter kopieringen.

| Kilde (`pool/`) | Mål (i repoet) |
| :--- | :--- |
| `templates/AGENTS.md.tmpl` | `AGENTS.md` |
| `templates/CLAUDE.md.tmpl` | `CLAUDE.md` |
| `templates/copilot-instructions.md.tmpl` | `.github/copilot-instructions.md` |
| `templates/begreper.md` | `docs/begreper.md` |
| `templates/plan-node.md` | `plan/01-start.md` |
| `skills/clarify-intent/` | `.claude/skills/clarify-intent/` |
| `skills/plan-node/` | `.claude/skills/plan-node/` |
| `skills/execute-node/` | `.claude/skills/execute-node/` |
| `skills/install-guards/` | `.claude/skills/install-guards/` |
| `skills/verify-node/` | `.claude/skills/verify-node/` |
| `hooks/fate-guard-claude.sh` | `.claude/hooks/fate-guard-claude.sh` |
| `hooks/settings.fate-guard.example.json` | `.claude/settings.json` |
| `hooks/fate-guard-agy.sh` | `.agents/hooks/fate-guard-agy.sh` |
| `hooks/hooks.example.json` | `.agents/hooks.json` |
| `hooks/fate-guard-copilot.sh` | `.github/hooks/fate-guard-copilot.sh` |
| `hooks/copilot-hooks.example.json` | `.github/hooks/fate-guard.json` |
| `git-hooks/pre-commit` | `.githooks/pre-commit` |
| `git-hooks/pre-merge-commit` | `.githooks/pre-merge-commit` |

## Hooks
`fate init` installerer den harde porten (`fate guard`) i alle tre harnessene og git-gulvet:
- **Claude Code:** `.claude/settings.json` kobler `.claude/hooks/fate-guard-claude.sh`. Finnes `.claude/settings.json` fra før, hoppes den over: flett da inn `PreToolUse`-oppsettet for hånd.
- **`agy`:** `.agents/hooks.json` kobler `.agents/hooks/fate-guard-agy.sh`.
- **GitHub Copilot CLI:** `.github/hooks/fate-guard.json` kobler `.github/hooks/fate-guard-copilot.sh`. Repo-hooks kjører bare når mappen er klarert.
- **Git-gulv og grensekontroll:** `.githooks/pre-commit` og `.githooks/pre-merge-commit` (sikkerhetsnett ved merge-commits og konfliktmerger; `git merge --squash` kontrolleres ikke, og `fate merge` er veien inn på hovedgrenen). `fate init` setter lokal `core.hooksPath` til `.githooks` når den ikke er satt fra før, og endrer aldri globale innstillinger.

Krav: `fate` i `PATH`, eller `FATE_BIN`. Uten Executable node i `plan/` blokkerer porten all agentskriving utenfor `plan/` til mennesket godkjenner en node. Se `pool/hooks/README.md` for semantikk og grenser.

Hver agent arbeider i sin egen worktree, slik at hookene ser riktig repo-rot.

Skills legges i `.claude/skills/` for Claude Code. Andre harnesser bruker andre kataloger, og der er `disable-model-invocation` bare en myk regel (se `pool/skills/README.md`).
