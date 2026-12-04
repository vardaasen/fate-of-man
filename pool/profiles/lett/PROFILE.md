# Profil: lett

Minst mulig kontrakt: stopp-port, invarianter og domenespråk. Ingen `plan/`. Passer for små repoer og engangsarbeid.

## Kopiering
Kopier radene i tabellen fra `pool/` inn i målrepoet, og erstatt `{{PROSJEKT}}` og de andre `{{…}}`-feltene. I filer med `fom:profil`-markører beholder du blokkene som nevner **lett** og sletter de andre, og deretter fjerner du alle markørene. `fate init` (FOM-07) skal senere gjøre dette automatisk.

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
