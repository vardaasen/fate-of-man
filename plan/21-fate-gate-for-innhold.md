---
id: FOM-21
title: "fate gate for innhold"
level: tactical
status: active
approved: true
depends_on: ["FOM-13", "FOM-16"]
tools: ["read", "edit", "bash"]
---

# FOM-21 · `fate gate` for innhold

> Oppfølgingsnode fra FOM-13 snitt 4 (ADR-006).

## Mål
`fate gate` håndhever CB0–CB5 på en fate-agentgren. Reglene, rekkefølgen og eksemplene står i [`docs/schema/content.md`](../docs/schema/content.md) under «Grensen i `fate gate` (CB)», «Filene leses fra git-trærne» og «Rekkefølgen reglene sjekkes i», og gjentas ikke her. `fate merge` bygger inndataene med `GateCommand.loadInput`, så reglene gjelder der også.

**Det noden bygger på:**
- **GateEngine leser `plan/` fra git-trærne:**
  - `GateCommand.loadInput` (`Sources/fate/Gate.swift`) henter `PlanSnapshot` for `base`, `head` og hovedgrenen med `GitRunner.planSnapshot(at:)`. Den bruker `git ls-tree -z --name-only <oid> -- plan/` og `git cat-file blob <oid>:<sti>`.
  - Bare `plan/*.md` på øverste nivå tas med, og filene dekodes som UTF-8.
  - Diffen kommer fra `diffChanges` (`git diff --name-status --no-renames -z`) og per commit fra `commitChanges`.
  - `GateEngine.evaluate` vurderer `GateInput` som rene data og gir `GateReport` med `GateViolation`, der regelen er en `GateRule`.
- **Det som mangler for fate-innhold:**
  - **Modus:** `planSnapshot` leser ikke modus. `parseNameStatus` gjør statusen `T`, for eksempel fil til symlenke, til `.modified` med lenkemålet som innhold. CB0 og CL1 trenger modusen fra treet (`100644`, `100755` eller `120000`).
  - **Andre stier:** Ingen lesing av `fate-content.json`, katalogene i `dirs` eller `log_dir` fra et git-tre. `GateInput` har ingen felt for fate-innhold.
  - **Bytes:** CB0 og CB1 sammenligner bytes. `planSnapshot` dekoder til `String` og avviser en blob som ikke er UTF-8.
  - **Kontrollen av et øyeblikksbilde:** `ContentChecker.check(root:reader:)` tar en `RepoReader`, men bare `FileSystemReader` kan lese symlenker og bytes. `PlanSnapshotReader` har ingen modus og ingen bytes. Kontrollen av `head` i gaten trenger en `RepoReader` over et git-tre.
  - **Regelnavn:** `GateRule` har ingen CB-regler, og JSON-formen til `fate gate` og `fate merge` har bare `GateRule` i `violations`.
- **Grunnlaget for vurderingen:**
  - **Deklarasjonen på `base`:** CB1–CB5 vurderes mot deklarasjonen på `base`, ikke på `head`. CB0 sørger for at de to er like.
  - **Aktøren:** Aktøren følger av grenen (beslutning 13 i `plan/13`): alt som er nytt i `base..head`, er skrevet av agenten.
- **Uten deklarasjon:** Et repo uten `fate-content.json` på `base` og `head` får samme resultat fra gaten som før. Det gjelder også fate-of-man selv.

## Snitt
Hvert snitt flytter sine eksempler fra `pendingCB` i `Tests/FateCoreTests/ContentExampleTests.swift` til eksemplene som kjøres gjennom gaten. Hvert har en rød test før koden. Rekkefølgen følger reglene: CB0 verner deklarasjonen som de andre vurderes mot.

