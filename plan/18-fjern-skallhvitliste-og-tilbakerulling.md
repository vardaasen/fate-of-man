---
id: FOM-18
title: "Fjern skall-hvitlisten og tilbakerullingen fra FOM-12 Snitt 1"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-17"]
tools: ["read", "edit", "bash"]
---

# FOM-18 · Fjern skall-hvitlisten og tilbakerullingen fra FOM-12 Snitt 1

> Oppfølgingsnode fra ADR-005 (FOM-15, issue vardaasen/fate-of-man#7).

## Mål
Når grensekontrollen (`FOM-16`) og lokal OS-isolasjon (`FOM-17`) er på plass og verifisert, skal den midlertidige skall-hvitlisten og `PostToolUse`-tilbakerullingen fra FOM-12 Snitt 1 fjernes slik at kodebasen ikke bærer to ulike sikkerhetsmodeller og unødvendig kompleksitet:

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

## Definition of Done
- [ ] `ShellAllowlist.swift`, `ShellPolicy.swift`, `ShellAudit.swift` og `ShellGuardTests.swift` er slettet, og `.shell`-sporet er fjernet fra `GuardRequest`, `GuardEngine`, `HarnessAdapter` og `ClaudeCodeAdapter`.
- [ ] `.claude/settings.json` og `pool/hooks/settings.fate-guard.example.json` matcher bare filverktøyene (`Edit|Write|MultiEdit|NotebookEdit`) uten `PostToolUse`.
- [ ] Alle tester for filverktøy-portene i Claude Code, `agy` og Copilot og for grensekontrollen er grønne.
- [ ] `docs/kontrollflyt-5-lag.md` og `pool/hooks/README.md` har ingen gjenværende omtale av skall-hvitlisten eller `.git/fate-guard/`, og `fate scan` har ingen nye `_Avoid_`-treff.
- [ ] `swift test` og `fate check plan` er grønne.
