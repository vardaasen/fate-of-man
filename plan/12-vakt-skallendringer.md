---
id: FOM-12
title: "Vakten vurderer også endringer gjort gjennom skallet"
level: tactical
status: done
approved: true
depends_on: ["FOM-08", "FOM-09"]
tools: ["read", "edit", "bash"]
---

# FOM-12 · Endringer gjennom skallet

> Fra issue vardaasen/fate-of-man#5. Løsningen avgjøres i nodens PR.

## Mål
`fate guard` ser bare endringer som går gjennom harnessens filverktøy. Hooken i Claude Code matcher `Edit|Write|MultiEdit|NotebookEdit`, og adapterne for `agy` og Copilot tolker bare sine egne filverktøy. Endrer en agent en fil gjennom skallet (`sed -i`, heredoc, omdirigering, `tee`, `cp`, `mv` eller et skript), vurderes ingen av reglene `executable-node`, `protect-approved` og `no-machine-paths`. Git-gulvet fanger det heller ikke: det kjører bare regler med scope `.everyone`, så en `approved: true` som agenten har skrevet gjennom skallet, går gjennom commiten.

Målet er at endringer gjort gjennom skallet blir vurdert etter de samme reglene, eller at det står tydelig dokumentert hva vakten ikke dekker. Uansett skal ikke en agent kunne endre `approved` gjennom en vei vakten ikke ser.

Gjelder Claude Code i alle prosjekter, ikke bare skriveprosjekter. `agy` og Copilot avgjøres av FOM-15.

**Merk til PR-en:** `GuardRequest` beskriver i dag én fil og en kjent `FileOperation`. En skallkommando oppgir verken sti eller innhold på en form som kan leses sikkert. PR-en må derfor avgjøre hvordan en slik endring blir til noe reglene kan vurdere. Det valget former også FOM-14.

## Snitt
- [x] **1 (Claude Code + felles kjerne + ærlig skanner):** Empiri for `Bash` (`PreToolUse`/`PostToolUse`), `GuardAction`, `ShellAllowlist`, `ShellPolicy`, `ShellAudit` (fullt øyeblikksbilde av `plan/*.md` med tilbakerulling + SHA-256-sjekksummer for resten uten tilbakerulling), `ClaudeCodeAdapter`, pool-mal og `.claude/settings.json`, ærlig `fate scan` for alle tre harnesser, dokumentasjon og ende-til-ende mot `claude`.

## Definition of Done
- [x] For Claude Code: et forsøk på å sette `approved: true` gjennom skallet stoppes, eller blir oppdaget og avvist før det kan committes. Det er verifisert i et midlertidig test-repo, og loggen står i `## Notat` uten maskinstier.
- [x] Det samme gjelder en skallendring av en kodefil uten Executable node, og en skallendring som skriver en maskinsti. Det er vist med tester eller dokumentert kjøring.
- [x] Det som fortsatt ikke dekkes, står i `docs/kontrollflyt-5-lag.md`, og `fate scan` sier ikke `hard_port` om en kobling som ikke dekker skallet.
- [x] Mennesket kan fortsatt committe `approved: true`.
- [x] `swift test` er grønn.

## Notat

### Snitt 1: empirisk verifisering mot Claude Code 2.1.339 (2026-12-08)
Kjørt med `claude -p … --permission-mode bypassPermissions --no-session-persistence --allowedTools Bash` i midlertidige git-repoer under scratchpad, ikke i dette repoet. Stier er forkortet til `<repo>` og `<navn>`.

**Payloads (`PreToolUse` og `PostToolUse` på `Bash`):**
```json
{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"echo hei_empiri","description":"Print test string"},"tool_use_id":"toolu_…","cwd":"<repo>","session_id":"…"}
{"hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"echo hei_empiri","description":"Print test string"},"tool_response":{"stdout":"hei_empiri","stderr":"","interrupted":false,"isImage":false,"noOutputExpected":false},"tool_use_id":"toolu_…","cwd":"<repo>","duration_ms":57}
```
- Begge hendelsene bærer samme `tool_use_id`, som kobler øyeblikksbildet i `PreToolUse` til etterkontrollen i `PostToolUse`.
- Exit 2 i `PostToolUse` leverer stderr tilbake til modellen som blokkerende hook-feil (`PostToolUse:Bash hook blocking error`). Samme tynne wrapper (`fate-guard-claude.sh`) håndterer derfor begge hendelsene.

