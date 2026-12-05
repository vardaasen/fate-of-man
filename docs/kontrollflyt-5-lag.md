# Kontrollflyt i fem kontroll-lag

Agentisk koding svikter på ulike måter, og ingen enkelt mekanisme dekker alle. Fate of Man skiller derfor mellom fem ortogonale **kontroll-lag** ([begreper](./begreper.md#kontroll-lag)). Hvert kontroll-lag svarer på sitt eget spørsmål og beskytter mot sin egen feilmåte. Kontroll-lagene utfyller hverandre og konkurrerer ikke.

## Grunnprinsipp: myk regel vs. hard port
Hvert kontroll-lag kan håndheves med en [myk regel](./begreper.md#myk-regel) eller en [hard port](./begreper.md#hard-port). Myke regler er billige og portable, men faller ut under tidspress, i lang kontekst og når brukeren skriver i uformell tone. Harde porter er dyrere å sette opp, men holder uansett hva modellen «tror». Et kontroll-lag er bare så sterkt som den svakeste håndhevingen det faktisk har. Dokumentasjonen skal derfor alltid oppgi hvilken av de to det er snakk om.

## L1 — Intensjon & invarianter
- **Spørsmål:** Hva skal bygges, og hva er ufravikelig forbudt?
- **Feilmåte:** Intensjonsdrift, scope creep og brudd på grunnregler.
- **Håndheving i dag:** Myk regel. Kontrakten i [`AGENTS.md`](../AGENTS.md) §1 og §3, `Mål` og `Definition of Done` i hver plan-node, og et felles domenespråk i [`begreper.md`](./begreper.md). Domenespråket har en egen _Avoid_-liste, slik at samme ting alltid får samme navn.

## L2 — Fase- og godkjenningsport
- **Spørsmål:** *Når* får agenten skrive?
- **Feilmåte:** Agenten handler før mennesket har godkjent, for eksempel når en observasjon eller idé blir tolket som en ordre.
- **Håndheving i dag:** Stopp-porten i [`AGENTS.md`](../AGENTS.md) §2 og feltet `approved` i plan-nodene.

> **Merk:** Stopp-porten i `AGENTS.md` §2 er alene en **myk regel**. Den er tekst som modellen kan glemme eller overtolke. Hard håndheving på L2 krever støtte i kjøretiden, for eksempel at harnessen blokkerer skriving (Plan Mode), at en skill bare kan startes av mennesket (`disable-model-invocation: true`), eller at `approved` sjekkes maskinelt før arbeid starter (FOM-04/FOM-05). Før én av disse er på plass, er L2 kun så sterk som agentens etterlevelse.

## L3 — Arbeidspakker & avhengigheter
- **Spørsmål:** I hvilken rekkefølge, og hvordan overlever tilstanden mellom sesjoner?
- **Feilmåte:** Arbeid startes før forutsetningene er ferdige, og konteksten går tapt mellom sesjoner.
- **Håndheving i dag:** Myk regel (strukturert i filer). `plan/*.md` danner et [poset](./begreper.md#poset) med eksplisitte avhengigheter, men [fronten](./begreper.md#front) regnes foreløpig ut for hånd. Når FOM-04 beregner fronten maskinelt, er det fortsatt ikke en hard port. Å beregne og vise fronten blokkerer ikke modellen. Den blir først en hard port når beregningen er koblet til en blokkerende sjekk eller hook som stopper arbeid på noder som ikke er Executable.

## L4 — Deterministisk runtime- og sikkerhetsport
- **Spørsmål:** Hva er fysisk blokkert, uansett hva modellen tror?
- **Feilmåte:** Farlige verktøykall og uventet kodekjøring (OWASP Agentic `ASI02`/`ASI05`).
- **Håndheving i dag:** Ingen i dette repoet. Fail-closed hooks samles i `pool/` (FOM-03).

## L5 — Uavhengig verifikasjon
- **Spørsmål:** Stemmer både teknikken og intensjonen?
- **Feilmåte:** Agenten rapporterer selv at noe er ferdig uten bevis, og revisoren gir etter for press (pleasing).
- **Håndheving i dag:** Myk regel. Verifiseringssteget i Stopp-porten. Harde porter kommer med skjema-fixtures (FOM-02) som FateCore-testene skal bestå (FOM-04).

## Flere harnesser og agenter som kaller agenter
Harde porter på L2–L4 sitter i én harness av gangen. `fate guard` gir hver harness de samme reglene, men bare der hooken faktisk er koblet: Claude Code, `agy` og GitHub Copilot CLI har hver sin wrapper i [`pool/hooks/`](../pool/hooks/README.md). Når en agent starter en annen agent, avgjør strategien hvilke porter som gjelder.

- **A. Subagent eller modellbytte i samme harness.**
  - Agenten arver forelderens hooks, så de harde portene gjelder.
  - Den deler harness og verktøy med forelderen. Den gir derfor svakere uavhengighet på L5.
- **B. Isolert headless CLI i en annen harness** (`claude -p`, `agy -p`, `copilot -p`).
  - Den har en annen leverandør og harness, og ingen delt samtalehistorikk. Dette er gullstandarden for skrivebeskyttet revisjon på L5.
  - Den kjører under sine egne hooks, ikke under kallerens. Mangler den kalte harnessen egne harde porter, er den en bakdør forbi L4.
- **C. Flere paneler styrt av mennesket**, for eksempel i Rex.
  - Mennesket sitter mellom harnessene og er porten på L2 for alt skrivende arbeid.

**Grunnregel:** én harness uten egne harde porter i repoet undergraver de harde portene i alle de andre. Det samme gjør et stille matcher-hull. Eksempel: GitHub Copilot CLI kjører også hookene i `.claude/settings.json`, men med sine egne argumentfelt, så de virker ikke som port der. `fate scan` viser derfor håndhevingen per harness (`data.harnesses`), og en harness gir bare hard port med sin egen gyldige kobling.

## Videre lesning
- Kildegrunnlag, situasjonsmatrise og de seks miljøene står i [`research/`](./research/).
