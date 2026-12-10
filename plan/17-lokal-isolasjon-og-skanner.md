---
id: FOM-17
title: "Lokal OS-isolasjon, pre-merge-sikkerhetsnett og ærlig fate scan"
level: tactical
status: active
approved: true
depends_on: ["FOM-16"]
tools: ["read", "edit", "bash"]
---

# FOM-17 · Lokal OS-isolasjon, `pre-merge` og ærlig `fate scan`

> Oppfølgingsnode fra ADR-005 (FOM-15, issue vardaasen/fate-of-man#7).

## Mål
Realisere den lokale isolasjonen som er forutsetningen for at grensekontrollen i FOM-16 blir en hard port, koble `pre-merge`-sikkerhetsnettet og oppdatere `fate scan` og dokumentasjonen etter den nye modellen:

1. **Empirisk valg av isolasjonsmekanisme:** Prøve ut og velge den konkrete lokale mekanismen (Linux-container, egen begrenset macOS-bruker eller VM) som oppfyller kravet i ADR-005:
   - Agentprosessen kan fysisk ikke skrive til Fates hovedrepo eller hovedrepoets `.git/`.
   - Agenten har skrivebeskyttet lesetilgang til hovedgrenen for å kunne hente (`fetch`) og rebase i sin egen separate klone.
   - Agenten leverer bare commits i sin egen klone, som Fate henter (`fetch`) og kontrollerer med `fate gate` og `fate merge`.
   - Valget dokumenteres i `## Notat` og eventuelt som oppdatering av ADR-005, med gjenbrukbar mal i `pool/`.
2. **`pre-merge-commit`-sikkerhetsnett:** Legg til `pre-merge-commit` i `pool/git-hooks/` som kjører `fate gate` ved merge-commits (og dokumenter at `fate merge` dekker `--ff-only`).
3. **Ærlig `fate scan` og worktree-støtte:**
   - Fiks `GitFloor.scan` i `Sources/FateCore/Scan/HarnessWiring.swift` så den håndterer `.git` som fil (worktree) og sjekker `pre-merge-commit`.
   - Oppdater `Scanner.swift` og `HarnessWiring.swift` så `fate scan` rapporterer ærlig etter ADR-005: statiske `fate scan` kan ikke kontrollere OS-isolasjon ved kjøring og rapporterer derfor `myk_regel` (aldri `hard_port`) der isolasjonen ikke kan verifiseres, og `git worktree` står som bekvemmelighet. Filverktøy-portene i Claude Code, `agy` og Copilot krever ikke lenger skall-matchere i `fate scan`, men løfter heller ikke alene hele kontroll-laget til `hard_port` uten verifiserbar isolasjon.
4. **Dokumentasjon:** Oppdater `docs/kontrollflyt-5-lag.md` og `pool/hooks/README.md` med den valgte isolasjonsmekanismen, grensen mellom repo-isolasjon og bekvemmelighet (`git worktree`), og rollen til filverktøy-portene.

## Snitt
- [x] **Snitt 1: Valg av isolasjonsmekanisme og mal i `pool/`** (foreløpig valg: T2 med Tart, der hovedrepoet deles skrivebeskyttet og agenten arbeider i egen klone på VM-ens disk; mal i `pool/isolation/tart/`).
- [x] **Snitt 2: Miljørensing i `GitRunner`, `pool/git-hooks/pre-merge-commit` og kopieringstabeller** (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`, `GIT_OBJECT_DIRECTORY` fjernes i barneprosessene; fail-closed `pre-merge-commit` i `pool/git-hooks/` og i `solo-ux`/`fler-agent`; tester med ekte `git merge --no-ff` og satt `GIT_DIR`).
- [x] **Snitt 3: Worktree-støtte i `GitFloor.scan` og ærlig `fate scan`** (behold streng repo-grense i `RootedReader` med merknad for worktree, sjekk `pre-merge-commit`, og innfør dekningsfelt som sum-type per `Evidence` som erstatter `max()` i `Scanner.swift`).
- [x] **Snitt 4: Dokumentasjon** (`docs/kontrollflyt-5-lag.md` og `pool/hooks/README.md`, uten nye `_Avoid_`-treff).

## Definition of Done
- [ ] Isolasjonsmekanismen (Linux-container, egen macOS-bruker eller VM) er valgt på empirisk grunnlag og dokumentert med mal i `pool/`.
- [ ] Empirisk verifisering i midlertidig test-repo viser at agentprosessen kan hente (`fetch`) og rebase fra hovedgrenen i sin egen klone, men fysisk blokkeres fra å skrive til hovedrepoets katalog og `.git/refs`. Loggen står i `## Notat` uten maskinstier.
- [ ] `pool/git-hooks/pre-merge-commit` finnes og avviser en merge-commit som bryter `fate gate`.
- [ ] `GitFloor.scan` støtter `.git` som fil, og `fate scan` rapporterer ærlig (`myk_regel` når OS-isolasjon ikke kan kontrolleres statisk, aldri `hard_port` for ren `git worktree`). Det er dekket av enhetstester.
- [ ] `docs/kontrollflyt-5-lag.md` og `pool/hooks/README.md` er oppdatert uten nye `_Avoid_`-treff.
- [ ] `swift test` og `fate check plan` er grønne.

## Notat

### Ærlig `fate scan` (Snitt 3)
Kontroll-lagenes samlede `enforcement` krever dekning for alle aktører (`allActors`). L2–L4 blir derfor `myk_regel` inntil OS-isolasjonen kan verifiseres. Git-raden dekker nå også L2 via `pre-merge-commit`.

### Isolasjonsmekanisme (Snitt 1)
Foreløpig valg er **T2 (macOS-VM med Tart 2.42.0)** og image `ghcr.io/cirruslabs/macos-golden-gate-xcode:27.2`, lagt inn som gjenbrukbar mal i `pool/isolation/tart/fate-vm.sh` og `pool/isolation/tart/README.md`. Hovedrepoet deles skrivebeskyttet (`:ro`) inn i VM-en, agenten arbeider i en egen klone på VM-ens disk (`~/work/<reponavn>`), og mennesket henter commits ut over SSH med `fate merge --from`.

| Krav | Resultat for T2 |
| :--- | :--- |
| K1 oppstart og SSH | Bestått (23–60 s) |
| K2 ingen skriving til hovedrepoet / `.git` | Bestått (`touch`, `update-ref` og `HEAD` avvist) |
| K3 vertens filer utenfor delingen | Bestått (ikke synlig eller skrivbar) |
| K4 `fetch` og `rebase` fra hovedrepoet | Bestått |
| K5 `swift build --product FateMonitor` og `swift test` | Bestått (bygg 95–104 s, test 95–118 s) |
| K6 Claude Code med abonnement (token via stdin) | Bestått |
| K7 henting over SSH, `fate gate` og negativ kontroll | Bestått (`fate gate` 0, avvisning 1) |

Grunnlag og forbehold (nedlastingsterskel på 77 GB / 83 GB på disk, utestet mindre image, utgående NAT-nettverk, maks to samtidige macOS-VM-er og senere vurdering av Claude Code `/sandbox`) står i issue vardaasen/fate-of-man#10 (prøve T og beslutningskommentaren). Opprydding og rester spores i issue vardaasen/fate-of-man#14.
