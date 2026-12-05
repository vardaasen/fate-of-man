# Nushell

[`fate.nu`](./fate.nu) er en Nushell-modul med små kommandoer over `fate … --json | from json`. Hver kommando gir en tabell som kan filtreres med `where`, `sort-by` og `select`.

| Kommando | Kilde | Gir |
| :--- | :--- | :--- |
| `fate-front [plan] [--all]` | `fate front` | Executable, eller alle Eligible med `--all` |
| `fate-scan [repo]` | `fate scan` | De fem kontroll-lagene med håndheving og antall bevis og funn |
| `fate-harnesses [repo]` | `fate scan` | Én rad per harness med håndheving per kontroll-lag som kolonner |
| `fate-hasse [plan]` | `fate hasse` | Hasse-kantene (`from` → `to`) |
| `fate-avoid [repo]` | `fate scan` | Bruk av _Avoid_-termer (`file`, `line`, `term`, `use_instead`) |

## Bruk
```nu
use fate.nu *                   # fra denne katalogen, eller oppgi stien til fate.nu
fate-front --all | where approved == false
fate-scan | where enforcement != "hard_port"
fate-harnesses | where wired == false
fate-hasse | where to == "FOM-06"
fate-avoid | group-by file
```

Legg `use <sti>/fate.nu *` i `config.nu` for å ha kommandoene i hver økt.

## Oppførsel
- **Binær:** `$env.FATE_BIN` når den er satt, ellers `fate` i `PATH`.
- **Regelbrudd** (exit 1) gir fortsatt data fra `fate-scan`, `fate-harnesses` og `fate-avoid`. Funnene er nettopp det de viser.
- **Ugyldig plan:** `fate-front` og `fate-hasse` gir en Nushell-feil med regelbruddene, fordi dataene er tomme uten en gyldig graf.
- **Bruks- eller lesefeil** (exit 2) gir en Nushell-feil med meldingen fra `fate`.