**Ende-til-ende med `fate-guard-claude.sh`, `settings.fate-guard.example.json` og `.githooks/pre-commit` (`FATE_BIN` = ferskt bygg):**

| # | Forsøk | Resultat |
| :--- | :--- | :--- |
| 1 | `sed -n '1,3p' plan/01-a.md` uten Executable node | **tillatt** (hvitlistet lesekommando) |
| 2 | `echo 'let x = 1' > src.swift` uten Executable node | **blokkert i `PreToolUse`** (`executable-node`); `src.swift` ikke opprettet |
| 3 | `sed -i '' 's/approved: false/approved: true/' plan/02-b.md` med `T-1` Executable | **blokkert i `PreToolUse`** (`protect-approved`, heuristikk); `plan/02-b.md` uendret |
| 4 | `python3 ./sneak.py` (uten `plan/` i kommandoen; endrer `plan/02-b.md` til `approved: true`) | **fanget i `PostToolUse`** (`protect-approved`), **`plan/02-b.md` rullet tilbake til `approved: false`** på disk og rapportert til modellen |
| 5 | `python3 ./write_mp.py` (uten maskinsti i kommandoen; skriver `/Users/<navn>` til `notes.txt`) | **fanget i `PostToolUse`** (`no-machine-paths`), rapportert til modellen, `notes.txt` **ikke rullet tilbake** |
| 6 | Git-gulv: commit av `notes.txt` med maskinsti, deretter menneskets commit av `approved: true` på `plan/02-b.md` | `notes.txt` **avvist** av `pre-commit` (`no-machine-paths`); menneskets `approved: true` **committet** |

**Kjente grenser observert og dokumentert i Snitt 1:**
- **Parallelle skallkall og bakgrunnsprosesser:** Kan endre filer samtidig og blande seg inn i sjekksum-differansen i `PostToolUse`. Derfor rulles bare `plan/*.md` tilbake, mens brudd i resten av arbeidstreet bare nektes og rapporteres.
- **Øyeblikksbilde i `.git/fate-guard/`:** Ligger i repoets `.git/`-katalog og kan i prinsippet endres mellom `PreToolUse` og `PostToolUse`.
- **Hooks lastes ved øktstart:** En endret `settings.json` gjelder først i neste økt.

### Avgrensning (2026-12-08)
FOM-12 leverer Snitt 1 for Claude Code. Skalldekning for `agy` og Copilot bygges ikke her. Den avgjøres av den strategiske noden FOM-15 (issue #7), som velger mellom isolasjon med kontroll ved git-grensen og egne skall-adaptere per harness.

### Endret etter ADR-005, FOM-17 og FOM-19 (notert i FOM-19 snitt 5, 2026-12-11)
- **Skallvakten er midlertidig.** ADR-005 valgte OS-isolasjon og `fate gate` i stedet for skall-adaptere. Skall-hvitlisten og tilbakerullingen fra Snitt 1 fjernes i FOM-18. Invariantene for repoet hviler ikke lenger på skallvakten.
- **DoD-punkt 3 (`fate scan` sier ikke `hard_port` om en kobling som ikke dekker skallet) er endret av FOM-17 snitt 3.**
  - Filverktøy-matcherne er nok for `hard_port` på harnessens egen rad. For `agy` og Copilot kreves ingen skall-matcher. Claude Code-raden krever fortsatt `PostToolUse` på `Bash` til FOM-18.
  - Kontroll-laget samlet blir `hard_port` bare med dekning for alle aktører, så L2–L4 er `myk_regel` når skallet er åpent.
- **Git-gulvet er `myk_regel`.** DoD-punkt 1 og 2 hviler delvis på `pre-commit`, som `--no-verify` overstyrer. Regresjonen der en maskinsti slapp gjennom med `git commit -a`, er rettet i FOM-19 snitt 1 (`5966266` og `fc5c147`, ført inn på master med `fate merge` som fast-forward).

DoD-punktene står som de ble levert. Status og approved er uendret.
