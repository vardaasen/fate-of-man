---
id: FOM-28
title: "Reglene som fate-innhold"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-13", "FOM-21"]
tools: ["read", "edit", "bash"]
---

# FOM-28 · Reglene som fate-innhold

> Oppfølgingsnode fra FOM-13 snitt 9 («Hjelpediagrammer (#13) og regler (#26)» i ADR-006, issue #26).

## Mål
Reglene er fate-innhold med en egen innholdstype. Graden (`enforcement`: `hard_port`, `myk_regel` eller `mangler`) er et felt av slaget `computed` som `fate scan` beregner, og som ikke lagres. «Følger av» og «støtter» er felt av slaget `edge`. Kontrakten står i [`docs/schema/content.md`](../docs/schema/content.md), og avgrensningen og vernet av regler som data i repoet i ADR-006 i [`docs/decisions.md`](../docs/decisions.md). Gradene og de fem kontroll-lagene står i [`docs/kontrollflyt-5-lag.md`](../docs/kontrollflyt-5-lag.md). Ingen av dem gjentas her.

**Det typen kan bruke uendret:**
- **Deklarasjonen:** En type i `fate-content.json` med egne `dirs`, eget `id_prefix`, `states`, `create`, `forward`, `backward` og `regress`. Regelteksten er `fate_text`, så en endret regel går tilbake fra sluttilstanden som en tekst.
- **«Følger av» og «støtter»:** To `edge`-felt. CG2 sjekker at målene finnes og er regler. CG3 sjekker hvert felt for seg når `acyclic` er `true`.
- **Loggen:** Hendelsesloggen, `writers` og CT1–CT5 gjelder uendret.
- **Ikke lagret:** CF4 forbyr allerede felt av slaget `computed` i frontmatter, så graden kan ikke skrives inn for hånd.

**Hvordan `computed` beregnes i dag, og hva graden trenger:**
- **I dag:** `computed` er bundet til lesetiden.
  - `content-types.schema.json` krever `values: ["innenfor", "under", "over"]` og `from`, et felt av slaget `value` med `type: integer`.
  - `ContentDeclaration` har `case computed(from:)`, og `computedField` antar høyst ett slikt felt per type.
  - `ContentReplay.effective` regner verdien i kjernen av ordene i `fate_text` og målet i `from`, og gir `skipped` ved et annet avtrykk enn teksten nå.
  - `ContentChecker` fyller `readingTime` i `ContentFileResult` fra `computedField`, uansett hva slags `computed` feltet er.
- **Det graden trenger:** Graden har andre verdier og ingen `from`. Den kan ikke regnes av filen selv, fordi den avhenger av repoet utenfor fate-innholdet (hooks, `fate gate`, CI).
  - *En ny variant:* Det trengs en ny variant av `computed` i skjemaet, i `ContentDeclaration` og i CD2. Varianten sier hvilken kilde som beregner verdien.
  - *Verdimønsteret:* Verdiene skal være de samme som i `fate scan`: `hard_port`, `myk_regel` og `mangler`. Identifikatoren er begrepet (`docs/begreper.md`). Verdimønsteret i kontrakten er `^[a-z0-9æøå][a-z0-9æøå-]*$` (`ContentSchema.valuePattern`, `$defs.value` i `content-types.schema.json` og verdiene i `content-event.schema.json`), og det tillater ikke `_`. Det gjelder også `in` i `requires`. Mønsteret må derfor utvides til å tillate `_`.
  - *`fate content check`:* Den kan ikke beregne graden, og må vise den som ikke beregnet. `readingTime` fylles bare fra lesetiden, og er `null` for graden.
- **Det `fate scan` trenger:**
  - *Graden per `layer`:* `Scanner` (`Sources/FateCore/Scan/Scanner.swift`) beregner graden per `layer` av bevis (`Evidence` med `Enforcement` og `EvidenceCoverage`, `ScanModel.swift`) fra hooks, innstillingene for harnessene og git-hooks. `layerEnforcement` gir `hard_port` bare når et bevis dekker alle aktører.
  - *Graden per regel:* Den finnes ikke. Den krever en kobling fra hver regel til det som håndhever den, og at `fate scan` leser fate-innholdet. Det gjør den ikke i dag.
  - *Utdataene:* `ScanReport`, JSON-formen og golden-filene `scan-healthy.json` og `scan-healthy-with-invalid-node.json` har ingen regler.

**Hvor reglene står i dag:**
- **AGENTS.md:** Stopp-porten (§2), invariantene (§3, som bare fate-eier kan endre) og reglene for rollene (§5).
- **`docs/kontrollflyt-5-lag.md`:** Hvordan hvert `layer` håndheves, med graden i prosa.
- **Koden:** Reglene som håndheves maskinelt, som `GateRule` (`protect-approved`, `no-machine-paths` …), vakten for `approved`, `contract_drift` og _Avoid_-tabellen.

**Regelfilene og AGENTS.md** (avgjort av fate-eier):
- **Sannheten:** Regelfilene i `docs/regler/` er sannheten. AGENTS.md er en projeksjon av dem.
- **Markørene:** Reglene skrives inn i AGENTS.md mellom faste markører, fordi harnessene leser AGENTS.md som kontekst og trenger hele regelteksten der.
- **Avvik:** Avvik sjekkes som for golden-filene. Projeksjonen lages på nytt og sammenlignes med det som står mellom markørene.
- **Hvem redigerer:** Fate-eier redigerer regelfilene, ikke reglene i AGENTS.md.
- **Forkastede alternativer:**
  - *Henvisning:* AGENTS.md viser bare til filene. Forkastet fordi harnessene da ikke får regelteksten som kontekst.
  - *Id-er i AGENTS.md:* Reglene står i AGENTS.md, og filene bærer graden og kantene. Forkastet fordi regelteksten da har to steder.

**Reglene for fate-of-man og gaten:**
- **Deklarasjonen:** Reglene for fate-of-man selv gjør at fate-of-man får sin egen `fate-content.json`. Fate-eier committer den når FOM-21 er levert, som første steg i snitt 4.
- **CB-reglene:** Etter FOM-21 gjelder CB0–CB5 da for alle grener i fate-of-man. Deklarasjonen kan bare opprettes og endres av fate-eier på hovedgrenen (CB0). Loggene for reglene vernes av CB1 og CB2.
- **Hvem skriver:** `create.writers` og `state.writers` er bare `owner`.
  - En agent kan derfor ikke opprette en regelfil med logg på en gren som består gaten (CB2), og kan ikke flytte tilstanden til en regel.
  - Agenten kan endre regelteksten på en gren. Da går regelen tilbake, og endringen vises i diffen.
- **Avhengigheten:** ADR-006 sier at regler som ligger som data i repoet, må vernes av gaten, og FOM-27 (svar 5) utsetter fate-of-mans egen deklarasjon til FOM-21 er levert. Derfor avhenger noden av FOM-21.

**«Følger av» og «støtter»** (avgjort av fate-eier):
- **«Følger av»:** `acyclic: true`. Feltet er en avledning, fra en regel til den den kommer fra, for eksempel «regler bare i AGENTS.md» følger av SSOT.
- **«Støtter»:** `acyclic: false`, fordi to regler kan støtte hverandre.

## Snitt
Hvert snitt med en regel har eksempler i `docs/schema/content-examples/` og en rød test før koden. Et eksempel for regler har sin egen deklarasjon, fordi den felles deklarasjonen beskriver tekster.

- [ ] **Snitt 1: Typen for regler.**
  - Et gyldig eksempel med sin egen deklarasjon og en type for regler.
    - Regelteksten er `fate_text`.
    - «Følger av» er et `edge`-felt med `acyclic: true`, og «støtter» et `edge`-felt med `acyclic: false`.
    - `create.writers` og `state.writers` er `owner`.
  - **Ugyldige eksempler:**
    - Et mål som ikke finnes, gir CG2.
    - En sykel i «følger av» gir CG3. En sykel i «støtter» er gyldig.
    - En regel opprettet av `agent` gir CT4.
  - Ingen endring i kjernen er ventet. Det blir ingen ny regel i `ContentRule`, så antallet regler i `ExampleCoverageTests.reglene` og golden-filene for `fate content check` er uendret.
- [ ] **Snitt 2: Graden som felt av slaget `computed`.**
  - En ny variant av `computed` for graden, med verdiene `hard_port`, `myk_regel` og `mangler`, uten `from`, i `content-types.schema.json`, `ContentDeclaration` og CD2. Koblingen fra regelen til det som håndhever den, er et felt etter svaret på spørsmål 3.
  - Verdimønsteret utvides til å tillate `_`, i `content-types.schema.json`, `content-event.schema.json`, `ContentSchema.valuePattern` og `ContentSchemaDriftTests`. Eksisterende eksempler gir samme resultat.
  - `fate content check` beregner ikke graden og viser den som ikke beregnet, slik fate-eier har bestemt (spørsmål 5). `readingTime` fylles bare fra lesetiden, og er `null` for graden. Lesetiden for tekster er uendret.
  - Eksisterende eksempler og golden-filer for `fate content check` gir samme resultat. Gir snittet en ny regel, sier det hvilke låste tall og golden-filer som endres.
- [ ] **Snitt 3: `fate scan` beregner graden per regel.**
  - `fate scan` leser fate-innholdet når `fate-content.json` finnes. For hver regel slår den opp koblingen fra snitt 2 i bevisene den allerede samler, og beregner graden med de samme reglene som for et `layer`.
  - Graden vises i tekst og i JSON-formen til `fate scan`, slik fate-eier har bestemt (spørsmål 6).
  - Får JSON-formen et felt for reglene som skrives også når det er tomt, endres `scan-healthy.json` og `scan-healthy-with-invalid-node.json` i dette snittet, og bare med det feltet. Utelates feltet når det ikke finnes regelfiler, er de uendret. Tekstutdataene for et repo uten regelfiler er uendret i begge tilfeller.
- [ ] **Snitt 4: Reglene for fate-of-man.**
  - **Første steg:** Fate-eier committer `fate-content.json` for fate-of-man på hovedgrenen (CB0).
  - **Utførerens del:**
    - Utføreren skriver regelfilene i `docs/regler/` for reglene i AGENTS.md (§2, §3 og rollene i §5), og `create`-hendelsene med `actor: owner`.
    - Filene skrives med filverktøyene og committes ikke, slik endringer i `plan/` (§5 punkt 4). `create.writers` er bare `owner`, så de kan ikke komme inn gjennom en fate-agentgren.
    - Utføreren lister filene for fate-eier, som committer dem på hovedgrenen.
  - **Sjekkene:** `fate content check`, `fate scan` og `fate gate` består for fate-of-man med deklarasjonen og regelfilene.
- [ ] **Snitt 5: Projeksjonen til AGENTS.md.**
  - Projeksjonen skriver regelteksten fra filene i `docs/regler/` inn i AGENTS.md mellom faste markører, med kommandoen fate-eier velger (spørsmål 7).
  - Avvik sjekkes som for golden-filene: projeksjonen lages på nytt og sammenlignes med det som står mellom markørene. Et avvik meldes der fate-eier har bestemt.
  - **Første projeksjon:** Den første projeksjonen endrer AGENTS.md. Utføreren skriver endringen med verktøyet og lister den for fate-eier, som committer den (§3).
  - Et repo uten regelfiler eller uten markører gir samme utdata som før.
- [ ] **Snitt 6: Dokumentasjonen.**
  - `content.md` beskriver typen for regler, varianten av `computed` og det utvidede verdimønsteret.
  - `docs/kontrollflyt-5-lag.md` beskriver graden per regel ved siden av graden per `layer`.
  - `docs/begreper.md` får begrepene regel og grad, og beskriver projeksjonen til AGENTS.md.
  - README og `fate help` kontrolleres mot utdataene fra `fate scan` og kommandoen for projeksjonen.

## Notat
- **Oppsett:** Noden kjøres med utfører og revisor etter [`docs/arbeidsmaate.md`](../docs/arbeidsmaate.md).
- **Avgjort av fate-eier:**
  - **AGENTS.md (snitt 4 og 5):** Regelfilene er sannheten, og AGENTS.md er en projeksjon av dem.
    - Reglene skrives inn i AGENTS.md mellom faste markører, fordi harnessene leser AGENTS.md som kontekst og trenger hele regelteksten der.
    - Avvik sjekkes som for golden-filene: projeksjonen lages på nytt og sammenlignes.
    - Fate-eier redigerer regelfilene, ikke reglene i AGENTS.md. Snitt 5 lager projeksjonen og sjekker avvik.
  - **Plasseringen (snitt 4):** Regelfilene ligger i `docs/regler/`. Fate-eier committer `fate-content.json` for fate-of-man når FOM-21 er levert, som første steg i snitt 4.
  - **Kantene (snitt 1):** «Følger av» har `acyclic: true`. «Støtter» har `acyclic: false`, fordi to regler kan støtte hverandre.
  - **Hvem skriver (snitt 1):** `create.writers` og `state.writers` er bare `owner`, slik §3 forutsetter. Agenten kan endre regelteksten på en gren. Da går regelen tilbake, og endringen vises i diffen.
- **Spørsmål til fate-eier:**
  - **Spørsmål 3. Koblingen til det som håndhever, før snitt 2:** Hvordan knyttes en regel til det som håndhever den, så `fate scan` kan beregne graden? Mulige svar:
     - en lukket liste av kilder som Fate kjenner (`GateRule`, en hook, `contract_drift`, CI);
     - en id per bevis i `Scanner`;
     - et felt av slaget `value` med `enum_list`.

     Hva er graden når en regel har flere håndhevere med ulik grad?

     Et konkret tilfelle (fra #15): `fate scan` gir i dag L5 `hard_port` med dekning `all_actors` for hver `.yml`-fil i `.github/workflows` (`Scanner.swift`), selv om beviset sier at den bare blokkerer hvis branch-beskyttelsen krever det. `docs/kontrollflyt-5-lag.md` kaller L5 myk regel ett sted og regner CI som `all_actors` et annet. Svaret må si om CI uten verifisert branch-beskyttelse gir `hard_port` eller `myk_regel`, med samme begrunnelse som for git-hooks i ADR-005.
  - **Spørsmål 5. Graden i `fate content check`, før snitt 2:** Hvordan vises en grad som ikke er beregnet? Kan fate-eier godta `mangler` med `accepted`, som for lesetiden, når en regel bevisst bare er et ønske?
  - **Spørsmål 6. Utdataene fra `fate scan`, før snitt 3:** Får JSON-formen et nytt felt for reglene, og skrives det når det ikke finnes regelfiler? Gjør en regel med `mangler` skanningen rød, eller vises den bare?
  - **Spørsmål 7. Projeksjonen, før snitt 5 (nytt):** Hvilken kommando skriver projeksjonen inn i AGENTS.md, og hvor meldes et avvik: i `fate scan`, i en test, eller begge? Hvordan ser markørene ut?
- **Utenfor noden:**
  - **FateMonitor:** Visningen av reglene og gradene i FateMonitor hører til en senere node.
  - **Ordboka:** Ordboka i #26 (begreper som data, der `docs/begreper.md` blir en projeksjon og hvert forbudt synonym blir en _Avoid_-regel, se kommentaren på issuet) hører til en senere node.
  - **Banen per node:** Banen per node (#24) er ikke innhold (ADR-006).
  - **Vern i gaten:** Vern i gaten som bare gjelder regler, utover CB0–CB5 fra FOM-21, hører til en senere node.

## Definition of Done
- [ ] **Snitt 1:** Følgende er oppfylt:
  - Et gyldig eksempel med en type for regler, regeltekst i `fate_text`, en sykel i «støtter» og kanter i «følger av» består `fate content check`.
  - Et mål som ikke finnes, gir nøyaktig CG2.
  - En sykel i «følger av» gir nøyaktig CG3.
  - En regel opprettet av `agent` gir nøyaktig CT4.
  - `ExampleCoverageTests.reglene` og golden-filene for `fate content check` er uendret.
- [ ] **Snitt 2:** Følgende er oppfylt:
  - En deklarasjon med varianten av `computed` og verdiene `hard_port`, `myk_regel` og `mangler` består CD.
  - En deklarasjon der varianten har feil verdier eller en `from`, avvises med nøyaktig CD-* eller CD2.
  - Graden i frontmatter gir CF4.
  - `fate content check` viser graden som ikke beregnet, med `reading_time` lik `null`.
  - `ContentSchemaDriftTests` sjekker det utvidede verdimønsteret.
  - Lesetiden og alle eksisterende eksempler gir samme resultat.
- [ ] **Snitt 3:** `fate scan` beregner graden per regel for et eksempelrepo med regelfiler og bevis for `hard_port`, `myk_regel` og `mangler`, i tekst og JSON. For et repo uten regelfiler er tekstutdataene uendret. `scan-healthy.json` og `scan-healthy-with-invalid-node.json` er uendret, eller endret bare med feltet for reglene, etter svaret på spørsmål 6.
- [ ] **Snitt 4:** `docs/regler/` har regelfiler med logger for reglene i AGENTS.md, committet av fate-eier. `fate content check`, `fate scan` og `fate gate` gir exit 0 for fate-of-man med deklarasjonen.
- [ ] **Snitt 5:** Følgende er oppfylt:
  - Projeksjonen gir regelteksten fra `docs/regler/` mellom markørene i AGENTS.md.
  - En endret regelfil uten ny projeksjon, og en endret tekst mellom markørene, gir hver et avvik der fate-eier har bestemt, vist med tester.
  - Et repo uten regelfiler eller markører gir samme utdata som før.
- [ ] **Snitt 6:** `content.md`, `docs/kontrollflyt-5-lag.md` og `docs/begreper.md` beskriver reglene, graden og projeksjonen. README og `fate help` er kontrollert.
- [ ] Alle eksisterende eksempler for innhold og plan-noder gir samme resultat som før. `fate scan` gir uendret utdata for repoer uten regelfiler, også golden-filene, unntatt det snitt 3 sier.
- [ ] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0 etter hvert snitt.
