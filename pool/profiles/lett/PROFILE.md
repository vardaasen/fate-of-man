# Profil: lett

Minst mulig kontrakt: stopp-port, invarianter og domenespråk. Ingen `plan/`. Passer for små repoer og engangsarbeid.

## Kopiering
Kjør `fate init --profile lett --pool <pool>` i roten av målrepoet (eller sett `FATE_POOL`). Kommandoen kopierer radene i tabellen, beholder `fom:profil`-blokkene som nevner **lett**, fjerner markørene og fyller inn `{{PROSJEKT}}`. Filer som finnes fra før, hoppes over og listes; bare `--force` overskriver. `--dry-run` viser planen uten å skrive.

Uten `fate` kopierer du radene for hånd på samme måte og fyller ut de andre `{{…}}`-feltene.

Alle lenker i malene peker til stier som finnes i målrepoet etter kopieringen.

| Kilde (`pool/`) | Mål (i repoet) |
| :--- | :--- |
| `templates/AGENTS.md.tmpl` | `AGENTS.md` |
| `templates/CLAUDE.md.tmpl` | `CLAUDE.md` |
| `templates/copilot-instructions.md.tmpl` | `.github/copilot-instructions.md` |
| `templates/begreper.md` | `docs/begreper.md` |
| `skills/clarify-intent/` | `.claude/skills/clarify-intent/` |
| `skills/verify-node/` | `.claude/skills/verify-node/` |
| `hooks/lib/common.sh` | `.claude/hooks/lib/common.sh` |
| `hooks/no-machine-paths.sh` | `.claude/hooks/no-machine-paths.sh` |
| `hooks/settings.example.json` | `.claude/hooks/settings.example.json` |

## Hooks
Valgfritt: koble til `no-machine-paths.sh` med den ene linjen fra `.claude/hooks/settings.example.json`.

Skills legges i `.claude/skills/` for Claude Code. Andre harnesser bruker andre kataloger, og der er `disable-model-invocation` bare en myk regel (se `pool/skills/README.md`).
