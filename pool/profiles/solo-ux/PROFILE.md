# Profil: solo-ux

Én utvikler med uklar intensjon eller UX-utforskning: stopp-port, `plan/` med Eligible/Executable, alle tre hooks og alle fem skills.

## Kopiering
Kopier radene i tabellen fra `pool/` inn i målrepoet, og erstatt `{{PROSJEKT}}` og de andre `{{…}}`-feltene. I filer med `fom:profil`-markører beholder du blokkene som nevner **solo-ux** og sletter de andre, og deretter fjerner du alle markørene. `fate init` (FOM-07) skal senere gjøre dette automatisk.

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
| `hooks/lib/common.sh` | `.claude/hooks/lib/common.sh` |
| `hooks/lib/executable.sh` | `.claude/hooks/lib/executable.sh` |
| `hooks/require-executable-node.sh` | `.claude/hooks/require-executable-node.sh` |
| `hooks/protect-approved.sh` | `.claude/hooks/protect-approved.sh` |
| `hooks/no-machine-paths.sh` | `.claude/hooks/no-machine-paths.sh` |
| `hooks/settings.example.json` | `.claude/hooks/settings.example.json` |

## Hooks
Koble hookene til ved å flette `.claude/hooks/settings.example.json` inn i `.claude/settings.json`, eller kjør skillen `install-guards`.

Skills legges i `.claude/skills/` for Claude Code. Andre harnesser bruker andre kataloger, og der er `disable-model-invocation` bare en myk regel (se `pool/skills/README.md`).
