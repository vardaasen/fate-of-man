---
id: FOM-07
title: "fate init — 10-sekunders repo-bootstrap fra pool/"
level: strategic
status: done
approved: true
depends_on: ["FOM-03", "FOM-04", "FOM-08", "FOM-09"]
tools: ["read", "edit", "bash"]
---

# FOM-07 · `fate init` (repo-bootstrap)

## Mål
Én kommando, `fate init --profile <navn>`, som setter opp et nytt repo fra `pool/` (FOM-03) på under 10 sekunder, uten duplisering eller konfigurasjonsbyråkrati.

## Definition of Done
- [x] `fate init --profile <lett|solo-ux|fler-agent>` på et nytt git-repo gir `fate scan --profile <p>` med `ok: true`, ingen manglende profilfiler og ingen notes, på under 10 sekunder. For `solo-ux` og `fler-agent` gir den `hard_port` på L2–L4 for Claude Code, `agy` og Copilot, og på L3/L4 for git-gulvet.
- [x] `fate init` fungerer trygt både på et nytt og et eksisterende repo uten å overskrive eksisterende filer stille:
  - kollisjoner hoppes over og rapporteres (exit 1)
  - `--dry-run` skriver ingenting
  - bare `--force` overskriver filer
  - en ny kjøring endrer ingenting
  - lokal `core.hooksPath` settes bare når den ikke er satt
  - globale git-innstillinger røres aldri
- [x] Kopieringstabellen leses fra `PROFILE.md` (`ProfileCheck.copyRows`, delt med `fate scan`), ikke fra Swift, og `swift test` er grønn.

## Notat
Verifisert 2026-12-05 med `swift build -c release`. Alle testrepoene er midlertidige og laget med `git init`, og pool er `<fom>/pool`.

**Nytt repo, `fate init --profile <p> --name Test` → `fate scan --json --profile <p>`:**

| Profil | init | scan | missing / notes | claude_code | agy | copilot | git |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `lett` | exit 0, 0,49 s | `ok: true` | `[]` / `[]` | L2 myk_regel | L2 myk_regel | L2 myk_regel | – |
| `solo-ux` | exit 0, 0,27 s | `ok: true` | `[]` / `[]` | L2–L4 hard_port | L2–L4 hard_port | L2–L4 hard_port | L3–L4 hard_port |
| `fler-agent` | exit 0, 0,27 s | `ok: true` | `[]` / `[]` | L2–L4 hard_port | L2–L4 hard_port | L2–L4 hard_port | L3–L4 hard_port |

- Ingen funn, ingen kontraktsdrift og ingen _Avoid_-treff.
- `fate check plan` gir 0 brudd for `plan/01-start.md` (`ID-1`).
- `lett` kopierer `no-machine-paths.sh`, men kobler den ikke til, slik profilen sier.

**Idempotens (nytt repo, `solo-ux`):** en andre kjøring gir 17 `unchanged`, `hooks_path: unchanged` og exit 0. Innhold og mtime for alle filene er uendret.

**Eksisterende repo (`fler-agent`):** utgangspunktet var egen `AGENTS.md`, egen `.claude/settings.json` og lokal `core.hooksPath=hooks`.

| Kjøring | Resultat | Exit |
| :--- | :--- | :--- |
| `--dry-run` | hash av treet uendret | 1 |
| første | 15 `create`, 2 `skip` (`differs`), `hooks_path: conflict`; egne filer byte-identiske, hooksPath fortsatt `hooks` | 1 |
| andre, uten `--force` | 15 `unchanged`, 2 `skip`, 0 skrivinger (treet uendret) | 1 |
| `--force` | 2 `overwrite`, 15 `unchanged`; neste kjøring gir 17 `unchanged` | 1 (hooksPath-konflikten består, fordi `--force` aldri endrer git config) |
| etter `git config --local --unset core.hooksPath` | `hooks_path: set` → `.githooks` | 0 |

**Git-gulv** (`solo-ux`, `FATE_BIN` satt): en ren commit gir exit 0. En commit med en hjemmekatalog-sti i `leak.md` blir stoppet av `.githooks/pre-commit`:
```
BLOKKERT (fate guard/no-machine-paths): leak.md: inneholder maskinsti (/Users/<navn>). (navnet er erstattet med en plassholder her)
```
Commiten avsluttes med exit 1.

**Claude-porten i det nye repoet:**

| Skriving | Exit | Utdata |
| :--- | :--- | :--- |
| utenfor `plan/` | 2 | `ingen Executable node i plan/` |
| ny node i `plan/` med `approved: false` | 0 | |

**Avvik fra planen:** `--force` overskriver bare filer. En hooksPath-konflikt gir fortsatt exit 1 til mennesket rydder den selv.

### Endret etter ADR-005 og FOM-17 (notert i FOM-19 snitt 5, 2026-12-11)
DoD-punkt 1 sier at `solo-ux` og `fler-agent` gir `hard_port` på L3/L4 for git-gulvet. Det gjelder ikke lenger:
- **Git-gulvet er `myk_regel`** (ADR-005, FOM-17 snitt 3). `--no-verify` overstyrer hookene, og `fate scan` kan ikke kontrollere OS-isolasjonen.
- **Et kontroll-lag blir `hard_port` bare med dekning for alle aktører.** Filverktøy-portene gir `hard_port` på sin egen rad i `data.harnesses`, men løfter ikke L2–L4 samlet. Kontroll-lagene er derfor `myk_regel` for alle profiler.

Målt på `320ee96` i nye midlertidige repoer med `fate init --profile <p> --name Test` og deretter `fate scan --json --profile <p>`. Begge kommandoene ga exit 0 og ingen notes:

| Profil | L2 / L3 / L4 samlet | claude_code, agy, copilot | git |
| :--- | :--- | :--- | :--- |
| `lett` | myk_regel / mangler / mangler | L2 myk_regel, L3–L4 mangler | L2–L4 mangler |
| `solo-ux` | myk_regel / myk_regel / myk_regel | L2–L4 hard_port | L2–L4 myk_regel |
| `fler-agent` | myk_regel / myk_regel / myk_regel | L2–L4 hard_port | L2–L4 myk_regel |

DoD-punktet står som det ble levert. Status og approved er uendret.
