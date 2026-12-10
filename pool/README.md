# Pool

En kuratert og domenenøytral samling som kopieres inn i andre repoer med `fate init`. Poolen inneholder ingen maskinstier og dupliserer ingenting internt: felles innhold ligger bare i `templates/`.

| Katalog | Innhold |
| :--- | :--- |
| [`profiles/`](./profiles/) | `lett`, `solo-ux` og `fler-agent`. Hver profil har en `PROFILE.md` med kopieringstabell (kilde i poolen → sti i målrepoet). |
| [`templates/`](./templates/) | `AGENTS.md`- og pekerfil-maler (`.tmpl`, så ingen harness laster dem som instrukser her), `begreper.md` og `plan-node.md` |
| [`skills/`](./skills/README.md) | Fem skills, én eller flere per kontroll-lag |
| [`hooks/`](./hooks/README.md) | `fate guard`-wrappere for Claude Code, `agy` og Copilot CLI med oppsett, og tre eldre `.sh`-hooks |
| [`git-hooks/`](./git-hooks/pre-commit) | Git-gulvet (`pre-commit`) |
| [`ci/`](./ci/fate.yml) | CI-mal med `fate check` og `fate guard --git tracked` |
| [`global/`](./global/README.md) | Maler for en global, skrivebeskyttet `SessionStart`-varsler (`fate detect`) i Claude Code, Copilot CLI og `agy`. Installeres aldri automatisk |
| [`nushell/`](./nushell/README.md) | Nushell-modul (`fate.nu`) med `fate-front`, `fate-scan`, `fate-harnesses`, `fate-hasse` og `fate-avoid` over `--json` |
| [`isolation/`](./isolation/tart/README.md) | Lokal agent-isolasjon i macOS-VM (Tart, T2-flyt): `fate-vm.sh` som holder hovedrepoet skrivebeskyttet og bare slipper ut commits til `fate merge` |

## Bruk
1. Velg en profil i `profiles/<navn>/PROFILE.md`.
2. Kjør `fate init --profile <navn> --pool <denne katalogen>` i roten av målrepoet (eller sett `FATE_POOL`). Legg til `--dry-run` for å se planen først.
3. Filer som fantes fra før, er listet og ikke rørt. Flett dem for hånd, eller kjør på nytt med `--force`.

Uten `fate` kopierer du radene i tabellen for hånd, beholder `fom:profil`-blokkene som gjelder profilen og fyller ut `{{…}}`-feltene.

Hvilket kontroll-lag hver del dekker, står i [`docs/kontrollflyt-5-lag.md`](../docs/kontrollflyt-5-lag.md). Filene i poolen som kopieres, lenker aldri hit.
