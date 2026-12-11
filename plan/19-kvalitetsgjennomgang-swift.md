---
id: FOM-19
title: "Kvalitetsgjennomgang av Swift-koden: git-miljø, stale-vern, robust lesing og sum-typer"
level: tactical
status: active
approved: true
depends_on: ["FOM-17"]
tools: ["read", "edit", "bash"]
---

# FOM-19 · Kvalitetsgjennomgang av Swift-koden

> Oppfølgingsnode fra den uavhengige gjennomgangen av Swift-koden 10. desember 2026.

## Mål
Rette funnene med avgjort løsning fra gjennomgangen, ett tema per fate-snitt. Funn som krever beslutning, følges opp i egne issues og er utenfor denne noden:
- CI og L5 (vardaasen/fate-of-man#15)
- feltvern på godkjente noder (vardaasen/fate-of-man#16)
- `title` i skjemaet (vardaasen/fate-of-man#17)
- bibliotekmålet `FateCLI` (vardaasen/fate-of-man#18)
- harness som type (vardaasen/fate-of-man#19)
- `cat-file --batch` og tidsvinduet i `fate merge` (vardaasen/fate-of-man#20)

## Snitt
- [x] **Snitt 1: Git-prosesser og miljø.**
  - [x] Rød regresjonstest først: `git commit -a` med maskinsti skal stoppes av `pre-commit` (F1, kom inn med FOM-17 snitt 2).
  - [x] `GitRunner` får en eksplisitt miljøpolicy som sum-type, slik at `guard --git staged` beholder hookens `GIT_INDEX_FILE` mens `gate` og `merge` fortsatt renser.
  - [x] fate-gulvet feiler lukket ved git-feil, og gitlink kjennes igjen eksplisitt (R1).
  - [x] `fate init` skiller «ikke satt» fra feil (R8).
  - [x] Testhjelperne renser git-miljøet (R6) og bruker bare binæren fra samme build (R7).
  - [x] Gjenoppretter DoD i FOM-08 (pre-commit stopper maskinstier) for `git add`+`commit`, `commit -a`
    og `commit -- <sti>`.
  - README kontrollert: ingen endring.
- [x] **Snitt 2: Live-innlasting og stale-vern.**
  - [x] Avtrykket regnes av de samme bytene som valideres (R4).
  - [x] `busy` i FateMonitor står til innlastingen er ferdig (F2).
  - [x] `RepoWatcher` sier fra når den ikke kan starte, og stopper ved `deinit` (R5).
  - [x] TUI-en har samme vern (samme feil som F2, funnet i den uavhengige kontrollen).
  - README kontrollert: ingen endring.
- [x] **Snitt 3: Robust lesing og utdata.**
  - [x] `walk` følger ikke symlenker til kataloger (R3).
  - [x] TUI-en og Mermaid renser kontrolltegn og linjeskift fra plan-innhold (R2, del 1).
  - README kontrollert: ingen endring.
- [x] **Snitt 4: Sum-typer ved grensen.**
  - [x] `NodeValidation` og `FileCheck` som valid|invalid (D1).
  - [x] Grafutfallet i `CheckReport` som enum (D2).
  - [x] Typet `InitReport` (D5).
  - [x] `message` på `ScanError` og `TransitionError` (D6).
  - [x] Ingen tvungen utpakking på `node!`.
  - README kontrollert: ingen endring.
- [x] **Snitt 5: Dokumentasjon i takt med koden.**
  - [x] README.md skrives om etter dagens tilstand: hva Fate of Man er, installasjon, `fate`-kommandoene,
    FateMonitor, `fate gate`/`fate merge` og isolasjonen med Tart (lenke til pool/isolation/tart/).
    Status-avsnittet om «Fase 0» fjernes.
  - [x] Forslag til ordbruk i docs/begreper.md: begreper der repoet snevrer inn et vanlig ord og agenten
    handler på det (node, front, myk regel/hard port, menneske-godkjenning, grensekontroll,
    agent-gren, pool, profil, pekerfil), får entydige navn. Vurder å bruke identifikatorene fra koden
    og JSON (`hard_port`, `myk_regel`, `executable`, `PlanNode`) som begrepene. Presise faguttrykk
    (poset, Hasse-kant, transitiv reduksjon, avhengighet) beholdes. fate-snittet leverer forslaget som
    en tabell. fate-eier bestemmer før noe døpes om.
  - [x] Liste over issues som er løst (#1, #5, #7 og #10 er kandidater), kontrollert mot koden og
    nodene, med forslag til avsluttende kommentar. fate-eier lukker dem.
  - [x] Notat i FOM-07, FOM-08 og FOM-12: DoD-punkter som er endret av ADR-005 eller FOM-17 (fate-gulvet er
    myk_regel, filverktøy-matchere er nok per harness, og regresjonen ved `git commit -a` rettes i
    FOM-19 snitt 1). Status og approved røres ikke.
  - README skrevet om (7c0e69d).

## Definition of Done
- [x] Hvert fate-snitt er én fate-agentgren fra master, kontrollert av en uavhengig agent og merget lokalt med `fate merge`. Der fate-snittet retter en feil (F1, F2, R3, R4), kommer en rød test først.
- [ ] Hvert fate-snitt har en PR for CI og Aikido, åpnet når fate-eier sier fra. PR-en merges aldri med knappen på GitHub, men lukkes ved at master med de samme commitene pushes etter `fate merge`.
- [x] `swift test` og `fate check plan` er grønne, og `swift build` gir ingen nye advarsler.
- [x] Ingen endring i `Guard/Shell*` (FOM-18) og ingen nye maskinstier.
- [x] README.md er kontrollert i hvert fate-snitt og oppdatert der fate-snittet endrer noe brukeren ser.
- [x] Dokumentasjonen er bare oppdatert der atferden endres (kommentaren i `pre-commit` og `docs/kontrollflyt-5-lag.md` ved behov).

## Notat
### Avslutning (2026-12-11)
- **PR-punktet i DoD er ikke oppfylt.** Ingen av snittene fikk PR, fordi ingen spurte fate-eier før `fate merge`. CI (`fate.yml`) kjørte på hver push av master etter merge, og alle kjøringene var grønne. Aikido kjørte ikke og er ikke installert på repoet. Fra neste node åpnes PR før `fate merge`.
- `swift build` i en ny byggekatalog gir 0 advarsler på f9ae9c9. `swift test` gir 297 tester i 41 suiter, alle grønne.
- Ingen endring i `Guard/Shell*` mellom 18d9a4a og f9ae9c9.
- Funn utenfor snittene ligger i #21 (git-miljø), #22 (hjelp og man-side) og #23 (ordbruk i koden).
