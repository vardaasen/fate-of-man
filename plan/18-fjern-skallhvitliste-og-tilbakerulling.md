---
id: FOM-18
title: "Fjern skall-hvitlisten og tilbakerullingen fra FOM-12 Snitt 1"
level: tactical
status: backlog
approved: true
depends_on: ["FOM-17"]
tools: ["read", "edit", "bash"]
---

# FOM-18 · Fjern skall-hvitlisten og tilbakerullingen fra FOM-12 Snitt 1

> Oppfølgingsnode fra ADR-005 (FOM-15, issue vardaasen/fate-of-man#7).

## Mål
Når `fate gate` (`FOM-16`) og fate-isolasjon (`FOM-17`) er på plass og verifisert, skal den midlertidige skall-hvitlisten og `PostToolUse`-tilbakerullingen fra FOM-12 Snitt 1 fjernes slik at kodebasen ikke bærer to ulike sikkerhetsmodeller og unødvendig kompleksitet:

1. **Fjerne skallkode og skalltester i `FateCore`:**
   - `Sources/FateCore/Guard/ShellAllowlist.swift`
   - `Sources/FateCore/Guard/ShellPolicy.swift`
   - `Sources/FateCore/Guard/ShellAudit.swift`
   - `Tests/FateCoreTests/ShellGuardTests.swift`
2. **Forenkle `Guard`-kjernen og `ClaudeCodeAdapter`:**
   - Fjern `.shell`-sporet (`ShellCommand`, `GuardPhase`, `GuardAction.shell`) fra `GuardRequest.swift`, `GuardEngine.swift`, `HarnessAdapter.swift` og `ClaudeCodeAdapter.swift`.
   - Behold hele `PreToolUse`-porten for filverktøyene uendret i Claude Code, `agy` og Copilot.
3. **Rydde Claude Code-koblingen:**
   - Fjern `Bash` fra `PreToolUse`-matcheren og fjern `PostToolUse`-blokken i `.claude/settings.json` og `pool/hooks/settings.fate-guard.example.json`.
   - Oppdater kommentarer i `pool/hooks/fate-guard-claude.sh` og fjern omtalen av skall-hvitliste og `.git/fate-guard/`-øyeblikksbilder i `docs/kontrollflyt-5-lag.md` og `pool/hooks/README.md`.
4. **`fate scan` for Claude Code:** `Scanner.swift` krever i dag `PostToolUse` på `Bash` for at Claude Code-raden skal bli `hard_port`. Kravet fjernes, slik at Claude Code vurderes som `agy` og Copilot: filverktøy-matcherne er nok for raden. Uten dette blir raden svakere i `fate scan` når koblingen i punkt 3 fjernes.

## Snitt
- [x] **Snitt 1: Koblingen og skanneren.** Punkt 4 og punkt 3 sammen, med skannertestene først, slik at `fate scan` aldri er rød underveis. Etter dette snittet sender ikke Claude Code lenger `Bash` til `fate guard`.
  - [x] Skannertestene først: Claude Code-raden gir `hard_port` med filverktøy-matcherne alene, på samme vilkår som `agy` og Copilot.
  - [x] `Scanner.swift` krever ikke lenger `PostToolUse` på `Bash`.
  - [x] `Bash` og `PostToolUse` er fjernet fra `.claude/settings.json` og `pool/hooks/settings.fate-guard.example.json`. Profilene kopierer eksempelfilen og trengte ingen egen endring.
  - README kontrollert: ingen endring.
- [ ] **Snitt 2: Skallkoden og dokumentasjonen.** Punkt 1, punkt 2 og omtalen i dokumentene fra punkt 3. Også `docs/begreper.md` og AGENTS.md der skallvakten nevnes, og «Midlertidig skallvakt i Claude Code (fjernes i FOM-18)» i `docs/kontrollflyt-5-lag.md`.
  - CI kjører push-utløseren bare på master (fate-eiers beslutning, FOM-18 snitt 1).

## Definition of Done
- [ ] `ShellAllowlist.swift`, `ShellPolicy.swift`, `ShellAudit.swift` og `ShellGuardTests.swift` er slettet, og `.shell`-sporet er fjernet fra `GuardRequest`, `GuardEngine`, `HarnessAdapter` og `ClaudeCodeAdapter`.
- [ ] `.claude/settings.json` og `pool/hooks/settings.fate-guard.example.json` matcher bare filverktøyene (`Edit|Write|MultiEdit|NotebookEdit`) uten `PostToolUse`.
- [ ] `fate scan` gir Claude Code-raden `hard_port` med filverktøy-matcherne alene, på samme vilkår som `agy` og Copilot, med tester.
- [ ] Alle tester for filverktøy-portene i Claude Code, `agy` og Copilot og for `fate gate` er grønne.
- [ ] `docs/kontrollflyt-5-lag.md` og `pool/hooks/README.md` har ingen gjenværende omtale av skall-hvitlisten eller `.git/fate-guard/`, og `fate scan` har ingen nye `_Avoid_`-treff.
- [ ] `swift test` og `fate check plan` er grønne.
