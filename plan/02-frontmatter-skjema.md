---
id: FOM-02
title: "Frontmatter-skjema for plan-noder (felt, typestate, Eligible/Executable)"
layer: tactical
status: backlog
approved: false
depends_on: ["FOM-00", "FOM-01"]
tools: ["read", "edit"]
---

# FOM-02 · Frontmatter-skjema

## Mål
Definere det formelle skjemaet for `plan/*.md` som eneste kilde til sannhet. `FateCore` (FOM-04) skal implementere skjemaet og består fixturene herfra. Noden **eier** felt- og typestate-definisjonen. Overordnede begreper lenkes til FOM-01 og gjentas ikke.
1. **`docs/schema/plan-node.md` (normativ) + `docs/schema/plan-node.schema.json`:**
   - Felt og typer, inkludert hvilke som er påkrevd og hvilke som er valgfrie (blant annet `owner` og `tools`).
   - Lukkede enums for `status` og `layer`.
   - `depends_on` deklarerer nodens **sanne direkte avhengigheter**. Redundante (transitive) kanter er tillatt, og Hasse-motoren tar den transitive reduksjonen.
2. **Typestate:** Tillatte statusoverganger. Bare mennesket kan sette `approved`.
3. **Formelle predikater:**
   - **Eligible (på fronten):** `∀ d ∈ depends_on: d.status == done`. Noden er synlig for mennesket slik at den kan godkjennes.
   - **Executable (kjørbar):** `Eligible ∧ approved == true`. Først da får agenten starte.
4. **Fixtures:** `docs/schema/examples/{valid,invalid}/*.md`, minst én per regel.
5. **Normalisering:** Alle eksisterende `plan/*.md` bringes i samsvar med skjemaet (i dag har `FOM-00` `owner` mens de andre har `tools`).
6. **Én linjes presisering i `AGENTS.md` §2.3:** «Eligible» (alle `depends_on` er `done`) betyr synlig for godkjenning. «Executable» (Eligible ∧ `approved: true`) er det eneste som gir agenten lov til å starte. Linjen lenker til `docs/schema/plan-node.md`.

## Definition of Done
- [ ] Alle `plan/*.md` validerer mot skjemaet.
- [ ] Fixturene dekker hver regel, både gyldige og ugyldige tilfeller.
- [ ] Begreper fra FOM-01 er lenket, ikke gjentatt.
- [ ] Presiseringen i `AGENTS.md` §2.3 er lagt inn (én linje).
- [ ] `AGENTS.md` har fått en eksplisitt regel: følg domenespråket i `docs/begreper.md` og unngå termene i _Avoid_-listen der.
