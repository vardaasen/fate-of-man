# Eksterne best-practice-kilder for agent-kontrollflyt (innsamlet 2026-12-04)

Dette notatet samler dokumenterte eksterne mønstre (2025–2026) som supplering til brukerens egne fem lokale varianter (`variant-a` til `variant-e`) før 3-agent triagering (`agy`, `claude`, `copilot`).

## 1. Spec-Driven Development (SDD) — tre hovedretninger
- **OpenSpec:** Lettvekts spesifikasjonslag som sporer *hva* som skal endres per feature (`proposal.md`, `specs/`, `design.md`, `tasks.md` under `openspec/changes/<name>/`). Fokus på livssyklus (`explore → propose → apply → archive`) og å hindre *intent drift* og *scope creep*.
- **GitHub Spec Kit:** Komplett verktøykasse forankret i en prosjekt-konstitusjon (`constitution`) + `spec.md`, `plan.md`, `tasks.md` + avsluttende `converge`-fase som re-verifiserer kode mot krav.
- **Superpowers (obra):** Utførelsesdisiplin og skills-rammeverk: Sokratisk idémyldring → worktree-isolasjon → detaljert mikroplan → streng TDD (produksjonskode før feilende test slettes) → kodegjennomgang.
- **Kombimønster i praksis:** Mange team stabler *OpenSpec/Spec Kit* (beslutningshistorikk og kontrollplan) med *Superpowers* (utførelsesdisiplin).

## 2. Harness-native read-only «Plan Mode» + redigerbar plan (Anthropic Claude Code best practices)
- **Explore → Plan → Review → Implement:** I Plan Mode (`claude --permission-mode plan`, `Shift+Tab`, `/plan`) er skriveverktøy **fysisk blokkert** i runtime — agenten *kan* ikke redigere filer før brukeren har godkjent (og eventuelt redigert planen direkte i `$EDITOR` via `Ctrl+G`).
- **Styrke:** Fysisk håndhevet av harnessen (ikke bare høflige ord i en prompt som modellen kan glemme under press!).
- **Kombinasjon med Deny-regler og Hooks:** `.claude/settings.json` / `.github/hooks/` kan hardblokkere bestemte stier/handlinger og stoppe avslutning hvis tester/porter feiler.

## 3. Governance-as-Code i `AGENTS.md` + Anti-Sycophancy-protokoller
- **Staged Protocol i `AGENTS.md`:** Tydelig skille mellom `Fase 1: Utforskning & Plan [STOPP — vent på godkjenning]`, `Fase 2: Utførelse`, `Fase 3: Verifisering`.
- **Grense-matrise (`Always` / `Ask First` / `Never`):** Eksplisitte tillatelsesnivåer i `AGENTS.md` reduserer gjetting.
- **Anti-Sycophancy (`Evidence-Over-Agreement` & `Opinion-Reversal Guard`):** Motvirker at agenten ukritisk sier «Flott poeng!» eller snur på korrekte faglige vurderinger uten ny empirisk dokumentasjon (feilende test/kodebevis).
- **Fail-Closed Verification Loops:** Aldri stol på selv-rapportering — krev kjørende test-/lint-gate.

## 4. Sentralt forskningsfunn: Soft prompt-regler vs. Harde runtime-porter
En gjennomgående innsikt på tvers av 2025–2026-litteraturen er skillet mellom:
- **Myke regler (prose i `AGENTS.md`):** Lette å sette opp og portable på tvers av harnesser, men bryter sammen under tidspress, lang kontekst eller når brukeren skriver i uformell diskusjonstone (slik vi nettopp opplevde i RailTrack!).
- **Harde porter (Plan Mode read-only, `disable-model-invocation: true`, Stop-hooks, file-ownership/worktrees, `DISPATCH.md`):** Fysisk vanskeligere å omgå, men har høyere oppstarts- og koordineringskostnad.
