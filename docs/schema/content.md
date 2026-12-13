# Skjema for fate-innhold

Normativ definisjon av [fate-innhold](../begreper.md#fate-innhold): filer med egne id-er, kanter og tilstander ved siden av `plan/`, som ikke er arbeid. Begrepene står i [`begreper.md`](../begreper.md), og beslutningen i [ADR-006](../decisions.md). Dette dokumentet eier deklarasjonen, feltene, loggen, avtrykket, reglene og [`examples`](../begreper.md#examples) i `content-examples/`.

- **Maskinlesbar del (JSON Schema 2020-12):**
  - [`content-types.schema.json`](./content-types.schema.json) dekker filreglene CD-* for deklarasjonen.
  - [`content-frontmatter.schema.json`](./content-frontmatter.schema.json) dekker den faste delen av CF-* (id-en). Resten av feltene deklareres av typen.
  - [`content-event.schema.json`](./content-event.schema.json) dekker CE-* for én hendelse.
- **Reglene som krever oppslag** (CL1, CD1–CD3, CF1–CF4, CE1–CE3, CG*, CT*, CP1 og CB*) kan ikke uttrykkes i JSON Schema og er definert bare her.
- **Eksemplene:** [`content-examples/`](./content-examples/). En implementasjon er korrekt når den godtar alt i `valid/` og avviser hvert eksempel i `invalid/` med nøyaktig den regelen filnavnet angir. Eksemplene ligger ikke i `examples/`, fordi testene for plan-noder leser alt der.
- **Modellen for plan-noder** ([`plan-node.md`](./plan-node.md)) er uendret. Fate-innhold har ingen `depends_on`, `eligible`, `executable` eller fate-front, og en innholdsfil er ikke en `node`.

Regelprefikset er `C` (content), med en bokstav til for gruppen: `CL` vanlige filer (ikke symlenker), `CD` deklarasjonen, `CF` innholdsfilen, `CE` loggen, `CG` grafen, `CT` avspillingen av loggen, `CP` projeksjonen og `CB` grensen i `fate gate`.

## Filene i et prosjekt

```text
fate-content.json        deklarasjonen, i roten av repoet
plan/                    nodene, som før
<dir>/<fil>.md           innholdsfilene, i katalogene typen deklarerer
<log_dir>/<id>.jsonl     én hendelseslogg per innholds-id
```

I Wrapped-prosjektet blir det `fate-content.json`, `noder/` (tekstene), `ruter/` (når noden for ruter kommer) og en loggkatalog. Eksemplene bruker `tekster/` og `logg/`.

## Deklarasjonen (`fate-content.json`)
Deklarasjonen sier hvilke kataloger som er fate-innhold, og hvilken [fate-innholdstype](../begreper.md#fate-innholdstype) hver har. Den ligger i roten av prosjektets repo (beslutning 2). Poolen gir bare en mal. Formatet er JSON, fordi deklarasjonen er nøstet og skal leses uten nye avhengigheter.

| Felt | Type | Betyr |
| :--- | :--- | :--- |
| `version` | `1` | Versjonen av dette skjemaet |
| `log_dir` | relativ katalog | Der loggene ligger |
| `types` | objekt: navn → type | Innholdstypene. Navnet er `^[a-z][a-z0-9_]*$`, for eksempel `text` |

### En innholdstype

| Felt | Type | Betyr |
| :--- | :--- | :--- |
| `dirs` | liste av relative kataloger | Katalogene med filer av denne typen. Hver `.md`-fil direkte i katalogen er en innholdsfil |
| `id_prefix` | `^[A-Z][A-Z0-9]*$` | Prefikset i id-ene, for eksempel `TX` i `TX-3` |
| `fate_text` | `{ "heading": "## Tekst" }` | Hvordan [`fate_text`](../begreper.md#fate_text) avgrenses (se under) |
| `fields` | objekt: navn → felt | Feltene, med slag og [`writers`](../begreper.md#writers) |
| `states` | ordnet liste av verdier | Tilstandene, fra den første til sluttilstanden. Rekkefølgen gir «tidligere» |
| `create` | objekt | Hvilke tilstander innholdet kan opprettes i, hvem som kan opprette det, og eventuelt et felt som settes ut fra aktøren |
| `forward` | liste av `{from, to, requires?}` | Overgangene fremover, med krav |
| `backward` | `any_earlier` \| `none` | Om tilstandens `writers` kan flytte innholdet til hvilken som helst tidligere tilstand |
| `regress` | objekt: tilstand → tilstand | [fate-tilbakegang](../begreper.md#fate-tilbakegang): hvilken tilstand en tilstand går tilbake til når `fate_text` er endret etter at den ble satt |
| `reading` | `{words_per_minute, tolerance_percent}` | Parametrene for et felt av slaget `computed`. Påkrevd når typen har et slikt felt |

### Feltene
Hvert felt har et slag (`kind`). Slaget avgjør hvor verdien bor, hvem som kan sette den, og hva som skjer når `fate_text` endres.

| `kind` | Bor | Settes av | Når `fate_text` endres | I Wrapped |
| :--- | :--- | :--- | :--- | :--- |
| `plain` | frontmatter | den som redigerer filen | uendret | `title`, `chain` (kjede) |
| `edge` | frontmatter, liste av id-er | den som redigerer filen | uendret | `requires` (forutsetter) |
| `state` | loggen, projisert i frontmatter | `writers` | etter `regress` | `state` (tilstand) |
| `value` | loggen, projisert i frontmatter | `writers` | uendret | `written_by` (skrevet-av), `source_type` (kildetype), `reading_target` (lesetid-mål) |
| `control` | loggen, projisert i frontmatter | `writers` | blir `reset` | `sources` (kilder), `style` (stil) |
| `accepted` | loggen, projisert i frontmatter | `writers` | tømmes | `accepted` (godtatt) |
| `computed` | ingen steder; beregnes | maskinen | beregnes på nytt | `reading_time` (lesetid) |

- **Navn:** Feltnavnene er engelske, som i `plan-node.md` (beslutning 1). Verdiene deklareres av typen, så Wrapped beholder `skisse`, `utkast`, `til-kontroll` og `godkjent`. Feltet av slaget `state` heter `state`, og feltet av slaget `accepted` heter `accepted`. En type har høyst ett av hver.
- **`writers`:** `owner` (fate-eier) og/eller `agent`. Det er tabellen over hvem som kan skrive hvilke hendelser: en hendelse som setter feltet *f*, kan bare skrives av en aktør i `f.writers`. Maskinen skriver aldri hendelser.
- **`value`:** `type` er `enum` (én verdi fra `values`), `enum_list` (unike verdier fra `values`) eller `integer` (≥ 0).
- **`control`:** `values` med `reset` som verdien før noen har kontrollert, og etter at `fate_text` er endret.
- **`accepted`:** `controls` lister feltene (av slaget `control` eller `computed`) der fate-eier kan godta avviket som vises nå.
- **`computed`:** Verdiene er `innenfor`, `under` og `over`, og `from` er et felt av slaget `value` med `type: integer` (målet i minutter). Se [lesetiden](#lesetiden).
- **`plain` og `edge`** er ikke en del av loggen. Hvem som kan endre dem på en fate-agentgren, er ikke en del av denne kontrakten (se ADR-006, konsekvenser).

### Opprettelse og overganger
- **`create.states`:** Tilstandene innholdet kan opprettes i. For tekster i Wrapped: `skisse` og `utkast`.
- **`create.writers`:** Hvem som kan opprette. Agenten oppretter bare på bestilling fra fate-eier; bestillingen er ikke synlig for kontrollen.
- **`create.actor_field`:** Et felt av slaget `value` som får verdien `values.<aktør>` ved opprettelsen. I Wrapped settes `written_by` til `agent` eller `forfatter`. Fate-eier kan senere sette `begge`.
- **`forward`:** De lovlige stegene fremover. Bare `state.writers` kan ta dem.
- **`requires`:** En liste av klausuler som alle må være oppfylt. Hver klausul er en liste av ledd der minst ett må være oppfylt:
  - `{ "field": f, "in": [...] }`: den effektive verdien av *f* er en av verdiene.
  - `{ "accepted": f }`: *f* står i den effektive verdien av `accepted`.
- **`backward: any_earlier`:** `state.writers` kan flytte innholdet til hvilken som helst tilstand som står tidligere i `states`, uten krav.

Kravet for `til-kontroll → godkjent` i Wrapped blir:

```json
[
  [{ "field": "sources", "in": ["kontrollert", "gjelder-ikke"] }],
  [{ "field": "style", "in": ["ren"] }, { "accepted": "style" }],
  [{ "field": "reading_time", "in": ["innenfor"] }, { "accepted": "reading_time" }]
]
```

## Innholdsfilene
En innholdsfil er Markdown med YAML-frontmatter, i en katalog fra `dirs`.

- **`id`** er påkrevd, er `^[A-Z][A-Z0-9]*-[0-9]+$` og begynner med `id_prefix` og `-`. Filnavnet er fritt.
- **Feltene** i frontmatter er `id` og feltene typen deklarerer, unntatt `computed`. Ukjente felt er ugyldige (CF1).
- **`plain` med `required: true`** må finnes. `edge` er en liste av unike id-er, og kan være tom.
- **Projiserte felt** (`state`, `value`, `control` og `accepted`) kan stå i frontmatter for å gjøre filen lesbar, men de er ikke sannheten. Står de der, må de være lik projeksjonen av loggen (CP1). De kan også utelates.
- **`fate_text`** er delen under overskriften fra `fate_text.heading` (se under). Den må finnes nøyaktig én gang (CF3).
- **Notater:** Alt annet i brødteksten er notater. I Wrapped er det Sentralt problem, Karakterer, Belegg og Fra dagens tekst. Notatene er verken felt eller `fate_text`, og de telles ikke med i `text_hash` eller lesetiden (beslutning 12). Kildestatus blir `sources` og `source_type`, og Lesetid blir `reading_target`.

## Hendelsesloggen
Sannheten om `state`, `value`, `control` og `accepted` er en [fate-hendelseslogg](../begreper.md#fate-hendelseslogg) som bare kan få nye hendelser (beslutning 13). Frontmatter er en [fate-projeksjon](../begreper.md#fate-projeksjon) av den.

- **Plassering:** Én logg per innholds-id, i `<log_dir>/<id>.jsonl`. Begrunnelsen står i ADR-006.
- **Format:** UTF-8 uten BOM. Én hendelse per linje, som et JSON-objekt (JSON Lines). Hver linje slutter med LF, også den siste (CE3). Tomme linjer og CR (også i CRLF) er ikke lov.
- **Rekkefølge:** Linjenes rekkefølge er hendelsenes rekkefølge. Det finnes ikke tidsstempel; git har tiden.
- **Bare nye hendelser:** En hendelse endres eller slettes aldri. Det håndheves på fate-agentgrenen av `fate gate` (CB1). Feil rettes med en ny hendelse.

### En hendelse

| Felt | Påkrevd | Betyr |
| :--- | :--- | :--- |
| `actor` | ja | `owner` eller `agent` |
| `action` | ja | `create` eller `set` |
| `id` | ja | Innholds-id-en. Lik filnavnet til loggen (CE1) |
| `field` | ved `set` | Feltet som settes. Ikke ved `create` |
| `value` | ja | Ved `create`: tilstanden innholdet opprettes i. Ved `set`: den nye verdien (streng, heltall eller liste etter feltets type; `accepted` er en liste av feltnavn) |
| `text_hash` | ja | [`text_hash`](../begreper.md#text_hash) av `fate_text` da hendelsen ble skrevet |

```json
{"actor": "owner", "action": "create", "id": "TX-1", "value": "utkast", "text_hash": "sha256:…"}
{"actor": "agent", "action": "set", "id": "TX-1", "field": "sources", "value": "kontrollert", "text_hash": "sha256:…"}
{"actor": "owner", "action": "set", "id": "TX-1", "field": "state", "value": "godkjent", "text_hash": "sha256:…"}
```

### Aktøren
Aktøren følger av grenen, slik `approved` gjør:
- Hendelser med `actor: owner` kommer fra hovedgrenen, der fate-eier committer.
- På en [fate-agentgren](../begreper.md#fate-agentgren) kan bare hendelser med `actor: agent` av agentens typer legges til (CB2).
- `fate gate` er grensen for loggen. Vakten (`fate guard`) er det ikke, og trengs ikke for den: det agenten skriver utenom filverktøyene, også gjennom skallet, kommer bare inn i hovedgrenen gjennom gaten.
- Kontrollen av et øyeblikksbilde (CT4) ser bare hva hendelsen påstår om aktøren. En egen identitet per agent er en senere utvidelse (ADR-006).

## `text_hash`
[`text_hash`](../begreper.md#text_hash) er SHA-256 av `fate_text` etter normalisering. To implementasjoner skal få samme svar for de samme bytene.

1. **Dekoding:** Filen leses som UTF-8. En BOM (`EF BB BF`) først i filen fjernes. Ugyldig UTF-8 gjør filen ugyldig (CF3).
2. **Linjeskift:** CRLF (`0D 0A`) blir LF (`0A`), og så blir en CR (`0D`) som står alene, LF.
3. **Linjer:** Teksten deles på LF.
4. **Frontmatter:** Er første linje `---`, hører alt til og med neste linje som er `---`, til frontmatter og hoppes over.
5. **Overskriften:** Overskriftslinjen er den linjen som, etter at mellomrom (`20`) og tabulatorer (`09`) på slutten er fjernet, er lik `fate_text.heading`. Den må finnes nøyaktig én gang utenfor kodeblokker (CF3).
6. **Seksjonen:** `fate_text` er linjene etter overskriftslinjen, til (men ikke med) neste linje utenfor en kodeblokk som er en ATX-overskrift med like mange eller færre `#`-tegn enn `heading`, eller til slutten av filen.

Kodeblokker, overskrifter og innrykk i steg 5 og 6 følger CommonMark:
- **Innrykk** er 0–3 mellomrom (`20`) først i linjen. Tabulatorer teller ikke som innrykk her. En linje med fire mellomrom eller mer først er verken en grense for en kodeblokk eller en overskrift.
- **En kodeblokk åpnes** av en linje utenfor en kodeblokk med innrykk og så minst tre `` ` `` eller minst tre `~`. Resten av linjen er fri.
- **En kodeblokk lukkes** bare av en senere linje med innrykk og så minst like mange av det samme tegnet som åpnet den, og ellers bare mellomrom og tabulatorer. ` ``` ` lukkes altså ikke av `~~~`, og ` ```` ` lukkes ikke av ` ``` `. Lukkes den ikke, varer den til slutten av filen.
- **En ATX-overskrift** er en linje med innrykk, 1–6 `#`-tegn og så et mellomrom, en tabulator eller linjeslutt. Nivået er antallet `#`-tegn.
7. **Normalisering:**
   - Mellomrom (`20`) og tabulatorer (`09`) på slutten av hver linje fjernes.
   - Tomme linjer først og sist fjernes.
   - Linjene settes sammen med LF, uten LF til slutt.
   - Ingenting annet endres: innrykk, mellomrom inne i linjen, andre blanke tegn og Unicode-formen beholdes som bytes. Det gjøres ingen Unicode-normalisering.
8. **Avtrykket:** `sha256:` og SHA-256 av de normaliserte bytene, som 64 små heksadesimale tegn.

**Merk for Swift:** `"\r\n"` er ett `Character`. Steg 2–7 gjøres derfor på bytes eller `unicodeScalars`, ikke på `String.split(separator: "\n")`.

**Testvektorer** (seksjonen etter steg 6, skrevet som JSON-streng):

| Seksjon | Normalisert | `text_hash` |
| :--- | :--- | :--- |
| `""` | `""` | `sha256:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |
| `"\n  \n\t\n"` | `""` | `sha256:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |
| `"Hei."` | `"Hei."` | `sha256:9a62a4f7144ef64cb2d010bbb2307f24b1e28a952434242b2b01c9ea0bd70200` |
| `"Hei.  \r\nVerden.\t\r\n\r\n"` | `"Hei.\nVerden."` | `sha256:8e89ed231dc3a1bee2b04279498ed284c56611941e1d0f2c500b9e2b07978a21` |
| `"  Hei,  verden.\n\n\tSlutt."` | uendret | `sha256:97f4a926fcc9fafd4992678ac05478e9268c03e70ec3497a3cf6ae08add895a5` |
| `"Ærlig talt, blåbær på øya."` | uendret | `sha256:422421de9a863cab660b9200ea7d025d0b292f90a7b7e3aebd6a93fd55fa8d73` |

**Testvektor for uttrekket** (steg 4–8, hele filen, med `heading` lik `## Tekst`):

- **Filen:** `"---\nid: TX-1\n---\n## Tekst\n\nFørste avsnitt.\n````\n```\n~~~\n## Inne i blokken\n````\n    ```\n    ## Innrykket fire mellomrom\n### Underoverskrift\n   ## Slutt med tre mellomrom\nIkke med.\n"`
- **`fate_text` normalisert:** `"Første avsnitt.\n````\n```\n~~~\n## Inne i blokken\n````\n    ```\n    ## Innrykket fire mellomrom\n### Underoverskrift"`
- **`text_hash`:** `sha256:d94a4c52a52a9502679700414e26d840805a9c6b176a472914b762350aa18b65`

Vektoren viser de tre tilfellene:
- **Samme tegn og like mange:** Blokken åpnes av ` ```` `. Verken ` ``` ` (færre tegn) eller `~~~` (annet tegn) lukker den, og `## Inne i blokken` avslutter ikke seksjonen. Først ` ```` ` lukker den.
- **Innrykk:** ` ``` ` med fire mellomrom åpner ikke en kodeblokk, og `## Innrykket fire mellomrom` er ikke en overskrift. `   ## Slutt med tre mellomrom` har tre mellomrom og er en overskrift.
- **Antall `#`-tegn:** `### Underoverskrift` har flere `#`-tegn enn `## Tekst` og hører til seksjonen. `## Slutt med tre mellomrom` har like mange og avslutter den.

**Ikke det samme som `FileFingerprint`:** `FileFingerprint` (ADR-003 og ADR-004, for eksempel `FileCheck.fingerprint`) er SHA-256 av hele filen slik den er i minnet. `PlanWriter` bruker det for å avvise skriving når filen er endret siden visningen, og det lagres aldri. `text_hash` dekker bare den normaliserte `fate_text`, lagres i hver hendelse og sier hvilken tekst en vurdering gjelder.

## Projeksjon, effektiv verdi og tilbakegang

### Projeksjonen
Projeksjonen av en logg er resultatet av å spille den av fra start:
- `create` setter `state` til `value`, og feltet i `create.actor_field` til verdien for aktøren.
- `set` setter `field` til `value`.
- Et felt uten hendelse har ingen verdi i projeksjonen. For `control` betyr det `reset`, og for `accepted` en tom liste.

Projeksjonen avhenger bare av loggen, ikke av `fate_text`. Den er det frontmatter skal vise.

### Effektiv verdi
Den effektive verdien av et felt ved avtrykket *H* tar hensyn til fate-tilbakegang. La *e* være den siste hendelsen som satte feltet:
- `state`: verdien fra *e* hvis `e.text_hash == H`. Ellers `regress[verdien]` hvis den finnes, og ellers verdien.
- `control`: verdien fra *e* hvis `e.text_hash == H`, ellers `reset`.
- `accepted`: verdien fra *e* hvis `e.text_hash == H`, ellers en tom liste.
- `value`: verdien fra *e*, uansett avtrykk.
- `computed`: beregnes av `fate_text` som har avtrykket *H*, og kan bare beregnes når *H* er avtrykket av `fate_text` nå.

Den **effektive tilstanden** er den effektive verdien av `state` ved avtrykket av `fate_text` nå. Den lagres ikke, på samme måte som at en blokkert `node` utledes og ikke lagres. Kontrollen viser den ved siden av projeksjonen. Eksempel: `TX-6` i `valid/project-basic/` er `godkjent` i projeksjonen, men `til-kontroll` effektivt, fordi teksten er endret etter godkjenningen.

### Når projeksjonen og loggen ikke stemmer
Står et projisert felt i frontmatter med en annen verdi enn projeksjonen av loggen, er det brudd på CP1. Loggen gjelder. Kontrollen skriver aldri om filen. En skrivevei (`fate` eller FateMonitor, i en senere node) skriver projeksjonen inn når den skriver en hendelse. En agent som skriver `state: godkjent` i frontmatter, har derfor ikke endret tilstanden. Den har laget et brudd som kontrollen og `fate gate` avviser.

### Lesetiden
For et felt av slaget `computed` med `from: f` og `reading: {words_per_minute: w, tolerance_percent: p}`:
- **Ord** er de største sammenhengende sekvensene uten Unicode-blanktegn (`White_Space`) i den normaliserte `fate_text`.
- **Uten verdi i *f*** har feltet ingen verdi. Et ledd `{field, in}` på feltet er da ikke oppfylt.
- **Med målet *t* minutter** (den effektive verdien av *f*) og *n* ord, regnet i heltall:
  - `innenfor` når `n · 100 ≥ t · w · (100 − p)` og `n · 100 ≤ t · w · (100 + p)`
  - `under` når `n · 100 < t · w · (100 − p)`
  - `over` ellers
- **Store tall:** Produktene regnes eksakt. Et produkt som er større enn det største heltallet implementasjonen har, er større enn `n · 100`, så kontrollen gir et svar og krasjer ikke. Et heltall i loggen som er større enn 2⁶³ − 1, følger ikke skjemaet (CE-*).

I Wrapped er `w = 200` og `p = 20`. Eksemplene bruker `w = 20`, så korte tekster kan være `innenfor` et mål på ett minutt.

## Regler

### Vanlige filer (CL)
- **CL1:** `fate-content.json`, katalogene i `dirs` og `log_dir` med hvert ledd i stien (`sub` i `sub/tekster`), hver innholdsfil og hver logg er en vanlig fil eller katalog, ikke en symlenke. I git er en fil modus `100644` eller `100755`, ikke `120000`. En symlenket deklarasjon stopper kontrollen. En symlenket innholdsfil eller logg sjekkes ikke videre og har ingen id. Den andre halvdelen av paret gir da også CE2, som når en fil feiler CF-*. En test for CL1 med én regel bruker derfor en innholdsfil uten logg, eller en logg uten innholdsfil.

Et eksempel kan ikke bære en symlenke: et arbeidstre med `core.symlinks=false` gjør den til en vanlig fil med lenkemålet som innhold. Testene for CL1 i snitt 3, og for CB0 i noden «fate gate for innhold», lager derfor symlenken selv, i en midlertidig katalog eller et midlertidig git-repo.

### Filene leses fra git-trærne
- **I `fate gate`** leses `base` og `head` fra git-trærne, slik `GateEngine` leser `plan/`, og ikke fra arbeidstreet. Stiene sammenlignes byte for byte. `Fate-Content.json` er derfor ikke deklarasjonen, selv om APFS ikke skiller mellom store og små bokstaver og ikke kan ha begge i arbeidstreet. En symlenke er i et git-tre bare lenkemålet, med modus `120000`.
- **Kontrollen av et øyeblikksbilde** finner filene ved å liste katalogene og sammenligne navnene byte for byte, ikke ved å åpne en sti. Slik finner den heller ikke `Fate-Content.json` som `fate-content.json`. Katalogene i `dirs` og `log_dir` slås opp på samme måte, ledd for ledd fra roten, så `Tekster/` ikke blir funnet som `tekster`.

### Deklarasjonen (CD)
- **CD-*:** `fate-content.json` følger `content-types.schema.json`.
- **CD1:** Hver tilstand i `create.states`, `forward`, `regress` (nøkler og verdier) er i `states`.
- **CD2:** Hvert felt som nevnes, finnes og har riktig slag:
  - Ingen felt i `fields` heter `id`, som er reservert i frontmatter.
  - `requires` peker på felt av slaget `control`, `computed` eller `value`, og hver verdi i `in` står i feltets `values` (for `computed`: `innenfor`, `under` og `over`). `accepted` peker på et felt i `accepted.controls`.
  - `accepted.controls` peker på felt av slaget `control` eller `computed`.
  - `computed.from` peker på et `value`-felt med `type: integer`, og `reading` finnes.
  - `create.actor_field.field` peker på et `value`-felt med `type: enum`, og verdiene står i `values`.
  - `edge.target_types` peker på typer i `types`.
  - Typen har nøyaktig ett felt av slaget `state`, som heter `state`, og høyst ett av slaget `accepted`, som heter `accepted`.
  - `control.reset` står i `values`.
- **CD3:** Katalogene er atskilt: ingen katalog står i `dirs` for to typer, og `log_dir` er ikke en av dem. Verken en katalog i `dirs` eller `log_dir` er `plan` eller ligger under `plan/`. To typer har ikke samme `id_prefix`.

### Innholdsfilen (CF)
- **CF-*:** `id` følger `content-frontmatter.schema.json`.
- **CF1:** Hvert felt i frontmatter er `id` eller et deklarert felt, og verdien har riktig form: `plain` etter `type`, `edge` som liste av unike id-er som hver følger mønsteret for id (en verdi som ikke er en id, er CF1, ikke CG2), projiserte felt etter sitt slag og sine `values`. Påkrevde `plain`-felt finnes.
- **CF2:** `id` begynner med `id_prefix` for typen som eier katalogen, og `-`.
- **CF3:** Filen er gyldig UTF-8, og overskriften fra `fate_text.heading` står nøyaktig én gang utenfor kodeblokker.
- **CF4:** Ingen felt av slaget `computed` står i frontmatter. De beregnes og lagres ikke.

### Loggen (CE)
- **CE-*:** Hver linje er et JSON-objekt som følger `content-event.schema.json`.
- **CE1:** `id` i hver hendelse er lik filnavnet til loggen uten `.jsonl`.
- **CE2:** Hver innholdsfil har en logg, og hver logg har en innholdsfil med samme `id`. En fil som feiler CF-*, har ingen gyldig `id` og telles ikke med.
- **CE3:** Filen er tom, eller slutter med LF, og har ingen tomme linjer og ingen CR (U+000D). En logg med CRLF bryter derfor CE3, selv om JSON godtar CR som blanktegn.

### Grafen (CG)
- **CG1:** `id` er unik blant alle innholdsfilene i prosjektet.
- **CG2:** Hver id i et felt av slaget `edge` er `id` til en innholdsfil av en type i `target_types`.
- **CG3:** For hvert `edge`-felt med `acyclic: true` er grafen asyklisk, og ingen fil peker på seg selv. Grafen er per feltnavn, på tvers av typene: to typer som peker på hverandre i `requires`, gir en sykel, mens kanter fra felt med forskjellige navn ikke blandes.

Kanten *a* → *b* betyr at *b* har *a* i `requires`: leseren må ha lest *a* før *b*. Det er ikke arbeidsrekkefølge, og den er ikke `depends_on`. En tekst uten kanter i noen retning står alene og vises som enkeltstående.

### Avspillingen av loggen (CT)
Loggen spilles av fra start. For hver hendelse *e* gjelder:
- **CT1:** Den første hendelsen er `create`, og det er bare én `create`. En tom logg bryter CT1, fordi den ikke har noen første hendelse.
- **CT2:** Tilstanden er lovlig:
  - `create` har `value` i `create.states`.
  - `set` av `state` går fra den effektive tilstanden ved `e.text_hash` til en tilstand som er et steg i `forward`, eller til en tidligere tilstand når `backward` er `any_earlier`.
- **CT3:** Kravene (`requires`) i steget fremover er oppfylt av de effektive verdiene ved `e.text_hash`, slik loggen er frem til *e*. Et felt av slaget `computed` regnes bare når `e.text_hash` er avtrykket av `fate_text` nå. Ellers regnes kravet som oppfylt, fordi tilstanden fra *e* uansett har gått tilbake etter `regress`.
- **CT4:** `e.actor` står i `create.writers` (ved `create`) eller i `writers` for `e.field` (ved `set`). `computed`, `plain` og `edge` kan ikke settes med en hendelse.
- **CT5:** `e.value` har riktig form for feltet: en verdi fra `values`, en liste av unike verdier fra `values`, et heltall ≥ 0, eller (for `accepted`) en liste av felt fra `accepted.controls`.

### Projeksjonen (CP)
- **CP1:** Hvert projisert felt som står i frontmatter, er lik projeksjonen av loggen.

### Grensen i `fate gate` (CB)
Reglene gjelder hele diffen fra `base` til `head` på en fate-agentgren, slik `fate gate` vurderer den for plan-noder. `fate gate` og `fate merge` håndhever dem. Testene står i `Tests/FateCoreTests/ContentGateExampleTests.swift`, og testnavnene under viser til dem. «Ny hendelse» er en linje i en logg på `head` som ikke er med i loggen for samme id på `base`.

CB1–CB5 vurderes mot deklarasjonen på `base`, ikke på `head`. Deklarasjonen på `head` brukes aldri til å avgjøre hva agenten kan skrive; CB0 sørger for at de to er like. Gaten leser `base` og `head` fra git-trærne (se over). Kan deklarasjonen på `base` ikke leses, vet ikke gaten hvor loggene er, og den gir exit 2 (`uleseligDeklarasjonPåBaseGirExit2`).

- **CB0:** Finnes `fate-content.json` på `base` eller på `head`, må den finnes på begge, være byte for byte lik og ha modus `100644` eller `100755` begge steder (ikke `120000`). Et prosjekt uten deklarasjon på noen av dem er ikke fate-innhold, og da gjelder ingen av CB-reglene. Deklarasjonen kan altså ikke opprettes, endres, slettes eller erstattes av en symlenke på en fate-agentgren. For plan-noder står reglene i FateCore, men for fate-innhold står de som data i repoet (`writers`, `create`, `forward`, `regress`, `kind`, `dirs` og `log_dir`), og en agent som kunne endre dem, kunne skrive om reglene den selv vurderes etter. Deklarasjonen endres bare av fate-eier på hovedgrenen, slik `approved` gjør.
- **CB1:** Loggen på `base` er et prefiks av loggen på `head`, byte for byte, for hver id som har en logg på `base`. En logg som er borte på `head`, eller en hendelse som er endret eller slettet, bryter regelen.
  - **Linjegrensen:** Prefikset må slutte på en hel linje: loggen på `base` er tom eller slutter med LF, eller loggen på `head` er lik den eller fortsetter med LF. Uten grensen kunne agenten legge til på den siste linjen i en logg uten LF til slutt og slik endre den siste hendelsen (`tilføyelsePåSisteLinjeUtenLFAvvisesMedCB1`). En ny linje etter LF består (`nyLinjeEtterLoggUtenLFBestårCB1`).
  - **Ikke en vanlig fil:** En logg som er en vanlig fil på `base` og en symlenke på `head`, bryter CB1, og CL1 for loggen holdes utenfor (`loggSomSymlenkePåHeadAvvisesMedCB1`). En ny symlenket logg, uten logg på `base`, gir ikke CB1 (se CB2).
 Er `log_dir` en symlenke på `head`, gir hver logg på `base` CB1, og kontrollen av `head` gir CL1 for katalogen (`loggkatalogSomSymlenkePåHeadAvvisesMedCB1PerLogg`).
- **CB2:** Hver ny hendelse har `actor: agent` og er av en type agenten kan skrive: `create` når `agent` står i `create.writers`, eller `set` av et felt der `agent` står i `writers`.
  - En hendelse med `actor: owner` avvises, også for et felt der `owner` står i `writers` (`ownerHendelsePåAgentgrenAvvisesMedCB2`). Et felt typen ikke har, har ingen `writers` og avvises (`ukjentFeltAvvisesMedCB2`).
  - Gaten feiler lukket: en ny linje som ikke kan leses som en hendelse, gir CB2, fordi gaten ikke kan vise at den er av agentens typer (`nyLinjeSomIkkeErEnHendelseAvvisesMedCB2`). Det gjelder også en tom linje (`tomLinjeAvvisesMedCB2`) og en hendelse med en nøkkel skjemaet ikke har (`hendelseMedUkjentNøkkelAvvisesMedCB2`).
  - En ny hendelse med en annen id enn loggen den står i, avvises (`hendelseMedAnnenIdEnnLoggenAvvisesMedCB2`).
  - Hver hendelse agenten ikke kan skrive, gir sin egen CB2 (`toUlovligeHendelserGirToCB2`). En logg med minst én ny linje, der ingen type har samme `id_prefix` som navnet, gir én CB2 for hele loggen (`loggUtenTypeGirÉnCB2ForHeleLoggen`).

  - En logg som er ny på grenen, består bare av nye hendelser, så `create` fra `owner` avvises (`nyLoggMedOwnerCreateAvvisesMedCB2`).
  - **Ikke en vanlig fil:** En logg som er en symlenke eller en katalog på `base`, regnes som fraværende. Hendelsene i loggen på `head` er da nye og vurderes mot CB2, og CB1 er stille (`loggSomIkkeVarVanligFilPåBaseErNyeHendelserForCB2`). En ny logg som er en symlenke på `head`, uten logg på `base`, har ingen hendelser og gir ikke CB2; kontrollen av `head` gir CL1 for den (`nySymlenketLoggPåHeadGirCL1OgIkkeCB2`). Gir en ny innholdsfil med samme id CB3, holdes CL1 for loggen utenfor (se CB3).

  - En logg som bryter CB1, vurderes ikke mot CB2 (`loggSomBryterCB1GirIkkeCB2`).
- **CB3:** En innholdsfil som er ny på grenen, har en logg der den første hendelsen er `create` med `value` i `create.states`. Det tilsvarer at nye noder har `approved: false`.
  - **Ny fil:** En fil er ny når stien er en vanlig fil på `head` og ikke en vanlig fil på `base`. En symlenke, en katalog eller en undermodul på `base` regnes som fraværende (`filSomIkkeVarVanligFilPåBaseErNyForCB3`). En flyttet fil er ny etter stien, men består, fordi loggen er uendret (`flyttetFilBestårCB3`).
  - **Id-en** leses fra frontmatter, ikke fra filnavnet, som er fritt (`nyFilMedCreateICreateStatesBestårCB3`).
  - **Brudd:** En ny fil uten logg (`nyFilUtenLoggAvvisesMedCB3`), med en logg som ikke starter med `create` (`nyFilDerFørsteHendelseIkkeErCreateAvvisesMedCB3`), eller uten gyldig id (`nyFilUtenIdAvvisesMedCB3`) gir CB3. Det gjør også en ny fil der loggen er en symlenke, og CL1 for loggen holdes da utenfor (`nyFilDerLoggenIkkeErVanligFilAvvisesMedCB3`).
  - En logg med brudd på CB1 eller CB2 vurderes ikke mot CB3 (`ownerCreateUtenforCreateStatesGirBareCB2`).
  - En logg som er ny uten en ny innholdsfil, er ikke CB3. `create` har da ingen tekst på `head` og gir CB5, og id-en holdes utenfor kontrollen av `head`, så den ikke gir CE2 i tillegg (`nyLoggUtenNyFilErIkkeCB3`).
- **CB4:** En ny hendelse som setter et felt av slaget `control`, avvises når `fate_text` for samme id er endret mellom `base` og `head`, også når innholdsfilen er ny på grenen (beslutning 8, `nyFilMedControlISammeDiffAvvisesMedCB4`). Teksten kontrolleres da fra en annen gren eller av fate-eier.
  - **Oppslaget:** `fate_text` slås opp etter id i frontmatter på hver side, ikke etter sti, så en flyttet og endret fil gir CB4 (`flyttetOgEndretFilMedControlAvvisesMedCB4`).
  - **Gaten feiler lukket:** Teksten regnes som endret når `fate_text` ikke kan leses på `head` (`uleseligFateTextPåHeadMedControlAvvisesMedCB4`) eller på `base` (`uleseligFateTextPåBaseMedControlAvvisesMedCB4`), når to filer har id-en på `head` (`toFilerMedSammeIdPåHeadMedControlAvvisesMedCB4`) eller på `base` (`toFilerMedSammeIdPåBaseMedControlAvvisesMedCB4`), og når innholdsfilen er slettet på `head` (`slettetFilMedControlAvvisesMedCB4`). Hver hendelse som setter et felt av slaget `control`, gir sin egen CB4.
  - **Ikke en vanlig fil:** En innholdsfil som er en symlenke på `head`, har ingen tekst gaten kan lese, og gir CB4. Symlenken har ingen id, så kontrollen av `head` gir CL1 for den i tillegg (`innholdsfilSomIkkeErVanligFilMedControlAvvisesMedCB4`).
  - **Ikke en endret tekst:** En endring bare i frontmatter, eller i blanktegn som normaliseringen av `fate_text` fjerner (se `text_hash`), består (`endringUtenforFateTextMedControlBestår`).
  - En logg med brudd på CB1, CB2 eller CB3 vurderes ikke mot CB4 (`nyFilMedBruddPåCB3OgControlGirBareCB3`). En logg med brudd på CB4 vurderes ikke mot CB5 (`kontrollMedFeilAvtrykkPåEndretTekstGirBareCB4`). Det gjelder hele loggen, også en ny hendelse som setter et felt av slaget `value` med feil avtrykk (`loggMedCB4HoldesUtenforCB5OgsåForEgenHendelse`).
- **CB5:** `text_hash` i hver ny hendelse er avtrykket av `fate_text` på `head`.
  - Regelen gjelder `create` (`createMedFeilAvtrykkAvvisesMedCB5`) og `set` av alle slag felt, også `value`. Er teksten endret på grenen, er avtrykket fra `base` feil (`avtrykkFraBaseEtterEndretTekstAvvisesMedCB5`).
  - `fate_text` slås opp etter id på `head`, som i CB4. Blanktegn som normaliseringen fjerner, endrer ikke avtrykket (`riktigAvtrykkEtterBlanktegnSomNormaliseresBortBestår`).
  - Hver hendelse med feil avtrykk gir sin egen CB5 (`toHendelserMedFeilAvtrykkISammeLoggGirToCB5`).
  - Gaten feiler lukket: kan `fate_text` ikke leses på `head`, har ingen ny hendelse riktig avtrykk (`uleseligFateTextPåHeadAvvisesMedCB5`). Det samme gjelder når to filer har id-en på `head` (`toFilerMedSammeIdPåHeadAvvisesMedCB5`), og når innholdsfilen er slettet på `head` (`slettetFilPåHeadAvvisesMedCB5`).

**Hva reglene tetter:** de fire første radene er fire av de fem forløpene revisoren fant i frontmatter-modellen i FOM-13 snitt 1. Det femte, tilbakerulling, står under «Hva som står igjen». De fire siste radene er forløp som kom til med hendelsesloggen (sletting) og deklarasjonen i repoet (CB0).

| Forløp | Regel | Eksempel |
| :--- | :--- | :--- |
| Agenten gjenoppliver en gammel godkjenning etter at fate-eier endret teksten på hovedgrenen før grenen ble laget | CB2: godkjenningen kan bare skrives av fate-eier, og aktøren følger av grenen | `invalid/CB2-revive-after-owner-edit/` |
| Agenten endrer en verdi og beholder avtrykket | CB1: hendelsen kan ikke endres | `invalid/CB1-changed-value-same-hash/` |
| Agenten oppretter en ny fil som `godkjent` | CB3 | `invalid/CB3-new-file-approved/` |
| Agenten kontrollerer tekst den selv har endret i samme diff | CB4 | `invalid/CB4-control-own-edit/` |
| Agenten sletter en hendelse | CB1 | `invalid/CB1-deleted-event/` |
| Agenten gir seg selv rett til å skrive `state` i `writers` i deklarasjonen, og godkjenner | CB0 | `invalid/CB0-declaration-changed/` |
| Agenten sletter deklarasjonen | CB0 | `invalid/CB0-declaration-deleted/` |
| Agenten oppretter en deklarasjon der den selv kan skrive `state`, og godkjenner | CB0 | `invalid/CB0-declaration-created/` |

**Hva som står igjen:**
- **Tilbakerulling:** Ruller agenten `fate_text` tilbake til en tidligere godkjent tekst, stemmer avtrykket igjen, og godkjenningen gjelder på nytt. Det lukkes av vakten for forfatterens tekst i FOM-14.
- **`plain` og `edge`** (for eksempel `requires`) er ikke i loggen og vernes ikke av CB-reglene.
- **Hovedgrenen** går ikke gjennom gaten. Det fate-eier committer der, er fate-eiers.

#### Kontrollen av `head`
I tillegg må kontrollen av innholdet (CL1–CP) bestå på `head`, slik `fate check plan` må for plan-noder. Gaten kjører den samme kontrollen som `fate content check` på git-treet til `head`, med modus og bytes, uten å sjekke ut treet. Et brudd skrives med id-en til regelen, for eksempel `CL1` eller `CF1`, i `rule` i JSON og i teksten.

- **Holdes utenfor:** Et brudd for en id, en logg eller en innholdsfil som allerede har brudd på CB, meldes ikke en gang til. `CB3-new-file-approved` gir derfor bare CB3, ikke CT2 (`ugyldigGrenAvvisesMedRegelenINavnet`). En ny fil uten id som har fått CB3, holdes utenfor etter stien (`nyFilUtenIdAvvisesMedCB3`).
- **Meldes alltid:** Et brudd som ikke hører til en id med brudd på CB. Testene lager grener som består CB0–CB5, men bryter en regel på `head`:
  - CL1 for en symlenket innholdsfil uten logg (`symlenketInnholdsfilPåHeadAvvisesMedCL1`) og for en symlenket `log_dir` (`loggkatalogSomSymlenkePåHeadAvvisesMedCB1PerLogg`);
  - CF1 for et felt typen ikke har (`ukjentFeltIFrontmatterPåHeadAvvisesMedCF1`);
  - CG1 for en kopi av en innholdsfil under et annet navn (`toFilerMedSammeIdPåHeadAvvisesMedCG1`);
  - CP1 for frontmatter som ikke stemmer med loggen (`frontmatterUlikLoggenPåHeadAvvisesMedCP1`);
  - CL1 for et ledd i stien til en katalog i `dirs` som er en symlenke, for eksempel `sub` i `sub/notater` (`leddIStienIDirsSomErSymlenkeGirCL1`).
- **Frontmatter som ikke kan leses:** På en fil som fantes fra før, gir frontmatter som ikke kan leses som YAML, CF (`CF-*`) også når id-en har brudd på CB4 (`uleseligFrontmatterMedCB4GirOgsåCF`) eller CB5 (`uleseligFrontmatterMedCB5GirOgsåCF`).
- **Undermoduler:** En undermodul i en katalog i `dirs` er ingen innholdsfil, og kontrollen finner ingen fil der (`undermodulIKatalogIDirsGirIngenFiler`).
- **Navn som ikke er gyldig UTF-8:** En innholdsfil eller logg med et slikt navn kan ikke kontrolleres og gir CL1 med en melding om navnet. Det gjelder vanlige filer og symlenker (`symlenketInnholdsfilMedUgyldigNavnAvvisesMedCL1`, `symlenketLoggMedUgyldigNavnAvvisesMedCL1` og `vanligInnholdsfilMedUgyldigNavnAvvisesMedCL1`).
- **Andre lesefeil:** Kan git-treet ikke leses slik kontrollen trenger, av andre grunner enn navnet, er det verktøyet som svikter, ikke grenen. Kontrollen kaster en lesefeil (`annenLesefeilFraGitTreetKaster`), og gaten gir exit 2, som for en uleselig deklarasjon på `base`.

### Rekkefølgen reglene sjekkes i
Hvert eksempel i `invalid/` skal gi nøyaktig én regel. Derfor sjekkes reglene i grupper, og en senere gruppe sjekkes bare for det som består de tidligere:

1. CL1 og CD. Er deklarasjonen en symlenke eller feiler den, sjekkes ikke noe mer. En symlenket innholdsfil eller logg tas ut før steg 2.
2. CF og CE, per fil.
3. CG, for filene som består CF.
4. CT, per logg som består CE, og der innholdsfilen består CF.
5. CP, for filene der både filen og loggen består.

I `fate gate` sjekkes CB0 først. Bryter grenen CB0, sjekkes ikke noe mer, fordi de andre reglene leser deklarasjonen. Deretter sjekkes CB1–CB5 i den rekkefølgen, mot deklarasjonen på `base`. En logg med brudd på én av dem vurderes ikke mot de neste: bare den første CB-regelen loggen bryter, brukes på den. Den regelen kan gi flere brudd i samme logg, for eksempel én CB5 per hendelse med feil avtrykk (`toHendelserMedFeilAvtrykkISammeLoggGirToCB5`; se hver regel over).
 Til slutt kjøres kontrollen av `head` (CL1–CP) i rekkefølgen over, og bruddene for id-er, logger og filer med brudd på CB holdes utenfor (se «Kontrollen av `head`»).

## Kontrollen: `fate content check`
FOM-13 snitt 3 lander den første kontrollen av et øyeblikksbilde: CL, CD, CF, CE, CG, CT og CP, med en rød test per regel. Det dekker kravet i noden om ukjente id-er (CG2, CE1 og CE2), sykler i `requires` (CG3) og ugyldige overganger (CT1–CT5). CB-reglene krever diff-motoren i `fate gate` og håndheves der (se «Grensen i `fate gate` (CB)» og ADR-006). Gaten kjører den samme kontrollen på `head`.

Kommandoen er `fate content check [repo] [--json]`, med `.` som standard for `repo`. Den leser filene i arbeidstreet og skriver ingenting.

**Exit:**
- **0**: ingen brudd.
- **1**: ett eller flere brudd.
- **2**: bruks- eller lesefeil, også når `fate-content.json` mangler i roten.

**Tekst:** Én linje per innholdsfil (`ok` eller `FEIL`, stien, id-en, tilstanden, den effektive tilstanden når den er en annen, lesetiden og `stale`), med bruddene under. Brudd uten innholdsfil (deklarasjonen, logger uten fil og sykler) står for seg. Til slutt en linje med antall filer og brudd, reglene som ble sjekket, og reglene som ikke ble sjekket. Tekst fra prosjektet renses for kontrolltegn.

**JSON** (`--json`) står i den felles konvolutten `fate/v1`, med `command: "content check"`, `ok` og `diagnostics`. Hver diagnose har `rule`, `file`, `id`, `line` og `message`, og et tomt felt er `null`. `data` har:
- `files`: én rad per innholdsfil, med `path`, `id`, `type`, `state` (projeksjonen), `effective_state`, `reading_time`, `stale` og `ok`. `state`, `effective_state` og `reading_time` er `null` når filen eller loggen ikke består.
- `edges`: kantene `{from, to}`, sortert.
- `standalone`: id-ene uten kanter i noen retning, sortert.
- `rules_checked` og `rules_skipped`: reglene i rekkefølgen over. En regel hoppes over når en tidligere gruppe stopper kontrollen (CL1 for deklarasjonen, CD).

## Regel → eksempel
Eksemplene er syntetiske og har samme struktur som Wrapped, uten ekte navn (beslutning 11). Hver katalog er en prosjektrot med `tekster/` og `logg/`. Katalogene for CB har `base/` og `head/`, som er prosjektet før og etter diffen på en fate-agentgren.

**Deklarasjonen i eksemplene** slås opp slik:
- **Den felles:** [`content-examples/fate-content.json`](./content-examples/fate-content.json) er deklarasjonen for alle eksempler som ikke har sin egen.
- **En egen:** Et eksempel har sin egen `fate-content.json` bare når det er deklarasjonen som testes (`CD-*`, `CD1`–`CD3` og `CB0-*`), eller når den avviker med vilje. Finnes den, brukes den i stedet for den felles.
- **Par for CB:** Par som tester deklarasjonen, heter `CB0-*` (ugyldige) eller `gate-cb0-*` (gyldige). I dem har hver side bare sin egen, og en side uten fil har ingen deklarasjon. Slik viser `invalid/CB0-declaration-deleted/` at den er slettet på `head`, `invalid/CB0-declaration-created/` at den er opprettet, og `valid/gate-cb0-no-declaration/` et prosjekt uten deklarasjon. Alle andre par bruker den felles på begge sider og har ingen egen, så deklarasjonen er uendret fra `base` til `head`.

Oppslaget gjelder bare eksemplene. I et prosjekt ligger deklarasjonen alltid i roten av repoet.

`valid/project-basic/expected.json` er det forventede resultatet for kantene, de enkeltstående tekstene og den effektive tilstanden. `stale` lister feltene av slaget `state`, `control` og `accepted` der den siste hendelsen har et annet avtrykk enn `fate_text` nå, sortert etter navn; feltet står bare der listen ikke er tom.

| Regel | Gyldig | Ugyldig |
| :--- | :--- | :--- |
| CL1 | `valid/project-basic/` | Ingen; testen lager symlenken selv (se CL1) |
| CD-*, CD1–CD3 | `valid/project-basic/` | `invalid/CD-unknown-key/`, `CD1-undeclared-state/`, `CD2-unknown-field/`, `CD2-requires-value-not-declared/`, `CD2-field-named-id/`, `CD3-dir-is-plan/`, `CD3-log-dir-under-plan/` |
| CF-*, CF1–CF4 | `valid/project-basic/` | `invalid/CF-bad-id/`, `CF1-unknown-field/`, `CF1-edge-not-an-id/`, `CF2-wrong-prefix/`, `CF3-missing-fate-text/`, `CF4-computed-stored/` |
| CE-*, CE1–CE3 | `valid/project-basic/` | `invalid/CE-missing-text-hash/`, `CE1-id-mismatch/`, `CE2-missing-log/`, `CE3-no-final-newline/` |
| CG1–CG3 | `valid/project-basic/` | `invalid/CG1-duplicate-id/`, `CG2-missing-target/`, `CG3-cycle/`, `CG3-cycle-across-types/`, `CG3-self-loop/` |
| CT1–CT5 | `valid/project-basic/` | `invalid/CT1-first-not-create/`, `CT1-empty-log/`, `CT2-undeclared-transition/`, `CT3-requirements-unmet/`, `CT4-writer-not-allowed/`, `CT5-value-not-declared/` |
| CP1 | `valid/project-basic/` (`TX-6`: tilbakegang er ikke brudd) | `invalid/CP1-projection-mismatch/` |
| CB0–CB5 | `valid/gate-agent-control/`, `valid/gate-agent-create/`, `valid/gate-cb0-no-declaration/` | `invalid/CB1-changed-value-same-hash/`, `CB1-deleted-event/`, `CB2-revive-after-owner-edit/`, `CB3-new-file-approved/`, `CB4-control-own-edit/`, `CB5-hash-not-head/`, `CB0-declaration-changed/`, `CB0-declaration-deleted/`, `CB0-declaration-created/`. En symlenket deklarasjon lages av testen. |
| `text_hash` | `valid/project-basic/` (avtrykkene i loggene) og testvektorene over | – |
