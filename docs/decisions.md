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
- **Konsekvens:** `FateCore` blir en implementasjon av en skrevet spesifikasjon, og testene måles mot skjemaets [`examples`](./begreper.md#examples). Fasen før det finnes kode er lengre, men poolen og skjemaet kan brukes manuelt før CLI-en finnes.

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

## ADR-006 · Fate-innhold ved siden av `plan/`: deklarerte typer, hendelseslogg i git og grensen i `fate gate` (2026-12-12)
- **Kontekst:**
  - FateCore kjenner bare arbeid: noder i `plan/` med `depends_on`, som går fremover til `done`. Et skriveprosjekt har i tillegg innhold. Wrapped-prosjektet har 34 tekster med forutsetninger (12 kanter, 23 tekster uten forutsetninger), 7 ruter og plan-noder som peker på tekstene i fritekst («Berører:»).
  - Kravene til tilstander, kontroller, overganger og eierskap står i issue vardaasen/fate-of-man#3: det fate-eier bestemmer, holdes atskilt fra det agenten kontrollerer, og kontrollene nullstilles når teksten endres.
  - Hjelpediagrammene (#13), banen per node (#24) og reglene med grad (#26) har noe av den samme formen. I RailTrack styrte diagrammene arbeidet og måtte godkjennes på nytt etter endring, og et håndtegnet Hasse-diagram drev bort fra planen det viste.
  - Researchen og alternativene står i [`research/fom-13-innhold-og-grafer.md`](./research/fom-13-innhold-og-grafer.md). Revisoren fant i snitt 1 fem forløp der en agent kunne omgå godkjenningen i en modell der tilstanden står i frontmatter: (1) gjenoppliving av en gammel godkjenning etter at fate-eier har endret teksten, (2) endret verdi med samme avtrykk, (3) ny fil som `godkjent`, (4) kontroll av tekst agenten selv har endret i samme diff og (5) tilbakerulling til en tidligere godkjent tekst. Fate-eier besvarte spørsmålene i del 6 (beslutningene i `plan/13`). Kontrakten står i [`schema/content.md`](./schema/content.md).
- **Beslutning:** Numrene følger beslutningene i `plan/13`.
  1. **Engelske feltnavn, verdier fra typen.** Feltene heter `state`, `accepted`, `written_by`, `sources`, `style`, `source_type`, `reading_target` og `requires`, som feltene i `plan-node.md`. Tilstandene og kontrollverdiene er data i innholdstypen, så Wrapped beholder `skisse`, `utkast`, `til-kontroll` og `godkjent`. *Fordi* kjernen og skjemaene da har ett språk, mens skriveprosjektet beholder sitt.
  2. **Deklarasjonen er en fil i prosjektets repo** (`fate-content.json` i roten), og poolen gir bare en mal. *Fordi* hvilke kataloger som er innhold, og hvilke tilstander de har, er prosjektets egne data. En profil i poolen ville gitt to oppsett som kan gli fra hverandre (som `contract_drift`). Formatet er JSON, fordi deklarasjonen er nøstet og kan leses med Foundation uten en ny YAML-parser.
  3. **Alternativ C: felles grafkjerne for det som er skrevet for hånd.** Kjernen leser innholdstypene som data og validerer dem strengt ved grensen til typer i Swift. FOM-13 bygger bare det tekster trenger. *Fordi* tekster, ruter, diagrammer skrevet for hånd og regler har samme form (id, kanter, tilstander som går tilbake), mens banen og diagrammer hentet fra kode er avledet og ikke skal lagres.
  4. **Koblingen fra node til innhold** blir et valgfritt felt `touches` i plan-noden, først bare med id-er, i en egen oppfølgingsnode. *Fordi* `plan-node.md` da bare får et nytt valgfritt felt med en grafregel, og ingen eksisterende regel blir svakere.
  5. **Ruter og forutsetninger** avgjøres i noden for ruter. Utgangspunktet er at en forutsetning som mangler eller kommer senere i ruten, gir en merknad og ikke et brudd. *Fordi* Wrapped har ni slike tilfeller i ruter som er foreløpige.
  6. **Samme tekst flere ganger i en rute** avgjøres i noden for ruter. Utgangspunktet er en merknad, og lesetiden telles hver gang teksten leses. *Fordi* leseren faktisk leser teksten på nytt.
  7. **Bindetekst** er teksten mellom tekstene i en rute, og «overgang» betyr bare tilstandsovergang. *Fordi* #3 brukte «overganger» om begge, og `plan-node.md` bruker ordet om tilstandsoverganger. Det nye navnet på `overganger-skrevet` avgjøres i noden for ruter.
  8. **`fate gate` avviser kontroller av tekst som er endret i samme diff** (CB4). Teksten kontrolleres da fra en annen gren eller av fate-eier. *Fordi* en agent som kontrollerer sin egen endring, vurderer sitt eget arbeid. Gaten ser både `base` og `head`, så det var et valg og ikke en teknisk grense. Wrapped blir et lokalt git-repo uten krav om remote, og det gjør fate-eier selv.
  9. **«Låst» i #13 er det samme som `godkjent`.** Diagrammer er hjelpemidler og styrer ikke arbeidet. *Fordi* det er lærdommen fra RailTrack: et diagram som styrer, må godkjennes på nytt ved hver endring, og et håndtegnet diagram av noe som finnes som data, driver bort fra dataene.
  10. **Rekkevidden:** Snitt 2 og 3 lander bare tekster med forutsetninger. Ruter, diagrammer og regler blir taktiske noder. *Fordi* en kjerne som må være generisk nok for flere typer før den er prøvd på én, lett får løse strenger i stedet for typer (AGENTS.md §3).
  11. **Eksemplene er syntetiske**, med samme struktur som Wrapped og uten ekte navn. Wrapped er en manuell akseptansetest lokalt og versjoneres ikke i fate-of-man. *Fordi* Wrapped er et uferdig essay med navn på virkelige personer og selskaper.
  12. **Notatene i brødteksten** (Sentralt problem, Karakterer, Belegg og Fra dagens tekst) telles ikke med i `fate_text`. Kildestatus blir `sources` og `source_type`, og Lesetid blir `reading_target`. *Fordi* en endring i et notat ellers ville nullstilt kildekontrollen og telt med i lesetiden.
  13. **Alternativ 4: hendelseslogg i git, med frontmatter som projeksjon.**
      - Sannheten om `state`, `accepted`, kontrollene og verdifeltene er en logg der hendelser bare legges til. Hver hendelse har aktør, handling, innholds-id og `text_hash` av `fate_text`. Frontmatter er en projeksjon av loggen, og en vurdering gjelder bare for teksten med samme avtrykk.
      - Aktøren følger av grenen, slik `approved` gjør: fate-eiers hendelser kommer fra hovedgrenen, og på en fate-agentgren kan bare agentens hendelsestyper legges til, uten at eksisterende hendelser endres eller slettes.
      - **`fate gate` er grensen for loggen, ikke vakten.** Research-fila (del 2, alternativ 4, under «Aktør») sier at en skrivevei krever at «vakten dekker loggen i alle harnesser». Det rettes her. Etter ADR-005 og FOM-18 dekker `fate guard` bare filverktøyene og ikke skallet, så vakten kan ikke være grensen. Det trengs heller ikke: med fate-isolasjon kommer det agenten skriver, uansett verktøy, bare inn i hovedgrenen gjennom `fate gate`.
      - *Fordi* modellen med tilstanden i frontmatter krevde en regel per felt og likevel hadde hull (revisorens fem forløp, se konteksten). Med loggen blir regelen én: på en fate-agentgren kan bare agentens hendelser legges til. En agent som skriver `state: godkjent` i frontmatter, endrer ikke tilstanden. Loggen og CB-reglene tetter forløp 1–4 (CB2, CB1, CB3 og CB4); forløp 5, tilbakerulling, står igjen til FOM-14. Loggen og deklarasjonen gir to nye forløp, som også tettes: sletting av en hendelse (CB1) og omskriving eller sletting av deklarasjonen (CB0). Tabellen «Hva reglene tetter» i `content.md` viser alle.
      - **Regler som ligger som data i repoet, må vernes av gaten.** For plan-noder står reglene i FateCore, men for fate-innhold står de i `fate-content.json` i prosjektets repo. Kunne agenten endre den, kunne den gi seg selv `writers` for `state`, legge `godkjent` til i `create.states`, gjøre en kontroll om til en verdi eller flytte `log_dir`, og dermed omgå CB1–CB4. Derfor kan deklarasjonen ikke opprettes, endres, slettes eller erstattes av en symlenke på en fate-agentgren (CB0), og CB1–CB5 vurderes mot deklarasjonen på `base`. Gaten leser `base` og `head` fra git-trærne, ikke fra arbeidstreet, så `Fate-Content.json` ved siden av `fate-content.json` på APFS ikke kan lure den. Bare fate-eier endrer den, på hovedgrenen, slik `approved`. Det samme gjelder reglene i #26 når de blir innhold: de er data i repoet og må vernes av gaten på samme måte.
  - **Én logg per innholds-id** (`<log_dir>/<id>.jsonl`). Beslutningene sier ikke om det skal være én logg per innhold eller én per prosjekt. Valget er gjort her og må bekreftes av fate-eier:
    - *Gir:* En agentgren som kontrollerer `TX-2`, og fate-eier som godkjenner `TX-5` på hovedgrenen, endrer ulike filer, så rebase gir ikke konflikt. Prefiksregelen (CB1) sjekkes per fil. Loggen følger id-en, og avspillingen er uavhengig per id, fordi kravene i en overgang bare bruker innholdets egne felt.
    - *Koster:* Dobbelt så mange filer (68 i Wrapped), og ingen samlet rekkefølge på tvers av id-er. Den trengs ikke i dag. Ruter kan trenge den senere, men en rutes tilbakegang følger av den effektive tilstanden til tekstene nå, ikke av rekkefølgen hendelsene kom i.
    - *Én logg per prosjekt* ville gitt én samlet rekkefølge og én fil, men hver gren som legger til hendelser, ville endret slutten av den samme filen. Det gir konflikt ved hver rebase når fate-eier også har lagt til hendelser.
- **Alternativer som ble vurdert:**
  - **Hvor innholdet passer inn** (research del 4):
    - *A. Én generisk kontrakt for alt som ikke er arbeid.* Forkastet: banen og diagrammer hentet fra kode er avledet. Å lagre dem som innhold ville duplisere det git og koden vet, og det er driften RT-20 i RailTrack måtte rette.
    - *B. Egne typer for hver.* Forkastet: id, kanter, sykelsjekk, tilbakegang og eier per felt måtte vært løst fem ganger, med ulike svar på det samme spørsmålet (feilen #26 beskriver).
    - *C. Felles grafkjerne for det som er skrevet for hånd.* Valgt (beslutning 3).
  - **Hvordan tilbakegangen oppdages** (research del 2):
    - *1. `text_hash` i frontmatter på hver vurdering.* Forkastet som sannhet. Det virker uten git, men gaten måtte låse både verdi og avtrykk per felt fate-eier eier, og revisoren fant forløp som likevel slapp gjennom. Avtrykket per vurdering er tatt med inn i loggen.
    - *2. Bare git-diffen i gaten.* Forkastet alene: uten avtrykk kan ikke et øyeblikksbilde si hvilken tekst en vurdering gjelder, og endringer på hovedgrenen går ikke gjennom gaten. Diffen er likevel grunnlaget for CB-reglene.
    - *3. Utledet og ikke lagret.* Tatt med: den effektive tilstanden og lesetiden utledes og lagres ikke.
    - *4. Hendelseslogg med frontmatter som projeksjon.* Valgt (beslutning 13).
  - **Lagring i en database.** Forkastet for nå. Den kan selv nekte endring og sletting og gi hver aktør egne rettigheter, men den er en tjeneste som må kjøre og sikkerhetskopieres, loggen følger ikke repoet, og en gren kan gli fra loggen. I git følger loggen grenen og diffen, og gaten kan sjekke prefikset med verktøyene den har.
  - **En egen identitet per agent** (egen nøkkel eller egen bruker i en database). Utsatt som en senere utvidelse. I dag signeres alle commits med fate-eiers nøkkel, også de agentene skriver, så signaturen skiller ikke aktører. Det er grenen som gjør det. Egen identitet krever nøkkelforvaltning og at fate-eiers nøkkel holdes unna agentene.
- **Hjelpediagrammer (#13) og regler (#26):**
  - **Hjelpediagrammer skrevet for hånd** (brukerreiser, beslutningskart og arkitektur tegnet for hånd) er fate-innhold etter denne kontrakten, med en egen innholdstype. «Låst» er sluttilstanden, som `godkjent`, og tilbakegangen ved endring er den samme som for tekster. De er hjelpemidler og styrer ikke arbeidet (beslutning 9).
  - **Diagrammer hentet fra kode** (arkitektur fra `Package.swift`, Hasse fra `plan/`) er ikke innhold. De er avledede visninger, og et avvik mellom et håndtegnet diagram og det avledede er et funn.
  - **Banen per node (#24)** er ikke innhold. Den er en egen type, avledet av git og GitHub.
  - **Reglene (#26)** er fate-innhold etter kontrakten, med en egen innholdstype. Graden (`enforcement`) er et felt av slaget `computed`, beregnet av `fate scan` slik lesetiden beregnes, og lagres ikke. «Følger av» og «støtter» blir felt av slaget `edge`.
  - Begge blir taktiske noder i snitt 4, med `approved: false`.
- **Konsekvenser:**
  - `plan-node.md` og kontrollen av plan-noder er uendret. Fate-innhold har ingen `depends_on`, `eligible`, `executable` eller fate-front.
  - FOM-13 snitt 3 lander kontrollen av et øyeblikksbilde (CL1–CP i `content.md`). CB-reglene (CB0–CB5) krever diff-motoren i `fate gate` og bygges i en egen taktisk node, «fate gate for innhold», som avhenger av FOM-13 og FOM-16. Gjennomført i FOM-21 (2026-12-14): `fate gate` og `fate merge` håndhever CB0–CB5 og kjører CL1–CP på `head`, beskrevet i [«Grensen i `fate gate` (CB)»](./schema/content.md). Noden opprettes i snitt 4 med `approved: false`. De legges ikke i FOM-14.
  - FOM-14 kan bygge på `fate_text` (hva som er fate-eiers tekst) og `writers` (hvem som kan sette hvert felt). Tilbakerulling til en tidligere godkjent tekst lukkes der, ikke av avtrykket.
  - Felt av slaget `plain` og `edge` (for eksempel `requires`) står i frontmatter og vernes ikke av CB-reglene. Om agenten skal kunne endre dem på en fate-agentgren, avgjøres i FOM-14 eller i noden for Hasse-utlegg.
  - Fate-eier setter ikke lenger tilstanden ved å redigere frontmatter. Hendelsen legges til i loggen, for hånd på hovedgrenen til en skrivevei i `fate` eller FateMonitor finnes. Skriveveien er en senere node.
  - Wrapped må gjøres til et git-repo, dele kildestatusen i `sources` og `source_type`, gi lesetiden nytt navn (`reading_target`), få `fate-content.json` og en logg per tekst, og flytte «Berører:» til `touches` når den noden kommer. `scripts/graphs.py` kan bli tynnere: tegningen blir igjen, og kontrollen flyttes inn i Fate.
  - Nye begreper står i [`begreper.md`](./begreper.md#innhold).
  - **_Avoid_-radene hører til FOM-13 snitt 3**, sammen med endringen i `AvoidTermTests`, som låser tabellen ord for ord:
    - «fingeravtrykk» om `text_hash`, til forskjell fra `FileFingerprint`
    - «node» om innhold
    - «overgang» om bindetekst