- [x] **Snitt 1: CB0 og eksemplene gjennom gaten.**
  - En test lager et midlertidig git-repo av `base/` og `head/` i hvert eksempel og kjører gaten. Eksemplene har ingen `plan/`, så testen legger inn en minimal gyldig `plan/` med en executable node på begge sider. Ellers avviser `GateEngine` dem med `executable-node`.
  - `cbEksempelBestårKontrollenPåBaseOgHead` kjører i dag over `pendingCB`. Den skal kjøre over alle CB-eksemplene, så kontrollen av `base/` og `head/` ikke forsvinner når listen tømmes. `headExceptions` blir stående: kontrollen av `CB3-new-file-approved/head` alene gir CT2, og det er riktig.
  - Modus og bytes for `fate-content.json` leses fra begge trærne.
  - CB0 i `GateEngine`, med regelnavnet i `GateRule` og i JSON-formen.
  - Eksemplene: `CB0-declaration-changed`, `CB0-declaration-created`, `CB0-declaration-deleted`, en symlenket deklarasjon som testen lager, og de tre gyldige `gate-*`. De gyldige eksemplene flyttes her, så hvert senere snitt viser at de fortsatt består.
  - Eksisterende tester for `fate gate` og `fate merge` består uendret, og det viser at et repo uten deklarasjon får samme resultat som før.
- [x] **Snitt 2: CB1.**
  - Loggene under `log_dir` fra deklarasjonen på `base` leses som bytes fra begge trærne, og loggen på `base` er et prefiks av loggen på `head`.
  - Eksemplene: `CB1-changed-value-same-hash` og `CB1-deleted-event`.
- [x] **Snitt 3: CB2.**
  - De nye hendelsene er det som kommer etter prefikset fra CB1. Hver vurderes mot `writers` og `create.writers` på `base`.
  - Eksempelet: `CB2-revive-after-owner-edit`.
  - `GateInput` har etter snitt 2 fire uavhengige valgfrie felt (`baseDeclaration`, `headDeclaration`, `baseLogs`, `headLogs`), og `checkLogs` gir ingen brudd når ett av loggfeltene mangler. Når snittet utvider `GateInput`, samles fate-innholdet i én sum-type, så «deklarasjonen finnes, men loggene mangler» ikke kan uttrykkes (AGENTS.md §3, revisorens merknad i snitt 2).
- [x] **Snitt 4: CB3.**
  - En innholdsfil som er ny på grenen, starter med `create` med en tilstand i `create.states`.
  - Eksempelet: `CB3-new-file-approved`.
- [x] **Snitt 5: CB4.**
  - `fate_text` leses fra innholdsfilene på `base` og `head`. En ny hendelse på et felt av slaget `control` avvises når teksten er endret.
  - Eksempelet: `CB4-control-own-edit`.
  - `fate_text` sammenlignes mellom `base` og `head` etter id, ikke etter sti. Ellers kan agenten flytte en fil, endre teksten og kontrollere den selv, fordi en flyttet fil består CB3 (revisorens merknad i snitt 4).
- [x] **Snitt 6: CB5.**
  - `text_hash` i hver ny hendelse sammenlignes med avtrykket av `fate_text` på `head`.
  - Eksempelet: `CB5-hash-not-head`.
- [x] **Snitt 7: Kontrollen av `head` i gaten.**
  - CL1–CP kjøres på `head` gjennom en `RepoReader` over git-treet, med modus og bytes, bare for id-er uten brudd på CB.
  - Testen lager selv en gren som består CB0–CB5, men bryter en regel i CL1–CP på `head`, av et av de gyldige `gate-*`-eksemplene. Gaten avviser grenen med den regelen.
  - `CB3-new-file-approved` gir fortsatt bare CB3 gjennom gaten, og ikke CT2.
  - Før kontrollen legges inn, samles id-ene og loggene med brudd på CB i én type som `checkDeclared` gir ut sammen med bruddene. I dag bygges de opp bit for bit (`flaggedLogs`, `cb3.logs` og stiene fra CB4). Kontrollen av `head` får den mengden (utførerens anbefaling i snitt 6).
  - En ny logg uten fil som allerede har fått CB5, gir ikke CE2 i tillegg. En fil uten id som har fått CB3, har ingen id å holde utenfor og ingen logg (revisorens merknad i snitt 6).
