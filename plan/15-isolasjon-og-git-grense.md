---
id: FOM-15
title: "Isolasjon og kontroll ved git-grensen i stedet for tilbakerulling"
level: strategic
status: active
approved: true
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
- [x] Alle fem åpne spørsmålene fra issue vardaasen/fate-of-man#7 er besvart og begrunnet.
- [x] Beslutningen er logget som en ADR i `docs/decisions.md`, og eventuelle nye begreper står i `docs/begreper.md`.
- [x] Eventuelle taktiske oppfølgingsnoder for valgt retning er opprettet i `plan/` med `approved: false`, og konsekvensene for skalldekning for `agy` og Copilot, FOM-13 og FOM-14 er tydeliggjort.
- [x] `fate check plan` og `swift test` er grønne, og `fate scan` har ingen nye `_Avoid_`-treff.

## Notat

### Svar på de fem åpne spørsmålene (ADR-005, 2026-12-08)
1. **Isolasjonsmodell:** FOM-15 fastsetter kravet, og FOM-17 velger mekanismen empirisk (Linux-container, egen begrenset macOS-bruker eller VM). Kravet er at OS-et hindrer agenten i å skrive til Fates hovedrepo og dets `.git/`, at agenten har skrivebeskyttet lesetilgang til hovedgrenen for å hente (`fetch`) og rebase i sin egen separate klone, og at agenten bare leverer commits som Fate henter (`fetch`). `git worktree` (delt `.git/`) og uisolert lokal klone er bare bekvemmeligheter, ikke isolasjon eller hard port. Statiske `fate scan` kan ikke kontrollere OS-isolasjon ved kjøring og skal derfor rapportere `myk_regel` (aldri `hard_port`) der isolasjonen ikke kan verifiseres.
2. **Hvor grensekontrollen kjører:** Lokalt i repoet der Fate er, gjennom én diff-motor i `FateCore` (`fate gate <base>..<head>`) på `base = git merge-base <hovedgren> <agent-gren>`. Brukes av `fate merge <gren>` (kjører kontroll før `git merge --ff-only`, avviser uten å røre hovedgrenen) og av `pre-merge-commit` som sikkerhetsnett ved merge-commits. `executable-node` sjekkes mot både `base` og gjeldende hovedgren. Agenten setter `backlog → active` på agent-grenen; bare mennesket setter `approved: true` og `active → done`, på hovedgrenen som egne commits (se `docs/schema/plan-node.md` og issue #8). `fate gate` avviser `status: done` på agent-grenen.
3. **Rollen til `PreToolUse`-vakten for filverktøy:** Beholdes som en hard port for filverktøyene i Claude Code, `agy` og Copilot, men invariantene for repoet hviler ikke på den. I `fate scan` (`Scanner.swift:216`, `max()` over `enforcement`) skal ikke filverktøy-porten alene løfte hele kontroll-laget til `hard_port` når skallet er åpent og isolasjonen ikke kan kontrolleres statisk.
4. **Skjebnen til Snitt 1 av FOM-12:** Beholdes midlertidig mens `FOM-16` og `FOM-17` bygges, og fjernes deretter i `FOM-18` (1 144 linjer skallkode og 391 linjer tester). Det bygges ikke skall-adaptere for `agy` og Copilot.
5. **Samspill med FOM-13 og FOM-14:** Begge kobles på git-diffen i grensekontrollen (`FOM-16`), og `FOM-14` flyttes til `depends_on: ["FOM-13", "FOM-16"]`. Wrapped-katalogen (`~/notes/scrivener/spotify-article/wrapped-artikkel`) har sin egen `plan/` (`PL-n`-noder) i samme katalog som `noder/` og `tekst/`, men er ikke et git-repo i dag. Med `git init` der blir plan og tekst ett repo uten behov for autorisering på tvers av repoer (det gjelder bare oppsettet i `fate-of-text`, som står på pause). Om Wrapped skal bli et git-repo, avgjør forfatteren.

**Kodefunn som tas i FOM-16 (ikke endret i dette steget):** `Sources/FateCore/Model/Transition.swift` (`Actor.agentOnHumanInstruction` og `case .complete`) og `Tests/FateCoreTests/TransitionTests.swift` bygger fortsatt på unntaket som nå er fjernet fra `docs/schema/plan-node.md`. Innstrammingen av koden er lagt inn i `FOM-16`.
