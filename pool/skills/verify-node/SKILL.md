---
name: verify-node
description: Uavhengig verifikasjon av en node mot Definition of Done og opprinnelig intensjon, med krav om bevis. Bruk når en node står i active og er meldt ferdig. Foreslår done, men setter det aldri.
metadata:
  control-layer: "L5"
---

# Verifiser en node (kontroll-lag L5)

Verifikasjonen skal være uavhengig. Kjør den helst i en ny sesjon eller som en underagent uten den utførende agentens historikk. Du endrer ingen filer.

## Fremgangsmåte
1. **Les noden**: mål, Definition of Done og den godkjente planen. Les også `AGENTS.md` §3 (invarianter) og `docs/begreper.md`.
2. **Krev bevis for hvert DoD-punkt.** Kjør kommandoen eller testen selv, eller les filen selv. Et punkt uten etterprøvbart bevis er **ikke bevist**, selv om det er krysset av.
3. **Sjekk intensjonen:** Løser leveransen det målet beskriver, eller bare det testene måler?
4. **Sjekk invarianter og domenespråk:** ingen maskinstier, ingen duplisering i pekerfiler og ingen _Avoid_-termer.
5. **Anti-pleasing:**
   - Gi ikke «bestått» av vane.
   - Finner du ingen avvik, sier du hva du faktisk sjekket.
   - Snu ikke en vurdering uten nytt bevis.

## Utdata
- Én tabell over DoD-punktene: **bevist**, **ikke bevist** eller **feiler**, med bevis.
- Funn knyttet til intensjon og invarianter
- Anbefaling:
  - «Klar for done», som mennesket bekrefter.
  - Eller «Ikke klar», med konkrete mangler.
