---
id: FOM-10
title: "fate hasse --mermaid tegner nedenfra og opp, som fate tui"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-04"]
tools: ["read", "edit", "bash"]
---

# FOM-10 · Mermaid-utlegg nedenfra og opp

> Fra issue vardaasen/fate-of-man#1. Løsningen avgjøres i nodens PR.

## Mål
Et Hasse-diagram leses nedenfra og opp: avhengigheten står nederst, og det som bygger på den, står over. `fate tui` tegner slik, men `fate hasse --mermaid` skriver `graph TD`, så den samme planen får motsatt retning i Mermaid-visere. Begge flatene skal vise samme retning, slik at en figur fra `fate hasse --mermaid` kan brukes uten å snus for hånd.

Berørt kode slik den står i dag: `Sources/FateCore/Graph/Mermaid.swift` (utlegg og doc-kommentar) og `Tests/FateCoreTests/GraphTests.swift` (prefiks-testen).

## Definition of Done
- [ ] `fate hasse plan --mermaid` gir et diagram der en avhengighet tegnes under noden som avhenger av den. Det er vist med en test som sjekker retningen og kantene, ikke bare prefikset.
- [ ] Doc-kommentaren i `Mermaid.swift` og eventuell dokumentasjon som nevner `graph TD`, beskriver den nye retningen.
- [ ] `swift test` er grønn.
