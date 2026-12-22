---
id: FOM-30
title: "Lesbar kode i hotspotene: funksjonene som har vokst regel for regel"
level: tactical
status: active
approved: true
depends_on: ["FOM-21"]
tools: ["read", "edit", "bash"]
---

# FOM-30 · Lesbar kode i hotspotene

Opphav: CodeScene-analysen av master 13. desember 2026. Systemet har Code Health 9,26, men noen funksjoner har vokst regel for regel mens arbeidet handlet om å få kontrollene riktige. Fate-eier: ryddig kode hjelper å løse problemer, så det er ingen motsetning, bare et etterslep.

## Mål

Funksjonene som CodeScene peker ut som mål for refaktorering, er lesbare hver for seg, med uendret oppførsel. Lengde og kompleksitet målt grovt på master etter FOM-21 snitt 6:

| Funksjon | Linjer | CodeScene |
| --- | --- | --- |
| `Scanner.scan` (`Scan/Scanner.swift`) | cirka 200 | mål for refaktorering |
| `Arguments.parse` (`fate/CLI/Arguments.swift`) | 145 | cc 48 |
| `GateEngine.checkPlanTransition` | 126–142 | cc 16 |
| `GateEngine.evaluate` | 127–131 | cc 22 |
| `ContentChecker.check` | 101–115 | cc 28, nesting 4 |
| `NodeValidator.validate` (`Validation/`) | cirka 100 | |
| `run` (`fate/main.swift`) | 88–102 | cc 23 |
| `GitObjectReader.blob` (`fate/GitObjectReader.swift`) | cirka 20 | cc 10, filen har snitt 4,30 |
| `GitRunner.parseRaw` | cirka 30 | Bumpy Road, to blokker |

Hvert snitt velger form etter samme test (Okhravi, «Nothing Wrong With Procedural Programming?»):

- Varierer bare dataene, og algoritmen er den samme, er prosedyrisk kode riktig: rene funksjoner, `struct` og tabeller. Eksempel: overgangene i `checkPlanTransition` er data.
- Varierer selve oppførselen med type eller tilstand, og det gir store `if`- eller `switch`-blokker, er en abstraksjon riktig. I Swift er det en protokoll eller en `enum` med tilknyttede verdier, ikke klassearv. Eksempel: hver kommando i `fate` har sin egen parsing og kjøring.
- Abstraksjoner innføres ikke på forhånd, bare der koden er vanskelig å endre uten å bryte noe.

Oppførselen er uendret i hvert snitt: alle tester og golden-filer består uten endringer. Refaktoreringen er grunnen til snittet, ikke en bieffekt av en ny regel.

## Snitt

- [x] **Snitt 1: Tester før refaktoreringen.** FOM-21 snitt 10 og 11 la tester for valgene i gaten. Disse manglet fortsatt, og revisoren kjørte dem for hånd (utfallet i parentes). Samme regler som i FOM-21 snitt 10: ingen endring i `Sources/`, nøyaktig liste over regler, hver test gjort rød for hånd, og et annet utfall enn i parentes stopper snittet.
  - `fate merge` avviser en gren med brudd på CB og en med brudd på CL–CP, og hovedgrenen er urørt (exit 1). I dag deler `fate merge` `loadInput` og `evaluate` med `fate gate`, og ingen test viser at den gjør det.
  - CB4 for en innholdsfil som er en symlenke på `base` (["CB4", "CB4"]).
  - Frontmatter uten avsluttende `---` ved CB5 (["CB5", "CF-*"]).
  - En katalog i `dirs` som selv er en symlenke på `head`, med kontrollhendelsene fra `gate-agent-control` (["CB4", "CB4", "CL1", "CE2"]).
  - En ny, tom logg uten type, og en uendret logg uten type (["CE2"] for begge, ikke CB2). Fra revisoren i FOM-21 snitt 12.
