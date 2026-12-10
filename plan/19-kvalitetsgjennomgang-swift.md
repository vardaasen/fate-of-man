---
id: FOM-19
title: "Kvalitetsgjennomgang av Swift-koden: git-miljø, stale-vern, robust lesing og sum-typer"
level: tactical
status: backlog
approved: true
depends_on: ["FOM-17"]
tools: ["read", "edit", "bash"]
---

# FOM-19 · Kvalitetsgjennomgang av Swift-koden

> Oppfølgingsnode fra den uavhengige gjennomgangen av Swift-koden 10. desember 2026.

## Mål
Rette funnene med avgjort løsning fra gjennomgangen, ett tema per snitt. Funn som krever beslutning, følges opp i egne issues og er utenfor denne noden:
- CI og L5 (vardaasen/fate-of-man#15)
- feltvern på godkjente noder (vardaasen/fate-of-man#16)
- `title` i skjemaet (vardaasen/fate-of-man#17)
- bibliotekmålet `FateCLI` (vardaasen/fate-of-man#18)
- harness som type (vardaasen/fate-of-man#19)
- `cat-file --batch` og tidsvinduet i `fate merge` (vardaasen/fate-of-man#20)

## Snitt
- [ ] **Snitt 1: Git-prosesser og miljø.**
  - Rød regresjonstest først: `git commit -a` med maskinsti skal stoppes av `pre-commit` (F1, kom inn med FOM-17 snitt 2).
  - `GitRunner` får en eksplisitt miljøpolicy som sum-type, slik at `guard --git staged` beholder hookens `GIT_INDEX_FILE` mens `gate` og `merge` fortsatt renser.
  - Git-gulvet feiler lukket ved git-feil, og gitlink kjennes igjen eksplisitt (R1).
  - `fate init` skiller «ikke satt» fra feil (R8).
  - Testhjelperne renser git-miljøet (R6) og bruker bare binæren fra samme build (R7).
- [ ] **Snitt 2: Live-innlasting og stale-vern.**
  - Avtrykket regnes av de samme bytene som valideres (R4).
  - `busy` i FateMonitor står til innlastingen er ferdig (F2).
  - `RepoWatcher` sier fra når den ikke kan starte, og stopper ved `deinit` (R5).
- [ ] **Snitt 3: Robust lesing og utdata.**
  - `walk` følger ikke symlenker til kataloger (R3).
  - TUI-en og Mermaid renser kontrolltegn og linjeskift fra plan-innhold (R2, del 1).
- [ ] **Snitt 4: Sum-typer ved grensen.**
  - `NodeValidation` og `FileCheck` som valid|invalid (D1).
  - Grafutfallet i `CheckReport` som enum (D2).
  - Typet `InitReport` (D5).
  - `message` på `ScanError` og `TransitionError` (D6).
  - Ingen tvungen utpakking på `node!`.

## Definition of Done
- [ ] Hvert snitt er én gren fra master, kontrollert av revisor og merget lokalt med `fate merge`. Der snittet retter en feil (F1, F2, R3, R4), kommer en rød test først.
- [ ] Hvert snitt har en PR for CI og Aikido, åpnet når eieren sier fra. PR-en merges aldri med knappen på GitHub, men lukkes ved at master med de samme commitene pushes etter `fate merge`.
- [ ] `swift test` og `fate check plan` er grønne, og `swift build` gir ingen nye advarsler.
- [ ] Ingen endring i `Guard/Shell*` (FOM-18) og ingen nye maskinstier.
- [ ] Dokumentasjonen er bare oppdatert der atferden endres (kommentaren i `pre-commit` og `docs/kontrollflyt-5-lag.md` ved behov).
