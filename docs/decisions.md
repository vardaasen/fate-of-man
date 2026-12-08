# Arkitekturbeslutninger — Fate of Man

## ADR-001 · Felles Swift 6-kjerne (`FateCore`), float/hide macOS-monitor og Rex/Nushell-spor (2026-12-04)
- **Kontekst:** Prosjektet skal levere både en dokumentasjons-/verktøy-pool og et strategisk + taktisk kontrollpanel/monitor for agentisk koding på macOS, med **Rex** (native macOS terminal multiplexer) og **Nushell** som foretrukket terminalmiljø. Samtidig må oppstart av nye repoer unngå tung konfigurasjon og kontraktsdrift (`CLAUDE.md` vs. `AGENTS.md`).
- **Beslutning:**
  1. **Ren Swift 6-kjerne (`FateCore`):** Én SwiftPM-pakke med sterke sum-typer og typestate for frontmatter-parsing, poset/Hasse-graf (transitiv reduksjon + front) og 5-lags repo-skanner.
  2. **Starte lett på GUI-siden (`FateMonitor`):** En flytende/skjulbar macOS toolbar-/menubar-monitor i SwiftUI som kan være åpen samtidig som man jobber i Rex.
  3. **Terminal- & Nushell-spor (`fate` CLI → Rex-pane TUI):** Strukturert `--json`-output til Nushell fra dag 1, og en kompakt TUI-visning som kan ligge i en egen Rex-pane.
  4. **Minimal repo-bootstrap:** Kun 5 kjernefiler (`AGENTS.md`, 2-linjers `CLAUDE.md` og `.github/copilot-instructions.md` uten duplisering, `.gitignore`, `README.md`) + `plan/*.md` med YAML-frontmatter.
- **Konsekvens:** Null språkbro mellom CLI og macOS-app, ekte type-drevet kontrollflyt i hele stakken, og umiddelbar dogfooding av egen plan-graf.

## ADR-002 · Spesifikasjon før implementasjon (2026-12-04)
- **Kontekst:** I den første plan-grafen var `FateCore`/`fate` CLI forutsetningen for både dokumentasjon og pool, og frontmatter-skjemaet fantes bare implisitt. Nodene var allerede inkonsistente (`owner` mot `tools`), så parseren ville i praksis blitt fasiten.
- **Beslutning:**
  1. **Rekkefølge:** dokumentasjon (FOM-01), så frontmatter-skjema (FOM-02), så verktøy-pool (FOM-03). Først etter det kommer `FateCore` + CLI (FOM-04) og flatene som bygger på den (FOM-05–07).
  2. **`depends_on` lister sanne direkte avhengigheter.** Transitiv reduksjon til Hasse-kanter gjøres av motoren, ikke for hånd.
  3. **Ansvarsdeling:** [`begreper.md`](./begreper.md) eier begrepene, og skjemaet (FOM-02) eier felt, typestate og de formelle predikatene.
- **Konsekvens:** `FateCore` blir en implementasjon av en skrevet spesifikasjon, og skjemaets fixtures er fasiten for testene. Fasen før det finnes kode er lengre, men poolen og skjemaet kan brukes manuelt før CLI-en finnes.

## ADR-003 · FateMonitor: flytende panel uten fokus, global hurtigtast uten Accessibility og atomisk menneskeskriving (2026-12-05)
- **Kontekst:** FateMonitor (FOM-05) skal ligge åpen ved siden av Rex uten å stjele fokus. Monitoren skal vises og skjules fra hvor som helst og la mennesket utføre overganger med ett klikk. Det er den første flaten som *skriver* til `plan/`, mens skanneren og `RepoReader` er skrivebeskyttet per konstruksjon.
- **Beslutning:**
  1. **Eget SwiftPM-executable (`FateMonitor`)** som importerer `FateCore` direkte. Bare systemrammeverk (SwiftUI, AppKit, Carbon, CoreServices, CryptoKit), ingen eksterne pakker.
  2. **`MenuBarExtra` + flytende `NSPanel`:** `.nonactivatingPanel`, `.floating`, `.canJoinAllSpaces` og `hidesOnDeactivate = false`. Appen kjører som `.accessory`, så Rex forblir den aktive appen. Bare repo-dialogen aktiverer appen (`NSApp.activate` før `NSOpenPanel`).
  3. **Global hurtigtast ⌃⌥⌘F via Carbon `RegisterEventHotKey`.** Den krever ikke Accessibility-tillatelse, fordi appen bare får sin egen tast og aldri ser andre tastetrykk.
  4. **Live overvåking med FSEvents på repo-roten.** Debounce er 300 ms. Byggeprodukter og git-objekter ignoreres.
  5. **Skrivevei i kjernen, ikke i appen:** `PlanWriter` bruker `PlanNode.applying(_:by: .human)` med witnesses fra `PlanGraph`.
     - **Patch:** Bare `status:`/`approved:` endres, og brødtekst og kommentarer beholdes.
     - **Re-validering:** Filen og hele grafen (G1–G5) valideres på nytt før skriving.
     - **Atomisk skriving:** Temp-fil i samme katalog + `rename(2)`.
     - **Stale-vern:** Et SHA-256-fingeravtrykk fra visningen avviser skriving når filen er endret siden.
     - **Egen type:** Skrivingen har sin egen smale type (`PlanFileWriter`), atskilt fra `RepoReader`.
  6. **Repo-valg er lokal app-tilstand** (UserDefaults) og skrives aldri til repoet. Uten et valg brukes arbeidskatalogen hvis den har `plan/`, uten at den lagres.
