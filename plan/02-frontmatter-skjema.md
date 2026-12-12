---
id: FOM-02
title: "Frontmatter-skjema for plan-noder (felt, typestate, Eligible/Executable)"
level: tactical
status: done
approved: true
depends_on: ["FOM-00", "FOM-01"]
tools: ["read", "edit"]
---

# FOM-02 · Frontmatter-skjema

## Mål
Definere det formelle skjemaet for `plan/*.md` som eneste kilde til sannhet. `FateCore` (FOM-04) skal implementere skjemaet og består eksemplene herfra. Noden **eier** felt- og typestate-definisjonen. Overordnede begreper lenkes til FOM-01 og gjentas ikke.
1. **`docs/schema/plan-node.md` (normativ) + `docs/schema/plan-node.schema.json`:**
   - Felt og typer. Alle felt er påkrevd, og ukjente felt (for eksempel `owner`) er ugyldige.
   - Lukkede enums for `status`, `level` (plannivå) og `tools`.
   - `depends_on` deklarerer nodens **sanne direkte avhengigheter**. Redundante (transitive) kanter er tillatt, og Hasse-motoren tar den transitive reduksjonen.
2. **Typestate:** Tillatte statusoverganger. Bare mennesket kan endre `approved`.
3. **Formelle predikater:**
   - **Eligible (på fronten):** `status ≠ done ∧ ∀ d ∈ depends_on: d.status == done`. Noden er synlig for mennesket slik at den kan godkjennes.
   - **Executable (kjørbar):** `Eligible ∧ approved == true ∧ status ≠ paused`. Først da får agenten starte.
4. **Eksemplene (`examples`):** `docs/schema/examples/{valid,invalid}/`, minst én per regel, med filnavn som begynner med regel-ID-en.
5. **Normalisering:** Alle eksisterende `plan/*.md` bringes i samsvar med skjemaet (`layer` blir `level`, og `owner` i FOM-00 erstattes med `tools`).
6. **Én linjes presisering i `AGENTS.md` §2.3:** «Eligible» betyr synlig for godkjenning. «Executable» (Eligible ∧ `approved: true`) er det eneste som gir agenten lov til å starte. Linjen lenker til `docs/schema/plan-node.md`.

## Definition of Done
- [x] Alle `plan/*.md` validerer mot skjemaet.
- [x] Eksemplene dekker hver regel, både gyldige og ugyldige tilfeller.
- [x] Begreper fra FOM-01 er lenket, ikke gjentatt.
- [x] Presiseringen i `AGENTS.md` §2.3 er lagt inn (én linje).
- [x] `AGENTS.md` har fått en eksplisitt regel: følg domenespråket i `docs/begreper.md` og unngå termene i _Avoid_-listen der.