- [x] **Snitt 8: Lesingen med `git cat-file --batch`.**
  - `GitRunner` leser filene i et tre med én `git cat-file --batch`, for plan-filene og for fate-innholdet, i stedet for én prosess per fil (#20).
  - Oppførselen er uendret: alle tester for `fate gate`, `fate merge` og eksemplene består uten endring, og golden-filene er uendret.
  - En test viser at antallet git-prosesser for en gren ikke vokser med antallet filer.
  - Utdata fra git som ikke har formen lesingen venter, gir en feil og aldri et tomt treff. I dag returnerer `GitRunner.treeEntry` `nil` hvis `git ls-tree -z` gir en post uten tabulator (revisorens merknad i snitt 1).
  - Stier som ikke er gyldig UTF-8, avvises fortsatt lukket når lesingen går fra `<oid>:<sti>` til objekt-id-er. I dag gjør `planSnapshot` og `parseNameStatus` stien om til tekst med U+FFFD, og `cat-file blob` feiler med exit 2 (revisorens merknad i snitt 7, se #48).
  - `ContentTreeReader.list` deles. De tre løkkene (leddene i stiene, innholdsfilene og loggene) gjør det samme med ulike nøkler, så én funksjon for navnene rett under et prefiks brukes på alle tre. CodeScene meldte «Bumpy Road» som forverring på PR-en for snitt 7. Sjekken på PR-en for snitt 8 viser ingen forverring.
- [x] **Snitt 9: Dokumentasjonen.**
  - «Kontrollen: `fate content check`» i `content.md` sier i dag at CB-reglene bygges senere. Det rettes.
  - README, `fate help` og `docs/begreper.md` kontrolleres mot de nye regelnavnene i utdataene til `fate gate` og `fate merge`.
  - CB1 i `content.md` beskriver linjegrensen: loggen på `base` må være et prefiks av loggen på `head` som slutter på en hel linje, ikke bare et byte-prefiks (`isEventPrefix`, snitt 2). Det samme gjelder en uleselig deklarasjon på `base`, som gir exit 2, og en logg på `head` som ikke er en vanlig fil, som gir CB1.
  - CB2 i `content.md` beskriver valgene under «Avgjort av fate-eier» (linjer som ikke kan leses, en annen id enn loggen og logger uten type), og raden for `CB2-revive-after-owner-edit` sier at fate-eier endret teksten på hovedgrenen før grenen ble laget.
  - CB3 i `content.md` beskriver valgene under «Avgjort av fate-eier»: ny fil etter sti, id fra frontmatter, ny fil uten logg eller uten id gir CB3, CB3 hoppes over for logger med brudd på CB1 eller CB2, og en ny logg uten fil gir CB5 (create har ingen tekst på `head`), ikke CE2. Rettet i snitt 9: koden og testen `nyLoggUtenNyFilErIkkeCB3` er fasit.
  - CB4 i `content.md` beskriver valgene under «Avgjort av fate-eier»: oppslag etter id, uleselig `fate_text`, duplikat id og slettet fil gir CB4, og endringer bare i frontmatter er ikke en endret tekst.
  - CB5 i `content.md` beskriver valgene under «Avgjort av fate-eier», og CB4 sier at en logg med brudd på CB4 ikke vurderes mot CB5.
  - «Grensen i `fate gate` (CB)» og «Rekkefølgen reglene sjekkes i» i `content.md` beskriver kontrollen av `head` etter «Avgjort av fate-eier»: git-treet, hva som holdes utenfor, hvilke brudd som meldes uansett, CL1 for navn som ikke er gyldig UTF-8, og exit 2 for andre lesefeil. README, `fate help` og `docs/begreper.md` sier at `fate gate` og `fate merge` kan melde CL1–CP med id-en fra `content.md`, i tillegg til CB0–CB5.
  - README og `fate help` sier, der de beskriver exit 2 for `fate gate` og `fate merge`, at en ny eller endret fil eller en plan-fil med navn som ikke er gyldig UTF-8 gir exit 2 med en melding om navnet, og at et svar fra git som ikke har formen gir exit 2. I fate-innholdet gir et slikt navn CL1.
- [x] **Snitt 10: Tester for valgene som ikke har test.** Snitt 9 fant valg under «Avgjort av fate-eier» som koden gjør, men som ingen test viser. FOM-30 refaktorerer `GateEngine` og `GitRunner` og bygger på at testene dekker oppførselen. Én test per valg, og alle er grønne mot koden slik den er. Snittet endrer ingen kode i `Sources/`; viser en test at koden avviker fra valget, stopper utføreren og rapporterer.
  - CB2 for en hendelse med en annen id enn loggen, og CB2 én gang for en logg uten type med samme `id_prefix`.
  - En logg som ikke er en vanlig fil på `base` (symlenke, katalog), regnes som fraværende i CB2.
  - CB5 når id-en finnes i to filer på `head`, og når filen er slettet på `head`.
  - CF på en fil som fantes fra før og har frontmatter som ikke kan leses, også når id-en har brudd på CB4 eller CB5.
  - Svar fra `git ls-tree` som ikke har formen (ukjent modus, ugyldig objekt-id, post uten tabulator), gir exit 2, som for `--batch`.
  - CD på `head` trenger ingen test: CB0 gjør den umulig å nå.
- [x] **Snitt 11: Tester for resten av valgene.** Snitt 10 og revisoren fant flere valg som koden gjør uten test. Samme regler som i snitt 10: ingen endring i `Sources/`, nøyaktig liste over regler, hver test gjort rød for hånd, og en test som er rød mot koden, stopper snittet. Revisoren har kjørt flere av tilfellene for hånd, og utfallet står i parentes.
  - CB2 for en tom linje og for ukjente nøkler som egne tilfeller (CB2).
  - En ny logg på `head` som er en symlenke, uten logg på `base` (CL1, ikke CB2).
  - CB3 for en ny fil der loggen ikke er en vanlig fil (CB3).
  - CB4 for `fate_text` som ikke kan leses på `base`, og for en innholdsfil som ikke er en vanlig fil.
  - CB4 for en id som finnes i to filer på `base` (["CB4", "CB4"]).
  - Flere CB5-brudd i samme logg (["CB5", "CB5"]), og en logg med både CB4 og en egen hendelse med feil avtrykk (["CB4", "CB4"]): hele loggen holdes utenfor CB5.
  - Kontrollen av `head`: en undermodul i en katalog i `dirs` gir ingen filer, og et ledd i stien i `dirs` som er en symlenke, gir CL1 gjennom gaten.
  - `feilSvarFraBatchGirExit2` sjekker også at stdout ikke har `"ok": true`.
  - Utenfor: `F_SETNOSIGPIPE` og at `--batch` avsluttes når lesingen feiler etter at stdin er lukket, hører til #21.
- [x] **Snitt 12: Dokumentasjonen for valgene i snitt 10 og 11.** `content.md` beskriver valgene som snitt 10 og 11 har test for, med testen som belegg, og README og `fate help` nevner svar fra `ls-tree` med feil form der de beskriver exit 2.

## Notat
- **Oppsett:** Noden kjøres med utfører og revisor etter [`docs/arbeidsmaate.md`](../docs/arbeidsmaate.md).
- **Beslektede issues:** De nevnes her, men løses ikke i noden.
  - **#31:** `fate content check` gir exit 0 med 0 filer når en deklarert katalog mangler. Gaten leser de samme katalogene fra git-trærne, så svaret på #31 gjelder også kontrollen av `head` i snitt 7.
  - **#33:** Hvilken gren er hovedgrenen i `fate merge`? `fate gate` får hovedgrenen med `--main`, men `fate merge` bruker grenen som er sjekket ut. CB-reglene vurderer `base`, og den følger av hovedgrenen.
- **Avgjort av fate-eier:**
  - **Regelnavn (snitt 1):** CB-reglene heter `CB0`–`CB5` i `GateRule` og i JSON, som i `content.md`, i eksempelnavnene og som id-ene i `fate check plan` (F, I1, G1 …). Navnene i kebab-case gjelder bare de eksisterende gate-reglene.
  - **Brudd i `head` (snitt 7):** Et brudd på CL–CP i `head` er én `GateRule` som bærer `ContentRule` som verdi, ikke ett tilfelle per regel og ikke regelen i meldingsteksten (AGENTS.md §3). I JSON skrives regelen som id-en i `content.md`, for eksempel `CL1` eller `CT2`.
  - **Lesingen av git-trærne (snitt 8, fra #20):** Gaten leser filene i trærne med én `git cat-file --batch` per kjøring av `fate gate` eller `fate merge` (snitt 8 valgte én per kjøring, ikke én per tre), ikke én `git cat-file blob` per fil. I dag starter gaten én prosess per endret fil per commit, i tillegg til plan-filene i tre øyeblikksbilder, og med fate-innhold blir det flere filer. Det er et eget snitt etter regelen om én leveranse: det endrer hvordan alt leses, ikke en regel. Utdataene fra `fate gate` er uendret.
  - **CB2 (snitt 3):** Gaten feiler lukket: en ny linje som ikke kan leses som en hendelse (ugyldig JSON, ukjente nøkler, tom linje), en hendelse med en annen id enn loggen, og en logg uten type med samme `id_prefix` gir CB2, den siste én gang for hele loggen. En logg på `base` som ikke er en vanlig fil, telles som fraværende, så hele loggen på `head` er nye hendelser. En logg på `head` som ikke er en vanlig fil, gir ikke CB2, men CB1 eller CL1. Et brudd på CB1 gir ikke i tillegg CB2 for samme logg.
  - **CB3 (snitt 4):** En fil er ny når stien finnes på `head` og ikke som vanlig fil på `base`; en fil som ikke er en vanlig fil på `base`, regnes som fraværende, som i CB1 og CB2. Id-en leses fra frontmatter, fordi filnavnet er fritt. En ny fil uten logg (eller med en logg som ikke er en vanlig fil) eller uten gyldig id gir CB3. CB3 vurderes ikke for en logg med brudd på CB1 eller CB2. En ny logg uten ny fil er ikke CB3. Den gir CB5, fordi create ikke har noen tekst på `head`, og CE2 holdes da utenfor i kontrollen av `head` (snitt 9 fant at koden gjør dette, ikke CE2 som stod her). En flyttet fil består CB3, fordi loggen er uendret, og en endret tekst går tilbake med `regress`. Et duplikat (ny fil med en id som finnes) fanges av CG1 i snitt 7. Filer som ikke er vanlige filer på `head`, og filer utenfor `dirs`, vurderes ikke (CL1 i snitt 7).
  - **CB4 (snitt 5):** `fate_text` slås opp etter id i frontmatter på hver side, ikke etter sti. Gaten feiler lukket med CB4 når `fate_text` ikke kan leses på en av sidene (ingen overskrift, ugyldig frontmatter eller ikke en vanlig fil), når id-en finnes i flere filer på en side, og når innholdsfilen er slettet på `head`. En ny fil uten tekst på `base` regnes som endret (beslutning 8). Endringer bare i frontmatter er ikke en endret tekst. CB4 vurderes ikke for logger med brudd på CB1, CB2 eller CB3.
  - **CB5 (snitt 6):** Regelen gjelder `create` og `set` for alle slag felt, og avtrykket slås opp etter id på `head`. Gaten feiler lukket med én CB5 per ny hendelse når `fate_text` på `head` ikke kan leses, når id-en finnes i flere filer, og når filen er slettet. En logg med brudd på CB1–CB4 vurderes ikke mot CB5 (hele loggen ved CB4), så en kontroll av en endret tekst med feil avtrykk gir bare CB4. `pendingCB` er fjernet, og alle CB-eksemplene kjøres gjennom gaten.
  - **Testene (snitt 10):** «Regnes som fraværende» i CB2 betyr også at CB1 er stille når loggen på `base` ikke er en vanlig fil. «Frontmatter som ikke kan leses» gir CF ved siden av CB4 eller CB5, både for ugyldig YAML og når den avsluttende `---` mangler (revisoren kjørte den siste).
  - **Testene (snitt 11):** En innholdsfil som er en symlenke på `head`, gir `["CB4", "CB4", "CL1"]`: CL1 fordi symlenken ikke har noen id, og et brudd uten id meldes alltid. En ny undermodul som peker på en commit, gir exit 2 i diff-lesingen; det er #58. De siste testhullene (CB4 for en symlenket innholdsfil på `base`, frontmatter uten avsluttende `---`, en symlenket katalog i `dirs` og `fate merge` med brudd på CB eller CL–CP) er flyttet til snitt 1 i FOM-30, der testene trengs før refaktoreringen.
  - **Kontrollen av `head` (snitt 7):** `ContentChecker.check` kjører på `head` gjennom `ContentTreeReader` over git-treet. Id-er, logger og filer med brudd på CB (`ContentFlags`) holdes utenfor; en ny fil uten id som har fått CB3, holdes utenfor etter sti. Brudd som ikke hører til én id, meldes alltid: CL1 for deklarasjonen, en symlenket katalog i `dirs` eller `log_dir` eller et ledd i stien, og en symlenket fil uten id; CD-*; CG uten en id med brudd på CB; og CF for en fil uten gyldig id som ikke har fått CB3. En symlenket `log_dir` på `head` gir derfor CB1 per logg og CL1 for katalogen. Frontmatter som ikke kan leses på en fil som fantes fra før, gir CF selv om id-en har CB4 eller CB5. Et navn som ikke er gyldig UTF-8, gir CL1. Andre lesefeil fra git-treet gir exit 2 (`unreadableContent`), som en uleselig deklarasjon på `base`. En undermodul gir ingen filer. `GateRule` er `content(ContentRule)` og skriver id-en fra `content.md`.
  - **Lesingen (snitt 8):** `GitObjectReader` slår opp objektene med objekt-id fra `git ls-tree -z` og `git diff --raw -z --no-abbrev`. Et svar fra `--batch` eller `ls-tree` som ikke har formen (feil hode, `missing`, feil type, feil lengde, ukjent modus, ugyldig objekt-id, post uten tabulator), gir exit 2, aldri et tomt treff. En ny eller endret fil, eller en plan-fil, med navn som ikke er gyldig UTF-8, gir exit 2 med en melding om navnet (`invalidPathName`); en slettet fil med et slikt navn leses ikke og består som før (#48). Skrivingen til `--batch` bruker `F_SETNOSIGPIPE`, og prosessen avsluttes også når lesingen feiler. `GitPath` dekoder strengt og skriver ugyldige bytes som `\xff`; den er ikke typen for stier i #48. For fate gate på grenen for snitt 8 gikk antallet git-kall fra 126 til 18.

## Definition of Done
- [x] Hver CB-regel avviser sitt eksempel i `docs/schema/content-examples/invalid/` med nøyaktig regelen i navnet, og en symlenket deklarasjon avvises med CB0.
- [x] De tre `gate-*`-eksemplene i `valid/` består.
- [x] Alle CB- og `gate-*`-eksemplene kjøres gjennom gaten (`alleCBEksemplerKjøresGjennomGaten`; `pendingCB` er fjernet i snitt 6), og kontrollen av `base/` og `head/` kjører fortsatt for alle.
- [x] En gren som består CB0–CB5, men bryter en regel i CL1–CP på `head`, avvises av gaten med den regelen. `CB3-new-file-approved` gir bare CB3.
- [x] `docs/schema/content.md` beskriver CB-reglene som bygd. README og `fate help` stemmer med utdataene til `fate gate` og `fate merge`. Samsvaret for `fate merge` bygger på at den bruker samme `loadInput` og `evaluate` som `fate gate`; revisorene har sjekket det for hånd, og testen står i FOM-30 snitt 1.
- [x] Gaten leser filene i et tre med én `git cat-file --batch`, og antallet git-prosesser vokser ikke med antallet filer.
- [x] Eksisterende tester for `fate gate` og `fate merge` har uendret oppførsel. Snitt 11 gjorde sjekken for `"ok": true` strengere i fire eldre tester (`stdoutSaysOK`); koden er uendret.
- [x] Hvert valg under «Avgjort av fate-eier» som `content.md` beskriver, har en test, bortsett fra det som ikke kan nås (CD på `head`). Testhullene som gjenstår, står i FOM-30 snitt 1 og beskrives ikke i `content.md`.
- [x] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0.
