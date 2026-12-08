---
id: FOM-15
title: "Isolasjon og kontroll ved git-grensen i stedet for tilbakerulling"
level: strategic
status: backlog
approved: false
depends_on: ["FOM-12"]
tools: ["read", "edit", "bash"]
---

# FOM-15 · Isolasjon og kontroll ved git-grensen

> Fra issue vardaasen/fate-of-man#7. Noden er strategisk: den skal avgjøre retningen og svare på de åpne spørsmålene før videre arbeid på skalldekning for `agy` og Copilot og tilstøtende porter (FOM-14).

## Mål
Snitt 1 av FOM-12 viser at vern mot skallendringer mens agenten skriver rett i det ekte arbeidstreet har strukturelle svakheter: en hvitliste over skallkommandoer blir aldri ferdig (hvert verktøy har flagg som kjører kode eller skriver filer), tilbakerulling reparerer etter at skaden har skjedd og kan kollidere med parallelle kall eller feile, øyeblikksbildet ligger i `.git/fate-guard/`, hver harness krever sin egen skall-adapter, og hooks lastes først ved øktstart.

Kjernen i problemet fra issue #5 og #7 er at invariantene gjelder det som lander i repoet: bare mennesket setter `approved`, agenten endrer bare det en Executable node dekker, og ingen maskinstier kommer inn. Hvis agenten arbeider isolert (for eksempel i en git-worktree, en container eller sandkasse) og leverer commits på sin egen gren, er alt på den grenen per definisjon agentens arbeid. Da kan Fate kontrollere hele diffen ved git-grensen og avvise brudd før de noen gang kommer inn — likt for Claude Code, `agy` og Copilot, uten tilbakerulling.

Målet med denne strategiske noden er å velge retning og svare på de fem åpne spørsmålene fra issue #7:
1. **Isolasjonsmodell:** Hvilken isolasjon som skal være standard, og om Fate skal starte den eller bare kreve den.
2. **Hvor grensekontrollen kjører:** En kommando som `fate merge`, en `pre-merge`-hook, eller begge.
3. **Rollen til `PreToolUse`-vakten for filverktøy:** Om den skal forbli en port, eller bli et tidlig varsel ved siden av grensekontrollen.
4. **Skjebnen til Snitt 1 av FOM-12:** Om skallvakten og etterkontrollen skal beholdes som et ekstra vern eller fjernes når grensekontrollen er på plass.
5. **Samspill med innhold og forfatterens tekst:** Hvordan isolasjon og grensekontroll virker for innhold som ikke er arbeid (FOM-13 / #3) og forfatterens tekst (FOM-14 / #4).

## Definition of Done
- [ ] Alle fem åpne spørsmålene fra issue vardaasen/fate-of-man#7 er besvart og begrunnet.
- [ ] Beslutningen er logget som en ADR i `docs/decisions.md`, og eventuelle nye begreper står i `docs/begreper.md`.
- [ ] Eventuelle taktiske oppfølgingsnoder for valgt retning er opprettet i `plan/` med `approved: false`, og konsekvensene for skalldekning for `agy` og Copilot, FOM-13 og FOM-14 er tydeliggjort.
- [ ] `fate check plan` og `swift test` er grønne, og `fate scan` har ingen nye `_Avoid_`-treff.
