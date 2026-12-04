# Standarder, miljøer og 5-lags kontrollflyt for AI-kodeagenter (2026-12-04)

## 1. Forensisk funn: Når oppsto skills-drift i RailTrack?
- **`0ee5e6c` (2026-11-30 13:28):** 8 prosjektskills ble lagt til i `.agents/skills/` og listet i både `AGENTS.md` og `CLAUDE.md`. `.github/copilot-instructions.md` pekte kun til katalogen uten å duplisere listen.
- **`8631eb8` (2026-12-03 05:30):** 5 nye skills ble lagt til (`grill-with-docs`, `research`, `diagnosing-bugs`, `improve-codebase-architecture`, `java-ddd-vaadin` → totalt 13) og oppdatert i `AGENTS.md` + `docs/agentisk-metode.md`, men den dupliserte listen i `CLAUDE.md` ble stående på 8.
- **Rotårsak:** Brudd på *Single Source of Truth* — en tynn pekerfil (`CLAUDE.md`) dupliserte en liste den ikke eide.

## 2. Hvorfor «enten/eller» var feil: De 5 ortogonale kontroll-lagene
Ulike løsninger konkurrerer ikke nødvendigvis; de regulerer ulike feilmoder:
1. **Lag 1 — Intensjon & Invarianter** (*Hva skal bygges, og hva er ufravikelig forbudt?*) → `ORIGINAL_REQUEST.md`, SDD (`OpenSpec`/`Spec Kit`), `grill-with-docs`.
2. **Lag 2 — Fase- og godkjenningsport** (*Når får agenten skrive?*) → Read-only `Plan Mode`, `disable-model-invocation: true`, HumanLayer **RPI** (*Research → Plan → Implement* i separate sesjoner).
3. **Lag 3 — Arbeidspakke- og avhengighetslag** (*I hvilken rekkefølge, og hvordan overlever tilstand mellom sesjoner?*) → `to-tickets` (`Blocked by`), Steve Yegges **Beads** (`bd ready` / *Landing the Plane*), `DISPATCH.md`.
4. **Lag 4 — Deterministisk runtime- og sikkerhetsport** (*Hva er fysisk blokkert uansett hva LLM-en «tror»?*) → `PreToolUse` / fail-closed `Stop`-hooks, **OPA/Rego**, **AWS Cedar**, OWASP Agentic (`ASI02`/`ASI05`).
5. **Lag 5 — Uavhengig verifikasjon** (*Stemmer både teknikk og intensjon?*) → TDD (`Superpowers`), uavhengig kryssmodell-revisjon uten delt historikk, `Spec Kit converge`.

## 3. Standardiseringsbevegelser (2025–2026)
- **Linux Foundation — Agentic AI Foundation (AAIF):** Nøytralt hjem for `AGENTS.md`, `agentskills.io` (`SKILL.md` — progressive disclosure, Apache 2.0) og `MCP`.
- **OWASP Top 10 for Agentic Applications:** `ASI02` (Tool Misuse) og `ASI05` (Unexpected Code Execution) driver krav om deterministisk avskjæring foran tool calls.
- **Policy-as-Code:** OPA (Rego) og AWS Cedar som ekstern autorisasjonsmotor bak `PreToolUse`-hooks.

## 4. De 6 distinkte miljøene / skoleretningene
1. **Spec-Driven Development (SDD):** Thoughtworks / Birgitta Böckeler (`martinfowler.com` — *Spec-First / Spec-Anchored / Spec-As-Source*), GitHub Spec Kit, Amazon Kiro, OpenSpec, Tessl, BMAD-METHOD.
2. **Context Engineering & Komprimering:** HumanLayer (Dex Horthy — *Frequent Intentional Compaction*, RPI-løkka, «The Dumb Zone»), Andrej Karpathy, Sourcegraph Amp.
3. **Graf-minne & Utviklerhåndverk:** Steve Yegge (*Beads*, *Landing the Plane*), Matt Pocock (skills + tracer bullets + `disable-model-invocation`), Jesse Vincent (*Superpowers*).
4. **Harness-Runtime & AppSec Policy:** Claude Code Hooks (`PreToolUse`/`Stop`/Plan Mode), OWASP Agentic, OPA/Cedar, NeMo Guardrails (Colang), OpenAI Codex approval policies.
5. **Tilstandsmaskin- & Orkestrerings-miljøet:** LangGraph (`interrupt()` + checkpoints), Temporal (Durable Execution), CrewAI Flows, Mastra.
6. **Multi-Agent Koordinering:** Teamwork/Dispatch (`math`/`unicode`), Gas Town, AutoGen/Magentic, Agent Teams/Swarms (fil-eierskap, formelle handoffs, uavhengig kryssreview).
