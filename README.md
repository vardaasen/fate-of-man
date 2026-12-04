# Fate of Man

> *Kontrollpanel, verktøy-pool og typet kontrollflyt for agentisk koding på macOS.*  
> *(Oppkalt etter Arjen Lucassens Star One / Terminator — mennesket beholder styringen over agentene.)*

## Visjon
**Fate of Man** kombinerer tre ting over én felles Swift 6-kjerne (`FateCore`):
1. **Kunnskaps- og verktøy-pool (`docs/` + `pool/`):** 5-lags kontrollflyt-rammeverk, 6 miljøer/standarder (AAIF `AGENTS.md`, `agentskills.io`, OWASP Agentic, SDD, Context Engineering, Typestate/OCap/Alloy), samt kuraterte, portable maler og skills.
2. **Strategisk og taktisk planleggingsmotor (`plan/`):** Markdown-noder med streng YAML-frontmatter (`depends_on`, `status`, `level`, `approved`; se [skjemaet](./docs/schema/plan-node.md)) som automatisk beregner **fronten** (Eligible/Executable) og genererer et **Hasse-diagram** (transitiv reduksjon) uten manuell drift.
3. **Grensesnitt tilpasset Rex + Nushell på macOS.** Spesifikasjonen kommer før implementasjonen:
   - **Fase 1:** Dokumentasjon (5-lags modell og begreper), formelt frontmatter-skjema og kuratert `pool/`. Dette skal være ferdig og godkjent før det skrives kode.
   - **Fase 2:** `FateCore` + `fate` CLI som implementerer skjemaet (strukturert JSON-output for Nushell + skrivebeskyttet 5-lags skanner).
   - **Fase 3:** Lett native **macOS float/hide toolbar-monitor** (`FateMonitor` i SwiftUI), **TUI-flate i en Rex-pane** med global detektor, og `fate init` for 10-sekunders bootstrap av nye repoer.

## Status
- **Fase 0 (Bootstrap):** Etablert med minimal 5-filers kontrakt (`AGENTS.md`, tynne pekerfiler uten duplisering, research-grunnlag i `docs/research/` og første frontmatter-noder i `plan/`).
- Se [`AGENTS.md`](./AGENTS.md) for gjeldende stopp-port og invarianter.
