---
id: FOM-06
title: "Rex-pane TUI + Nushell-integrasjon & global skrivebeskyttet detektor"
level: tactical
status: active
approved: true
depends_on: ["FOM-04"]
tools: ["read", "edit", "bash"]
---

# FOM-06 · Rex-pane TUI, Nushell-oppsett & Global Detektor

## Mål
1. **TUI-modus (`fate tui`):** Kompakt, tastaturstyrt terminalvisning laget for å leve i en fast **Rex-pane** ved siden av kodeagenten. Den er skrevet i ren Swift uten eksterne pakker og har de samme tre visningene som FateMonitor (`1` Front, `2` Graf nedenfra og opp, `3` Helse).
2. **Nushell-kommandoer (`pool/nushell/`):** Små Nushell-hjelpere som utnytter `fate ... --json | from json` til tabellfiltrering.
3. **Global skrivebeskyttet kontrollflyt-detektor (`fate detect`):** Maler i `pool/global/` for en tynn `SessionStart`-varsler i `~/.claude`, `~/.copilot` og `~/.gemini/config`. Varsleren er helt stille når kontrollflyten er på plass, og gir én nøktern varsellinje når noe mangler. Den auto-redigerer **aldri**, og maler installeres aldri automatisk (AGENTS.md §3).

## Snitt
- [x] **1:** `fate tui` (skrivebeskyttet) med tre visninger, live oppdatering og SIGWINCH. `RepoSnapshot`/`RepoWatcher` flyttes til `FateCore`.
- [x] **2:** `a`/`p`/`r` via `PlanWriter`, `e` for editoren (`VISUAL` → `EDITOR` → `vi`) og Nushell-modulen.
- [x] **3:** `fate detect`, maler i `pool/global/`, ADR-004 og notat.

## Definition of Done
- [x] `fate tui` kjører rent i en smal Rex-pane og oppdateres ved filendringer i `plan/`.
- [x] Global detektor verifisert i minst to harnesser uten varselslitasje i mapper uten `.git`.

## Notat

### Snitt 1–2: `fate tui` i pty (2026-12-05)
`expect`-skript kjørte `fate tui` i en pty mot kopier av `plan/` under scratchpad, ikke mot dette repoet.
- **Visninger og oppdatering:** Front, Graf og Helse vises. En ny plan-fil tegnes uten tastetrykk, og SIGWINCH tegner på nytt med topplinjen brutt i to ved 40 kolonner.
- **Avslutning:** `q` og Ctrl-C gir exit 0, og SIGTERM gir 143. `stty -g` er lik før og etter i alle tilfellene.
- **Handlinger:** `a`, `p` og `r` endret bare `approved:`/`status:`. En ulovlig handling ble avvist uten skriving.
- **Editor:** `e` ga editoren en vanlig terminal (`stty -g` lik den opprinnelige), og Ctrl-C i editoren stoppet bare editoren (kode 130).
- Mennesket har kjørt TUI-en i smal, middels og bred Rex-pane.

### Snitt 3: `SessionStart` empirisk (Claude Code, Copilot CLI 1.0.121, `agy` 1.5.14)
Alt er kjørt med hooks på prosjektnivå i midlertidige mapper under scratchpad. Ingen globale filer i `~/.claude`, `~/.copilot` eller `~/.gemini` er endret.

**Format (loggende hook og et unikt token som modellen ble bedt om å gjengi):**
- **Claude Code:** Ren tekst på stdout når modellen. Stdin har `cwd`, `session_id`, `transcript_path`, `hook_event_name` og `source`.
- **Copilot CLI:**
  - Ren tekst på stdout og stderr når hverken modellen eller brukeren.
  - `{"additionalContext": "…"}` på `sessionStart` når modellen. Dokumentasjonen nevner feltet bare for `userPromptSubmitted` og `postToolUse`, så dette er udokumentert oppførsel.
  - Stdin har `cwd`, `sessionId`, `source` og `initialPrompt`.
- **`agy`:**
  - `SessionStart` må ligge i en navngitt gruppe på toppnivå (`{"fate-detect": {"SessionStart": [...]}}`). En flat `SessionStart` rett på toppnivå kjørte ikke.
  - Handlerne er en flat liste uten `matcher`, og `injectSteps` når modellen.
  - Stdin har `cwd`, `workspacePaths`, `conversationId` og `modelName`. Arbeidskatalogen er `.agents/`.

**Ende-til-ende med `pool/global/fate-detect.sh` og malene:** Malene ble lagt på prosjektnivå med `$FATE_E2E` i stedet for `$HOME`, så variabelekspansjonen er også testet.

| Mappe | Claude Code | Copilot CLI | `agy` |
| :--- | :--- | :--- | :--- |
| git-repo uten `AGENTS.md` | varsellinjen | varsellinjen | varsellinjen |
| sunt git-repo | ingen linje | ingen linje | ingen linje |
| uten `.git` | ingen linje | ingen linje | ingen linje |
| `FATE_BIN` finnes ikke | ingen linje, økten går | ingen linje, økten går | ingen linje, økten går |

- **Hooken kjørte også i mappene uten `.git`:** Et loggende `FATE_BIN`-shim registrerte ett kall per harness. Stillheten kommer altså fra detektoren.
- **Kontraktsdrift** (en `CLAUDE.md` med egen liste) ga linjen `` fate: claude-drift har kontraktsdrift i CLAUDE.md (missing_agents_link, has_list) – kjør `fate scan` `` i Claude Code.