- **Konsekvens:**
  - Overgangsreglene håndheves maskinelt i den eneste flaten som skriver dem, med enhetstester i `FateCore`.
  - Layout for Hasse-grafen (`HasseLayout`) ligger også i kjernen, så en senere TUI (FOM-06) kan gjenbruke den.
  - `complete` (`active → done`) har bevisst ingen knapp. Leveranser godtas fortsatt eksplisitt.

## ADR-004 · `fate tui` uten pakker, felles kjerne for flatene og en global detektor som feiler åpent (2026-12-05)
- **Kontekst:** FOM-06 gir planen en tredje flate: en TUI som lever i en smal Rex-pane ved siden av agenten. Den skal vise det samme som FateMonitor og utføre de samme menneskehandlingene. Samtidig trenger globale harness-oppsett en måte å si fra om repoer uten lokal kontrollflyt på, uten å bryte AGENTS.md §3.
- **Beslutning:**
  1. **`fate tui` i `fate`-targetet, uten eksterne pakker:**
     - Terminalen styres med termios raw mode, alternativ skjerm og ANSI.
     - Stdin, signaler og FSEvents leveres som `DispatchSource` på hovedkøen, og `RunLoop.main.run()` driver løkken. `dispatchMain()` brukes ikke, fordi den tømmer hovedkøen på en arbeidertråd.
     - Terminalen gjenopprettes ved `q`, signaler og `exit`.
  2. **Kjernen eier det flatene deler:**
     - `RepoSnapshot` og `RepoWatcher` er flyttet fra FateMonitor til `FateCore`, sammen med visningsnavn og feiltekster.
     - Rene renderere (`TerminalScreen`) gir tekstlinjer med stil. `TerminalFrame` koder dem til escape-sekvenser, og tastekartet (`TerminalCommand`) ligger også i kjernen. Alt dette testes uten terminal.
  3. **VT100-kanter:** Hver linje slettes med `ESC [2K` *før* teksten. En linje med full bredde etterlater markøren med ventende linjeskift («pending wrap»), og en sletting etter teksten ville spist siste tegn. Skjermen har alltid nøyaktig én linje per rad. En liten VT100-emulator i testene holder dette fast.
  4. **Samme skrivevei som FateMonitor:** `a`/`p`/`r` går gjennom `PlanWriter` med fingeravtrykk fra visningen.
     - Handlingene er sperret til planen er lastet på nytt etter en skriving, ellers ville neste handling blitt avvist som `stale`.
     - `revoke` og `complete` har ingen tast.
     - `e` gir terminalen helt fra seg til `VISUAL` → `EDITOR` → `vi`. Signalene settes til standard for editoren, og TUI-en ignorerer SIGINT mens editoren kjører.
  5. **`fate detect` er en varsler, ikke en port:**
     - Den leser bare `.git`, `AGENTS.md` og pekerfilene. Den er stille utenfor git og i sunne repoer, og gir én linje (bare repoets navn) ved manglende `AGENTS.md` eller kontraktsdrift. En manglende pekerfil varsler ikke.
     - Exit-koden er alltid 0. Wrapperen (`pool/global/fate-detect.sh`) feiler åpent og stille, i motsetning til `fate guard`, som feiler lukket.
     - `fate detect --harness <navn>` tolker hook-JSON og svarer i formatet hver harness faktisk godtar, så wrapperne ikke trenger `jq`.
  6. **Globale oppsett er maler:** `pool/global/` leverer utdrag for `~/.claude`, `~/.copilot` og `~/.gemini/config`. De installeres aldri automatisk, og de verifiseres med samme format på prosjektnivå i midlertidige mapper.
- **Konsekvens:**
  - Tre flater (FateMonitor, `fate tui` og CLI-en) deler én kjerne og én skrivevei.
  - Den globale detektoren kan ikke gi varselslitasje i mapper som ikke er prosjekter, og den kan ikke blokkere en økt.
  - Copilot CLI bruker `additionalContext` på `sessionStart`. Det er verifisert empirisk, men ikke dokumentert, og kan endre seg med nye versjoner.

