---
id: FOM-16
title: "Grensekontroll på git-diff (fate gate og fate merge) i FateCore"
level: tactical
status: active
approved: true
depends_on: ["FOM-15"]
tools: ["read", "edit", "bash"]
---

# FOM-16 · Grensekontroll på git-diff (`fate gate` og `fate merge`)

> Oppfølgingsnode fra ADR-005 (FOM-15, issue vardaasen/fate-of-man#7).

## Mål
Flytt håndhevingen av agent-invariantene til én felles, harness-nøytral diff-motor i `FateCore` ved git-grensen, slik at hele diffen på en agent-gren kontrolleres før noe lander på hovedgrenen, uten tilbakerulling:

1. **Diff-motor i `FateCore` (`fate gate`):** Vurderer diffen fra `base = git merge-base <hovedgren> <agent-gren>` til `<agent-gren>` som rent agentarbeid:
   - `protect-approved`: `approved` i `plan/*.md` er uendret fra `base`, ingen plan-fil er slettet, nye noder har `approved: false`, og ingen I1-brudd.
   - `executable-node`: endringer utenfor `plan/*.md` krever minst én Executable node både ved `base` og ved gjeldende hovedgren (slik at en tilbakekalt godkjenning på hovedgrenen stopper sammenslåing).
   - `done`-vern: agent-grenen kan ikke sette `status: done` på noen node (bare mennesket setter `done`, på hovedgrenen som egen commit, se `docs/schema/plan-node.md` og issue #8). `backlog → active` er tillatt for agenten når noden er Executable ved `base`.
   - `no-machine-paths` på nye og endrede tekstfiler i diffen.
   - `fate check plan` består på `head`.
2. **CLI-kommandoer (`fate gate` og `fate merge`):**
   - `fate gate <base>..<head>` (skrivebeskyttet sjekk med `--json` og tekstutdata, exit 0 ved godkjent diff, exit 1 ved brudd, exit 2 ved bruks- eller lesefeil).
   - `fate merge <gren>` (med støtte for henting fra en separat agent-klone): kjører `fate gate` og utfører bare `git merge --ff-only` når kontrollen er grønn; avviser ellers uten å røre hovedgrenen.
3. **Innstramming av `Actor`/`Transition` i `FateCore`:** Oppdater `Sources/FateCore/Model/Transition.swift` og `Tests/FateCoreTests/TransitionTests.swift` så `Actor.agentOnHumanInstruction` og unntaket i `case .complete` fjernes i samsvar med oppdatert `docs/schema/plan-node.md`.

## Definition of Done
- [x] `FateCore` har en ren diff-motor som vurderer `base..head` på de samme reglene som `GuardEngine`, pluss forbud mot `status: done` på agent-grenen og `executable-node` mot både `base` og gjeldende hovedgren.
- [x] `fate gate` og `fate merge` er implementert i `fate` CLI med `--json` og tekstutdata, og `fate merge` nekter ikke-fast-forward og avviser ved regelbrudd uten å røre hovedgrenen.
- [x] Tester dekker alle reglene: `approved`-endring, ny node med `approved: true`, slettet plan-fil, `status: done` fra agent, `backlog → active` fra agent (tillatt), maskinsti, ugyldig `plan/`, samt tilfellene der hovedgrenen har gått videre med ny godkjenning, ny `done` eller tilbakekalt godkjenning.
- [x] `Transition.swift` og `TransitionTests.swift` avviser `complete` for alt annet enn `.human` i samsvar med `docs/schema/plan-node.md`.
- [x] Verifisert ende-til-ende i et midlertidig git-repo med separat agent-klone (`git fetch` + `fate merge`); logg står i `## Notat` uten maskinstier.
- [x] `swift test` og `fate check plan` er grønne.

## Notat

### Til FOM-17 (git-hooks og miljøvariabler)
Når `fate gate` kjøres fra en git-hook, kan `GIT_DIR` og `GIT_INDEX_FILE` overstyre `-C`. `GitRunner` må fjerne dem da.

### E2E-verifisering med separat klone (Snitt 3)
Automatisert i `Tests/FateCoreTests/GateCLITests.swift` med to adskilte lokale git-repoer (hovedrepo og separat `git clone`):
- Lovlig `fate merge <gren> --from <klone>`: henter til `refs/fate/incoming/<gren>`, består `GateEngine` og fast-forwarder hovedgrenen.
- Regelbrudd (`approved`-endring, `status: done`, slettet plan-fil, maskinsti): avvist med exit `1`, hovedgrenen forblir på opprinnelig OID.
- Merge-commit fra hovedgrenen inn i agentgrenen: avvist med `linear-history` (exit `1`), uten falskt treff på menneskets godkjenning.
- Hovedgren som har gått videre: avvist før rebase (`not-fast-forward`); etter rebase i klonen består ny godkjenning og ny `done` på hovedgrenen, mens tilbakekalt godkjenning avvises med `executable-node` uten at hovedgrenen røres.
- Skittent arbeidstre og detached `HEAD`: blokkert med exit `1`, hovedgrenen urørt.
