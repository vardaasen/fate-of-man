---
id: FOM-01
title: "Dokumentasjon — 5-lags kontrollflyt og overordnede begreper"
level: strategic
status: done
approved: true
depends_on: ["FOM-00"]
tools: ["read", "edit"]
---

# FOM-01 · Dokumentasjon (5-lags teori og begreper)

## Mål
Gjøre research-grunnlaget i `docs/research/` om til normativ, kortfattet dokumentasjon som resten av grafen kan lene seg på. Noden **eier** teorien og de overordnede begrepene. Formelle felt- og typestate-definisjoner hører til FOM-02 og skal ikke dupliseres her.
1. **`docs/README.md`:** Indeks over dokumentasjonen.
2. **`docs/kontrollflyt-5-lag.md`:** Normativ beskrivelse av de 5 ortogonale kontroll-lagene, destillert fra `docs/research/`. Research-filene forblir kildemateriale.
3. **Ordliste:** Konseptuelle definisjoner av *node, avhengighet, Hasse-kant, front, plannivå (strategisk/taktisk), kontroll-lag og menneske-godkjenning*.
4. **ADR-002 i `docs/decisions.md`:** «Spesifikasjon før implementasjon». Dokumentasjon, skjema og pool kommer før `FateCore`, og koden implementerer spesifikasjonen.

## Definition of Done
- [x] Hvert begrep er definert nøyaktig ett sted.
- [x] Ingen regler fra `AGENTS.md` er duplisert, bare lenket.
- [x] ADR-002 er ført i `docs/decisions.md`.