- [x] **Snitt 2: `GateEngine.evaluate`.** Kontrollen per commit og nettodiffen kjører de samme sjekkene (`checkProtectApproved`, `checkNoMachinePaths`, `checkPlanTransition`) med hver sin mengde av stier som allerede er flagget. Det er data som varierer: én funksjon brukes på begge. Snittet starter med en test som låser at et brudd som både én commit og nettodiffen har, meldes nøyaktig én gang (for `no-machine-paths` og `protect-approved`). Utføreren i snitt 1 fjernet mengdene som holder det utenfor, og alle testene besto.
- [x] **Snitt 3: `GateEngine.checkPlanTransition`.** Lovlige overganger for `status` som en tabell eller en `enum`, ikke som `if`-kjeder. Funksjonen skiller bare på `status`; `approved` kontrolleres av `protect-approved`. Snittet starter med å gå gjennom hver gren funksjonen skiller mellom, mot `GateTests` og `TransitionTests`, og legger til tester for grenene som mangler, før tabellen lages. `checkPlanTransition` tok sju parametere; fem av dem finnes samlet i `PlanContext` fra snitt 2, og den kan tas i stedet.
- [x] **Snitt 4: `Scanner.scan`.** Delt etter lagene og bevisene den samler. Utføreren leser funksjonen og begrunner formen etter testen over.
- [x] **Snitt 5: `ContentChecker.check`.** Stegene i kontrollen (deklarasjon, kataloger, filer, logger, graf, avspilling) som egne funksjoner, uten nesting over to nivåer.
- [x] **Snitt 6: `NodeValidator.validate`.**
- [x] **Snitt 7: `Arguments.parse` og `run`.** Én type eller funksjon per kommando, med flaggene og hjelpeteksten samlet (#49). Ingen ekstern avhengighet.
- [x] **Snitt 8: `GitObjectReader.blob` og `GitRunner.parseRaw`.** CodeScene meldte forverring på PR-en for FOM-21 snitt 8. Hodet i svaret fra `--batch` (`<oid> <type> <størrelse>`) blir en egen type som bare kan lages gjennom kontrollen, så `blob` bare skriver, leser hodet, leser bytene og sjekker LF (cc 10, snittet over 4 i filen). Innholdet i løkken i `parseRaw` blir én funksjon per post, med `switch` på status for seg (Bumpy Road, to blokker): dataene varierer, så en prosedyrisk oppdeling holder.
- [ ] **Snitt 9: Regelen skrives ned.** Testen over (data eller oppførsel varierer) og tersklene fra CodeScene for Swift står i `docs/arbeidsmaate.md`, med et forslag til tekst i AGENTS.md §3 som fate-eier avgjør.

## Notat

### Målet for hvert snitt

- CodeScene er data, ikke en oppgave (AGENTS.md:16). Tersklene for Swift er syklomatisk kompleksitet under 9, under 70 linjer og nesting under 4. En funksjon som står over en terskel etter snittet, begrunnes i rapporten.
- Utføreren skriver i rapporten hvilken form som er valgt og hvorfor, etter testen i ## Mål, med et kort før og etter.
- Hvert snitt fra 2 til 8 starter med en kontroll av dekningen for funksjonen det endrer: utføreren endrer logikken midlertidig, ser hvilke tester som blir røde, og legger til en test der ingen blir det. Testene committes før refaktoreringen, er grønne mot koden slik den er, og vises røde for hånd. Kontrollen hører til snittet, ikke til en egen leveranse, fordi den verner nettopp den endringen (snitt 1 viste at `evaluate` manglet en slik test).
- Rapporten har én linje om at README er kontrollert (AGENTS.md §5).
- Revisoren vurderer om formen passer, ikke bare om testene er grønne.
- Sjekken fra CodeScene på grenen mot master skal ikke vise forverring, uten en god grunn som står i rapporten. Bekvemmelighet er ingen grunn.

### Avgjort i snittene

- **Snitt 2 (`evaluate`):** Prosedyrisk form, fordi bare dataene varierer: `checkChange` kjører de tre sjekkene med en mengde stier som hoppes over (`FlaggedPaths`), tom per commit og med funnene fra commitene i nettodiffen. `PlanContext` holder base-planen, grafene og commit-id-ene. `evaluate` gikk fra 131 til 29 linjer; `checkNetDiff` og `checkChange` står nær terskelen for cc (omtrent 8). Kontrollen av dekningen fant at samme brudd i to commits og et brudd i både en commit og nettodiffen ikke var låst; elleve tester ble lagt til før refaktoreringen. Revisoren fant at nettodiffen må samle stiene med brudd underveis, som på master: ellers meldes to stier som er ulike for git, men kanonisk like for Swift (NFC og NFD), to ganger. Den tolvte testen, `kanoniskLikeStierINettodiffenMeldesÉnGang`, kom etter funnet og låser oppførselen på master; om den er riktig, hører til #48. Innsettingen i `deletedPlanPaths` i konsistenssjekken er ikke tatt med, fordi den ikke kan merkes.
- **Snitt 3 (`checkPlanTransition`):** Prosedyrisk form, fordi bare dataene varierer: statusbyttet for en plan-fil som finnes ved base, avgjøres av `StatusChange` (`unchanged`, `toDone`, `fromDone`, `start`, `forbidden`), der rekkefølgen i `init` er tabellen og bevarer forrangen mellom reglene (til `done` før fra `done`). En ny plan-fil har sin egen `switch` på status. `backlog → active` avgjøres fortsatt av domenet (`PlanNode.applying(.start(_:), by: .agent)`) når noden er Executable ved base og på hovedgrenen, så gaten har ingen egen kopi av reglene i `Transition.swift`. Funksjonen tar `change`, `PlanContext` og `commit`, og gikk fra 126 linjer og cc 16 til 16 linjer. Kontrollen av dekningen la til fem tester før refaktoreringen, for hver gren med regel, sti og melding. Runde 2 fjernet hjelperen `GateTests.node` og lot `GateTests.planFile` ta `status` som `NodeStatus`, fordi snittet ellers hadde gjort testkoden dårligere enn på master uten god grunn. Revisoren sammenlignet 64 kombinasjoner av status og `approved` i egne repoer og fikk identiske svar på master og grenen.
- **Snitt 4 (`Scanner.scan`):** Prosedyrisk form, fordi bare dataene varierer: hooks for Claude Code følger samme algoritme som agy og Copilot (koblingen leses, skriptet må finnes og være kjørbart, matcheren må dekke verktøyene), med andre filer, verktøy, meldinger og coverage. De ligger nå i `ClaudeWiring.scan`, som gir et `WiringResult` som `AgyWiring`, `CopilotWiring` og `GitFloor`. Ingen protokoll: `scan` slår sammen de fire resultatene i fast rekkefølge og behandler dem aldri som én type. Lagene samles i `LayerCollection`, fallback for harnessene står i `HarnessFallback`, og hvert kontroll-lag har sin funksjon (`checkIntent`, `checkStopPort`, `checkPlan`, `checkSkills`, `checkVerification`). Funnene for en hook skrives ett sted, og Stopp-port leses én gang. `scan` gikk fra 201 linjer til 35, og ingen av de nye funksjonene står over tersklene. Kontrollen av dekningen kjørte 31 endringer og la til fem tester før refaktoreringen: rekkefølgen på bevisene i L2 og på notatene var ikke låst, og heller ikke at et hook-funn står både i laget og hos Claude Code, fallback for L2 uten Stopp-port, eller workflow-filer med `.yaml` og `src/test`. Revisoren sammenlignet elleve syntetiske oppsett og fikk identiske svar og exit-koder på master og grenen. `try?` i `exactDirectory` er beholdt fra master; at en lesefeil ser ut som en manglende testkatalog, er utenfor noden.
- **Snitt 5 (`ContentChecker.check`):** Prosedyrisk form, fordi bare dataene varierer: løkken over innholdsfilene og løkken over loggene gjorde det samme (slå opp katalogen, liste navnene sortert byte for byte, CL1 for symlenker, hoppe over det som ikke er en vanlig fil, lese og parse). Nå gjør én funksjon, `listed`, det, og forskjellene (endelse, ordet for katalogen, meldingen for symlenke og parseren) står i `Listed` (`.contentFiles`, `.logs`). Minste lengde er `suffix.utf8.count`, så regelen om minst ett tegn før endelsen står ett sted. Stegene er egne funksjoner (`readDeclaration`, `contentFiles`, `unpaired`, `replay`, `result`), og `check` gikk fra rundt 100 linjer, cc 28 og nesting 4 til 23 linjer. Rekkefølgen på diagnostikken er bevart: CL1 for innholdsfilene, CF, CL1 for loggene, CE, så CE2, CG, CT og CP. `fate gate` kjører samme funksjon på head med `ContentTreeReader`, som bare kjenner det `check` leser; utføreren skrev ned hvert kall til leseren for 172 prosjekter og fikk samme spor på master og grenen. Kontrollen av dekningen kjørte 41 endringer, og ti tester kom til før refaktoreringen, blant annet for rekkefølgen, navnene, sorteringen, to filer med samme id og samme funn på head i gaten. Sjekkene for `file.hash` og `file.id != nil` i `ok` er beholdt, selv om ingen test kan nå dem: `ParsedContentFile.check` gjør dem umulige, og det er utenfor noden. Mutasjonene ble kjørt med `swift test --filter` på de aktuelle suitene, og hele `swift test` én gang til slutt.
- **Snitt 6 (`NodeValidator.validate`):** Prosedyrisk form, fordi bare dataene varierer: hvert felt slår opp verdien, gjør den om og gir et brudd på linjen sin når det ikke går. `Fields` holder rå frontmatter, filen, id-en og bruddene, og har tre funksjoner for feltene: `scalar` (id, title, approved), `enumeration` (level, status, i stedet for `enumValue`) og `list` (depends_on, tools). I `list` står hvordan et element leses og meldingen for et ugyldig element som lukninger ved kallet; tom liste og duplikater avgjøres fortsatt av modellen (`Dependencies` godtar tom liste, `ToolSet` gjør det ikke). `validate` gikk fra 83 linjer, cc 31 og nesting 4 til 23 linjer, og `list` står nær terskelen for cc (omtrent 8). Kontrollen av dekningen kjørte 36 endringer: testene fra før sjekket stort sett bare hvilke regler som slo til, ikke melding, linje og rekkefølge, så 25 endringer ble ikke fanget. Seks tester kom til før refaktoreringen. Sikkerhetsnettet «F: noden mangler påkrevde felt» kan ikke nås, fordi hvert felt som blir nil, alltid har gitt et brudd; det er beholdt. Utføreren sammenlignet 40 000 genererte noder på master og grenen og fikk like resultater byte for byte.
- **Snitt 7 (`Arguments.parse` og `run`):** Abstraksjon, fordi oppførselen varierer: hver kommando har egne regler for argumentene (`content` krever `check`, `guard` tar enten `--harness` eller `--git`, `gate` har sin egen syntaks for spenn, `init` har boolske flagg) og sin egen kjøring. Protokollen `FateCommand` har `names`, `usage`, `parse` og `run`, og hver kommando er én type i `PlanCommands.swift`, `RepoCommands.swift`, `GitCommands.swift` eller `Arguments.swift` (`FateHelp`). `Arguments.commands` er tabellen som gir rekkefølgen i hjelpeteksten og slår opp navnet. Prefikset `Fate` fordi `Guard`, `GateCommand` og flere navn finnes fra før. `parse` gikk fra 145 linjer og cc 48 til 7 linjer, og `run` fra 88 linjer og cc 23 til 10. Det felles er hjelpere: `pathAndFormat` fikk parameteren `standard` i stedet for uttrykket som sto kopiert i fire kommandoer, og `positionalAndJSON` i stedet for løkken som `gate` og `merge` delte. `pathAndFormat` står på grensen med cc 8 og fire parametere. Filene har til sammen 575 linjer mot 418, på grunn av deklarasjonene. Kontrollen av dekningen kjørte 76 endringer, og 56 ble ikke fanget; elleve tester kom til før refaktoreringen, blant annet `Golden/cli/help.txt`, laget av `fate help` på master. Utføreren sammenlignet 170 tilfeller og revisoren 159, med like utdata, exit-koder og tilstand i repoet. At `--json` to ganger godtas av `check`, `front`, `hasse`, `scan` og `detect` og avvises av `content`, `gate` og `merge`, og at `fate help x` ignorerer resten, er beholdt fra master.
- **Snitt 8 (`GitObjectReader.blob` og `GitRunner.parseRaw`):** Prosedyrisk form, fordi bare dataene varierer. `BatchHeader` er hodet i svaret fra `cat-file --batch` og kan bare lages gjennom `init(_:for:)`, som kontrollerer i samme rekkefølge som master: formen og id-en, så typen, så størrelsen. `blob` skriver forespørselen, lager hodet, leser bytene og sjekker LF, og gikk fra 19 linjer og cc 7 (CodeScene målte 10) til 8 linjer og cc 3. `RawDiffHeader` er hodet for én post i `diff --raw`, og `change(_:path:at:objects:)` leser én post, så `parseRaw` gikk fra 30 linjer og cc 8 til 13 linjer og cc 3 (Bumpy Road borte). `GitError.unreadable` erstatter `failure`. Kontrollen av dekningen kjørte 35 endringer, og fire tester kom til før refaktoreringen: undermoduler i diffen, rekkefølgen på kontrollene av navn og objekt, og slettede plan-filer i `fate gate`. Utføreren sammenlignet 200 kjøringer på master og grenen med like utfall. Revisoren fant i første runde at den fraværende commiten i testene var en fast id på 40 tegn, så to tester feilet med SHA-256; runde 2 lar id-en få samme lengde som main i testrepoet. To eldre tester i `GateCLITests` har samme feil på master og er utenfor snittet.

### Spørsmål til fate-eier

- **Før godkjenning:** Skal en terskel bli en hard port, for eksempel en test som feiler når en funksjon i `Sources/` passerer en lengde? Eller holder det med CodeScene-sjekken som myk regel? **Avgjort (2026-12-14): myk regel.** CodeScene-sjekken på grenen mot master er regelen (fra snitt 3 uten PR), og ingen test måler lengde eller kompleksitet. En hard port ville kopiert det CodeScene måler, og blitt rød på dagens kode før refaktoreringen er ferdig. Spørsmålet kan tas opp igjen i snitt 9, når regelen skrives ned med tall fra snitt 2–8.
- **Før snitt 7:** Lukkes #49 av snittet, eller står spørsmålet om Swift Argument Parser åpent? **Avgjort (2026-12-21): #49 holdes åpen.** Snitt 7 delte parseren og kjøringen per kommando, men flaggene i hjelpeteksten og i `parse` holdes fortsatt like for hånd, nå inne i hver type. Om de skal komme fra én definisjon, i egen kode eller med Swift Argument Parser, står åpent i #49.

### Utenfor noden

- Stier som egen type (#48).
- Lesingen av git-trærne med `cat-file --batch` (FOM-21 snitt 8).
- `ContentDeclaration.lookupViolations` og `ContentFile.check`, som FOM-23 og FOM-24 utvider. Der tas lesbarheten i snittet som rører dem.

## Definition of Done

- [ ] Alle tester og golden-filer består uendret etter hvert snitt.
- [ ] Hver funksjon i tabellen står under tersklene, eller avviket er begrunnet i rapporten for snittet.
- [ ] Hver rapport sier hvilken form som er valgt etter testen i ## Mål, og hvorfor.
- [ ] `docs/arbeidsmaate.md` beskriver testen og tersklene.