## ADR-005 · Isolert agent-gren og grensekontroll i git i stedet for skall-hvitliste og tilbakerulling (2026-12-08)
- **Kontekst:** FOM-12 Snitt 1 (issue #5 og #7) viste at skallkontroll midt i det ekte arbeidstreet er skjør: 1 144 linjer skallkode (`ShellAllowlist.swift`, `ShellPolicy.swift`, `ShellAudit.swift`) og 391 linjer tester (`ShellGuardTests.swift`) dekker bare én av tre harnesser, hvitlisten blir aldri ferdig (verktøy har skrive- og kjøreflagg som `rg --pre`, `git -c`, `sort --compress-program`, `uniq` med utfil, `sed e`, `file -C`), tilbakerulling reparerer etter skaden og kan feile eller kollidere med parallelle kall, øyeblikksbildet ligger i `.git/fate-guard/`, og hooks lastes først ved øktstart. Samtidig gjelder invariantene i Fate of Man det som lander i repoet lokalt på maskinen der Fate er.
- **Beslutning:**
  1. **Krav til lokal OS-isolasjon (spørsmål 1):** Agenten må kjøre i en isolert kjøretid der OS-et hindrer den i å skrive til Fates hovedrepo og dets `.git/`. Agenten skal ha skrivebeskyttet lesetilgang til hovedgrenen for å kunne hente (`fetch`) og rebase i sin egen separate klone, og leverer bare commits som Fate henter (`fetch`). FOM-15 fastsetter kravet; den konkrete mekanismen (Linux-container, egen begrenset macOS-bruker eller VM) velges empirisk i FOM-17. `git worktree` (delt `.git/`) og uisolert lokal klone er bare bekvemmeligheter, ikke isolasjon eller hard port. Statiske `fate scan` kan ikke kontrollere OS-isolasjon ved kjøring og skal derfor rapportere `myk_regel` (aldri `hard_port`) når isolasjonen ikke kan verifiseres.
  2. **Lokal grensekontroll på git-diff (spørsmål 2):** Én harness-nøytral diff-motor i `FateCore` (`fate gate <base>..<head>`) vurderer diffen fra `base = git merge-base <hovedgren> <agent-gren>` til agent-grenen som rent agentarbeid. Den brukes av `fate merge <gren>` (kjører kontroll før `git merge --ff-only` og avviser uten å røre hovedgrenen) og av en `pre-merge-commit`-hook som sikkerhetsnett ved merge-commits. Kontrollen håndhever at `approved` er uendret fra `base`, ingen plan-fil er slettet, nye noder har `approved: false`, `executable-node` er oppfylt både ved `base` og ved gjeldende hovedgren, ingen node settes til `status: done` på agent-grenen, ingen maskinstier kommer inn, og `fate check plan` består på `head`.
  3. **Menneskets commits og `done`-regelen:** Mennesket setter `approved: true` på hovedgrenen før agent-grenen opprettes eller rebases, og setter `status: active → done` på hovedgrenen som egen commit etter `fate merge` (hvordan knappene i FateMonitor gir commits, beskrives i issue vardaasen/fate-of-man#8). Unntaket om at en agent kan sette `done` på menneskets uttrykkelige beskjed fjernes fra `docs/schema/plan-node.md`, fordi grensekontrollen ikke kan se en slik beskjed. Agenten setter `status: backlog → active` på agent-grenen.
  4. **`PreToolUse`-vakten for filverktøy (spørsmål 3):** Beholdes som en hard port for filverktøyene i Claude Code, `agy` og Copilot, men invariantene for repoet hviler ikke på den. I `fate scan` (`Scanner.swift`, `max()` over `enforcement`) skal ikke filverktøy-porten alene løfte et kontroll-lag til `hard_port` når skallet er åpent og isolasjonen ikke kan kontrolleres statisk.
  5. **Skjebnen til FOM-12 Snitt 1 (spørsmål 4):** Skall-hvitlisten og `PostToolUse`-tilbakerullingen beholdes midlertidig mens `FOM-16` og `FOM-17` bygges, og fjernes deretter i `FOM-18`. Skall-adaptere bygges ikke for `agy` og Copilot.
  6. **Innhold og forfatterens tekst (spørsmål 5):** FOM-13 og FOM-14 kobles på den samme git-diffen i grensekontrollen, slik at før/etter-sammenligning av forfatterens tekst og felt virker uavhengig av verktøy og harness. I Wrapped ligger `plan/` (`PL-n`-noder) i samme katalog som `noder/` og `tekst/`. Med `git init` blir det ett repo, slik at autorisering på tvers av repoer ikke oppstår for Wrapped (det gjelder bare oppsettet i `fate-of-text`, som står på pause). Om Wrapped skal bli et git-repo, avgjør forfatteren.
- **Konsekvens:**
  - Én felles lokal kontroll ved git-grensen erstatter per-harness skall-hvitlister og tilbakerulling.
  - `Actor.agentOnHumanInstruction` og `Transition.complete` i `FateCore` (`Sources/FateCore/Model/Transition.swift` og `Tests/FateCoreTests/TransitionTests.swift`) må strammes inn i `FOM-16` slik at koden følger den strammere `done`-regelen i `docs/schema/plan-node.md`.
  - Taktiske oppfølgingsnoder opprettes med `approved: false` (`FOM-16`, `FOM-17`, `FOM-18`), og `FOM-14` flyttes til å avhenge av `FOM-13` og `FOM-16`.
  - Om Wrapped gjøres til et git-repo for å få grensekontroll på forfatterens tekst, er forfatterens egen beslutning utenfor FOM-nodene.
