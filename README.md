# Fate of Man

> *Kontrollpanel, verktøy-pool og typet kontrollflyt for agentisk koding på macOS.*  
> *(Oppkalt etter Arjen Lucassens Star One / Terminator — mennesket beholder styringen over agentene.)*

## Hva som finnes
- **`FateCore`** (Swift-bibliotek): leser og validerer frontmatter i nodene, bygger grafen (poset, Hasse-kanter, transitiv reduksjon og fate-fronten), skanner et repo for de fem `layer`-ene og kontrollerer en fate-agentgren før den kommer inn i hovedgrenen. `fate` og FateMonitor bygger på den.
- **`fate`** (CLI): kommandoene under. De fleste har `--json` for Nushell og skript, og `fate tui` er en tastaturstyrt visning for en pane i Rex.
- **FateMonitor** (macOS-app i menylinjen): viser fate-fronten, Hasse-grafen og helsen til ett repo, og lar fate-eier godkjenne, trekke tilbake godkjenningen, pause og gjenoppta noder. Endringen skrives i nodefilen, men committes ikke (se #8). Appen vises og skjules med ⌃⌥⌘F.
- **`plan/`**: nodene for Fate of Man selv, én Markdown-fil per `node` med frontmatter etter [skjemaet](./docs/schema/plan-node.md).
- **`pool/`**: profilene `lett`, `solo-ux` og `fler-agent`, maler, skills, hooks for Claude Code, `agy` og GitHub Copilot CLI, fate-gulvet og fate-isolasjon med Tart. `fate init` setter opp et annet repo fra poolen.

Begrepene er definert i [`docs/begreper.md`](./docs/begreper.md).

## Krav
- macOS 14 eller nyere.
- Swift 6. Pakken har ingen eksterne avhengigheter.
- For fate-isolasjon: Tart og et macOS-image, se [`pool/isolation/tart/`](./pool/isolation/tart/README.md).

## Bygge og kjøre
```sh
swift build              # .build/debug/fate og .build/debug/FateMonitor
swift build -c release   # .build/release/fate og .build/release/FateMonitor
swift test
```
- **`fate`:** Legg binæren i `PATH`. Hookene i `pool/hooks/` og `pool/git-hooks/` kaller `fate` fra `PATH`, eller binæren som `FATE_BIN` peker til.
- **FateMonitor:** Kjør `swift run FateMonitor` fra roten av et repo med `plan/`, eller start binæren direkte og velg repoet i appen. Appen husker sist valgte repo.
- **`FATE_POOL`:** Stien til `pool/` i en klone av Fate of Man. `fate init` og `fate scan --profile` bruker den når `--pool` mangler.

## Arbeidsflyten
1. En ny `node` i `plan/` får `approved: false`.
2. fate-eier setter `approved: true` og committer på hovedgrenen. Noden er da `executable` hvis den står på fate-fronten (`fate front`).
3. Agenten arbeider i en egen klone i en Tart-VM ([fate-isolasjon](./pool/isolation/tart/README.md)), setter `status: active` og committer på en fate-agentgren.
4. fate-eier henter grenen med `fate merge <gren> --from <klone>`. `fate merge` kjører `fate gate` og fast-forwarder hovedgrenen bare når alt er grønt. `fate-vm.sh fetch-cmd` skriver ut kommandoen.
5. fate-eier godtar leveransen og setter `status: done` i en egen commit på hovedgrenen.

## Kommandoene
`fate help` viser alle flaggene.

| Kommando | Hva den gjør |
| :--- | :--- |
| `fate check` | Validerer nodene mot skjemaet: feltene, I1 og grafreglene G1–G5. |
| `fate content check` | Kontrollerer fate-innhold i et prosjekt mot deklarasjonen `fate-content.json`: filene, loggene, kantene og overgangene (CL–CP i `docs/schema/content.md`). |
| `fate front` | Viser fate-fronten: nodene som er `executable`, og resten av dem som er `eligible`. |
| `fate hasse` | Viser Hasse-kantene og den topologiske rekkefølgen, også som Mermaid. |
| `fate scan` | Skanner et repo uten å skrive: de fem `layer`-ene, `contract_drift`, _Avoid_-termer og profil. |
| `fate guard` | Porten i `PreToolUse` for hver `harness`, og sjekken fate-gulvet kjører ved commit. |
| `fate gate` | Kontrollerer en fate-agentgren eller et commit-spenn mot hovedgrenen: plan-nodene, og fate-innholdet når `fate-content.json` finnes på `base` eller `head` (CB0–CB5, og CL1–CP på `head`, med id-en fra `docs/schema/content.md` som regel). |
| `fate merge` | Henter en fate-agentgren, kjører `fate gate` og fast-forwarder hovedgrenen. |
| `fate init` | Setter opp et repo fra en profil i poolen. |
| `fate tui` | Tastaturstyrt visning av fate-fronten, grafen og helsen, for en pane i Rex. |
| `fate detect` | Varsler ved øktstart når et repo mangler `AGENTS.md` eller har `contract_drift`. Skriver ingenting. |

`fate gate` og `fate merge` gir exit 1 ved regelbrudd og exit 2 ved bruks- eller lesefeil. Ved exit 2 slipper gaten ingenting gjennom. Lesefeil er også:
- en deklarasjon `fate-content.json` på `base` som ikke kan leses, og en annen lesefeil fra git-treet i kontrollen av `head` (se [`content.md`](./docs/schema/content.md));
- en ny eller endret fil, eller en plan-fil, med et navn som ikke er gyldig UTF-8. Meldingen sier at navnet ikke er gyldig UTF-8. I fate-innholdet gir et slikt navn CL1 i stedet;
- et svar fra `git cat-file --batch` eller `git ls-tree` som ikke har formen gaten venter.

## Dokumentasjonen
- [`AGENTS.md`](./AGENTS.md): kontrakten for agenter i dette repoet, med Stopp-port (§2) og invariantene (§3).
- [`docs/begreper.md`](./docs/begreper.md): begrepene, og hva de het tidligere.
- [`docs/arbeidsmaate.md`](./docs/arbeidsmaate.md): roller, banen for et fate-snitt med flere agenter, lukking av issues og rydding.
- [`docs/kontrollflyt-5-lag.md`](./docs/kontrollflyt-5-lag.md): de fem `layer`-ene og om hvert håndheves som `myk_regel` eller `hard_port`.
- [`docs/decisions.md`](./docs/decisions.md): arkitekturbeslutningene (ADR).
- [`docs/schema/`](./docs/schema/plan-node.md): frontmatter-skjemaet for nodene, med `examples`.
- [`docs/schema/content.md`](./docs/schema/content.md): skjemaet for fate-innhold ved siden av `plan/` (for eksempel tekstene i et skriveprosjekt), med hendelsesloggen og `examples`. `fate content check` kjører kontrollen.
- [`docs/research/`](./docs/research/): kildemateriale, ikke regler. Blant annet seks retninger i agentisk koding: spesifikasjonsdrevet utvikling, context engineering, graf-minne og utviklerhåndverk, harness-runtime og AppSec, tilstandsmaskiner og orkestrering, og koordinering av flere agenter.
- [`pool/README.md`](./pool/README.md): hva poolen inneholder og hva hver profil kopierer.

## Lisens
Fate of Man er lisensiert under [Apache License 2.0](./LICENSE). Et bidrag gjelder under samme lisens (§5 i lisensen), og lisensen gir ingen rett til navnet «Fate of Man» (§6).

Malene i [`pool/`](./pool/) er lisensiert under [MIT No Attribution](./pool/LICENSE), fordi `fate init` kopierer dem inn i andre repoer. De kan kopieres og endres uten at lisensteksten følger med.
