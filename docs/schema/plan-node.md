# Skjema for plan-noder

Normativ definisjon av YAML-frontmatter i `plan/*.md`. Begrepene ([`node`](../begreper.md#node), [avhengighet](../begreper.md#avhengighet), [fate-front](../begreper.md#fate-front), [`level`](../begreper.md#level), [`approved`](../begreper.md#approved) og så videre) er definert i [`begreper.md`](../begreper.md). Dette dokumentet eier bare felt, regler og predikater.

- **Maskinlesbar del:** [`plan-node.schema.json`](./plan-node.schema.json) (JSON Schema 2020-12) dekker filreglene F-* og I1.
- **Grafreglene** (G1–G5) og predikatene kan ikke uttrykkes i JSON Schema. De er definert bare her.
- **Eksemplene:** [`examples/`](./examples/) ([`examples`](../begreper.md#examples)). En implementasjon (FOM-04) er korrekt når den godtar alt i `valid/` og avviser hvert eksempel i `invalid/` med nøyaktig den regelen som filnavnet angir.

## Felt
Alle felt er påkrevd. Ukjente felt er ugyldige (F-felt).

| Felt | Type | Verdier |
| :--- | :--- | :--- |
| `id` | streng | `^[A-Z][A-Z0-9]*-[0-9]+$`, for eksempel `FOM-02` |
| `title` | streng | minst ett tegn |
| `level` | enum | `strategic` \| `tactical` |
| `status` | enum | `backlog` \| `active` \| `paused` \| `done` |
| `approved` | boolsk | `true` \| `false`. Bare disse to literalene (YAML 1.2 core). `yes`, `on` og `"yes"` er ugyldige, også uten anførselstegn |
| `depends_on` | liste av `id` | Unike verdier. Kan være tom |
| `tools` | liste av enum | `read` \| `edit` \| `bash` \| `web`. Minst én verdi, og alle unike |

- **`depends_on`** lister nodens sanne, direkte avhengigheter, også dem som i tillegg følger indirekte. Motoren gjør den transitive reduksjonen.
- **`tools`** sier hvilke kapabiliteter noden trenger (minste privilegium).
- **Ingen `blocked`-status:** Om en node er blokkert, er utledet fra grafen (noden er ikke `eligible`) og lagres ikke.

## Statusoverganger (typestate)

| Fra → til | Krav | Hvem |
| :--- | :--- | :--- |
| `backlog → active` | Noden er `executable` | agent |
| `active → paused` | – | fate-eier |
| `paused → active` | Noden er `eligible` og `approved == true` | fate-eier |
| `active → done` | fate-eier har godtatt leveransen; gjøres på hovedgrenen som egen commit (se issue #8) | fate-eier |
| `done → *` | Ikke tillatt. Arbeid som må gjøres om, blir en ny node | – |

- **Om `approved`:** Bare [fate-eier](../begreper.md#fate-eier) endrer `approved`, både `false → true` og tilbakekalling.
- **Om `done`:** Bare fate-eier setter `status: done`, på hovedgrenen som egen commit (se issue vardaasen/fate-of-man#8). `fate gate` avviser `status: done` på en [fate-agentgren](../begreper.md#fate-agentgren).
- **Tilbakekalling på en `active`-node:** Statusen må endres til `paused` eller `backlog` i samme endring, ellers brytes I1.
- **Håndheving:** Overgangene kan ikke sjekkes fra ett øyeblikksbilde. De håndheves av den som skriver filen (FOM-04/FOM-05) og testes med enhetstester der.

## Regler

### Filregler (én fil)
- **F-*:** Feltene og verdiene følger tabellen over (JSON Schema).
- **I1:** `status ∈ {active, done} ⇒ approved == true`.

### Grafregler (alle nodene i en plan-katalog)
- **G1:** `id` er unik.
- **G2:** Hver verdi i `depends_on` er `id` til en node som finnes.
- **G3:** Grafen er asyklisk, og ingen node avhenger av seg selv.
- **G4:** `status ∈ {active, paused, done} ⇒ ∀ d ∈ depends_on: d.status == done`.
- **G5:** Filnavnet begynner med `<tall>-`, der tallet er lik tallet i `id` (som heltall, med vilkårlig antall siffer, så `04-…` og `4-…` begge passer `FOM-4`).

## Predikater
- **`eligible`(n):** `n.status ≠ done ∧ ∀ d ∈ n.depends_on: d.status == done`. Noden står på fate-fronten og er synlig for fate-eier, som kan sette `approved`.
- **`executable`(n):** `eligible(n) ∧ n.approved == true ∧ n.status ≠ paused`. Bare da får en agent arbeide på noden.

## Regel → eksempel
Eksempler med én fil (`*.md` direkte under `valid/` og `invalid/`) sjekkes bare mot filreglene. Katalogene (`graph-*`, `G*-*`) sjekkes mot alle reglene.

| Regel | Gyldig | Ugyldig |
| :--- | :--- | :--- |
| F-* (felt) | `valid/minimal-backlog.md`, `valid/paused-unapproved.md` | `invalid/F-missing-level.md`, `F-unknown-owner.md`, `F-legacy-layer.md`, `F-bad-id.md`, `F-empty-title.md`, `F-approved-string.md`, `F-approved-unquoted-yes.md`, `F-status-blocked.md`, `F-tool-shell.md`, `F-empty-tools.md`, `F-duplicate-depends.md` |
| I1 | `valid/active-approved.md`, `valid/done-approved.md` | `invalid/I1-active-unapproved.md`, `invalid/I1-done-unapproved.md` |
| G1 | `valid/graph-diamond/` | `invalid/G1-duplicate-id/` |
| G2 | `valid/graph-diamond/` | `invalid/G2-missing-dep/` |
| G3 | `valid/graph-diamond/` | `invalid/G3-cycle/`, `invalid/G3-self-loop/` |
| G4 | `valid/graph-diamond/` | `invalid/G4-active-before-deps-done/`, `invalid/G4-done-before-deps-done/` |
| G5 | `valid/graph-diamond/` | `invalid/G5-filename-id-mismatch/` |
| Predikater og transitiv reduksjon | `valid/graph-diamond/expected.json` | – |
