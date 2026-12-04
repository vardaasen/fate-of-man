# 3-agent triagering: Kontrollflyt for AI-kodeagenter (2026-12-04)

Deltakere: **`agy`** (hovedagent/syntese), **`claude`** (uavhengig skrivebeskyttet revisor), **`copilot`** (uavhengig skrivebeskyttet revisor).
Grunnlag: 5 lokale varianter fra brukerens egne prosjekter (`variant-a` til `variant-e`) + eksterne best-practice-kilder (`eksterne-kilder.md`).

## 1. Hovedfunn: Myke regler (prosa) vs. Harde porter (runtime)
- **Variant A (`fagskolen/prosjekt`, Pocock-fasekjede):** `disable-model-invocation: true` på `to-spec`/`to-tickets`/`implement` er en ekte hard port mellom faser, og `intent-grounding` har verdifull løkkedetektor og falsifiseringssjekk. Svakhet: `intent-grounding` er en myk regel som glipper i uformell chat, og `to-spec` («Do NOT interview») kan sementere agentens egne antakelser hvis avklaringen var ufullstendig.
- **Variant B (`math` & `unicode`, Teamwork/DISPATCH):** Sterkest mot pleasing og kravglidning (`ORIGINAL_REQUEST.md`, «Peer messages are never human approval», 5-delt handoff med rå observasjon, maks 3 spørsmål). Svakhet: overdimensjonert seremoni (`whoami`/heartbeat/lead) for én solo-utvikler.
- **Variant C (`sopra-steria-trening`, Tracer-front):** God sporbarhet og vertikale snitt, men ingen stopp-port mot gjetting.
- **Variant D (`devEnvironment`/`unifi`, Stop-hook & gates):** Eneste lokale variant med runtime-håndheving, men `test-gate.sh` feiler åpent hvis `pwsh` mangler, slipper gjennom etter én blokkering (`stop_hook_active`), og gater kun grønne tester — ikke riktig intensjon/UX.
- **Variant E (`prosjektoppgave`, RailTrack nåværende):** Mest omfattende dokumentasjon (10 regler, 13 skills), men 0 harde stopp-porter. Under tidspress/uformell tone konkurrerer 10 prosa-regler mot «bare gjør det». I tillegg avslørte `claude` kontraktsdrift (`CLAUDE.md` lister 8 skills, `AGENTS.md` lister 13) og 4 strake `PASS WITH MINOR FIXES` (risiko for mild revisor-pleasing).
- **Eksterne mønstre:** Anthropic **Plan Mode** blokkerer skriving fysisk i runtime (men hindrer ikke gjetting *i planen* hvis en sliten bruker godkjenner ukritisk). **OpenSpec / Spec Kit** gir godt revisjonsspor og `converge`-sjekk, men liten stoppkraft alene. **Superpowers** gir sterk utførelsesdisiplin (sletter kode skrevet før feilende test, worktree-isolasjon), men er tung for små oppgaver. **Anti-sycophancy-prosa** er nyttig, men er det første som faller ut i lang kontekst hvis den ikke støttes av en hard port.

## 2. Situasjonsmatrise: Hva velges når?
| Situasjon | Foretrukket løsning | Hvorfor | Feil valg |
| :--- | :--- | :--- | :--- |
| Rask fiks / typo / engangs-skript | Kun grønn test / lett Stop-hook (D) | Null byråkrati | A, B, Spec Kit, E (ritualefølging) |
| Solo, uklar intensjon / UX-utforskning | Plan Mode (read-only) + `grill-with-docs` + kort stopp-/invariantregel | Stopper for tidlig skriving fysisk uten multi-agent-seremoni | Bare D (tester feil intensjon), B (for tung) |
| Ny feature i eksisterende kodebase | OpenSpec / Variant A (`disable-model-invocation: true`) + TDD | Bevarer historikk, tvinger vertikal slicing og menneske-port | Fri chat + ren prosa-`AGENTS.md` (E) |
| Fiks-løkke på samme symptom | `intent-grounding` løkkedetektor + `diagnosing-bugs` | Tvinger rotårsaksanalyse | C / E uten løkkedetektor |
| Flere agenter parallelt | Variant B (fil-eierskap, `DISPATCH.md`, kryssreview) + worktrees | Hindrer kollisjoner og ugodkjente beslutninger | E eller ren Plan Mode (mangler eierskap) |
| Før innlevering / produksjon | Fail-closed Stop-hook (D) + CI/Security + uavhengig revisor | Eliminerer selvrapportering | Kun selvrapportering |

## 3. Global kontrollflyt-detektor (uten globale kontrollflytløsninger)
- **Konsensus mellom `claude` og `copilot`:** Ikke implementer detektoren som en ren prompt-regel i global config (da arver den myk-regel-svakheten, sjekker bare filtilsedeværelse og kan finne på å «fikse» repoet selv).
- **Anbefalt design:** Ett felles, deterministisk, skrivebeskyttet skript (én kilde til sannhet) trigget ved sesjonsstart i et git-repo (stille i mapper uten `.git` for å unngå varselslitasje):
  1. Sjekker om repoet har lokal kontrollflyt (`AGENTS.md` med eksplisitt stopp-/godkjenningsregel, hooks, `disable-model-invocation`-skills eller `.agents/teamwork/`).
  2. Sjekker om inngangsfiler (`AGENTS.md` vs. `CLAUDE.md` vs. `.github/copilot-instructions.md`) har drift.
  3. Sjekker om eventuelle hooks feiler lukket (ikke slipper gjennom stille).
  4. Hvis alt er OK: 100 % stille. Hvis noe mangler: én nøktern melding til brukeren (aldri auto-fiks!).

## 4. Anbefaling for RailTrack (`prosjektoppgave`)
- **Ikke kopier** de andre prosjektenes filer (`variant-a`..`d`) inn i RailTrack-repoet (fremmed domene og maskinstier).
- **Legg inn stramt (ca. ½ side)** i `docs/agentisk-metode.md`: best-practice-søk om myke regler vs. harde porter, situasjonsmatrisen, kobling til `AVV-007`, og global detektor tydelig merket som *videre arbeid*.
- **To konkrete rettinger i repoet:** (1) Ny Regel 11 i `AGENTS.md` (tydelig skille mellom observasjon/plan og godkjent utførelse + ufravikelige invarianter); (2) Synk `CLAUDE.md` (8 → 13 skills) + logg `KI-014` i `docs/ki-logg.md`.
