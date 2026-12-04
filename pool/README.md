# Pool

En kuratert og domenenøytral samling som kopieres inn i andre repoer. Inntil `fate init` (FOM-07) finnes, kopieres den for hånd. Poolen inneholder ingen maskinstier og dupliserer ingenting internt: felles innhold ligger bare i `templates/`.

| Katalog | Innhold |
| :--- | :--- |
| [`profiles/`](./profiles/) | `lett`, `solo-ux` og `fler-agent`. Hver profil har en `PROFILE.md` med kopieringstabell (kilde i poolen → sti i målrepoet). |
| [`templates/`](./templates/) | `AGENTS.md`- og pekerfil-maler (`.tmpl`, så ingen harness laster dem som instrukser her), `begreper.md` og `plan-node.md` |
| [`skills/`](./skills/README.md) | Fem skills, én eller flere per kontroll-lag |
| [`hooks/`](./hooks/README.md) | Tre fail-closed `PreToolUse`-hooks med oppsett |

## Bruk
1. Velg en profil i `profiles/<navn>/PROFILE.md`.
2. Kopier radene i tabellen. Behold `fom:profil`-blokkene som gjelder profilen, og fyll ut `{{…}}`-feltene.
3. Koble eventuelle hooks til som beskrevet i [`hooks/README.md`](./hooks/README.md).

Hvilket kontroll-lag hver del dekker, står i [`docs/kontrollflyt-5-lag.md`](../docs/kontrollflyt-5-lag.md). Filene i poolen som kopieres, lenker aldri hit.
