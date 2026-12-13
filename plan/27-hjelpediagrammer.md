---
id: FOM-27
title: "Diagrammene i et utviklingsprosjekt: research med RailTrack"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-13"]
tools: ["read", "edit", "bash"]
---

# FOM-27 · Diagrammene i et utviklingsprosjekt: research med RailTrack

> Oppfølgingsnode fra FOM-13 snitt 8 (beslutning 9 i `plan/13`, «Hjelpediagrammer (#13) og regler (#26)» i ADR-006, issue #13). Skrevet om 2026-12-12: den første versjonen behandlet diagrammene som bilder skrevet for hånd, én fil per diagram med kantene i `fate_text` og «låst» som sluttilstand. Diagrammene fate-eier brukte i RailTrack viser at den modellen bommer. Svarene fate-eier ga i den første versjonen om modell, låsing og avvik mot koden er trukket tilbake.

## Mål
Finne ut hva diagrammene i et utviklingsprosjekt er for Fate, med RailTrack som testtilfelle, slik Wrapped var det for FOM-13. Noden leverer et forslag fate-eier kan avgjøre. Snittene som bygger noe, skrives etter beslutningen.

RailTrack er et prosjekt der Fate allerede styrer planen (`plan/` med RT-noder), og der diagrammene ble laget og endret underveis i arbeidet. Kildene ligger i RailTrack-repoet (`~/development/fagskolen/prosjektoppgave`): `backlog/` (blant annet `kundemote-kart.md`, `kundemote-kart-etter.md`, `brukerflyt.md`, `systemdesign.md`, `fremdrift-hasse.mmd`, `usecase-ledelse-orden.mmd` og PNG-ene), `docs/` (blant annet `02b-brukerreiser.md`, `03-systemdokumentasjon.md`, `00b-begreps-og-kodekart.md` og `figurer/`), `plan/`, `database/` og `src/`.

Det fate-eier har pekt på, og som den første versjonen av noden ikke tok høyde for:
- **Elementene har id-er på tvers av diagrammene.** UJ-01–UJ-06 står i brukerreisen, i flyten per rolle og i tabellen over signal og støy. F1, F2, K1, L1 og Z står både i kundemøtekartet og i beslutningsloggen. UC-L1–UC-L4 kobler et spørsmål til en visning og en beslutning. `brukerflyt.md` har sporbarhet til BR-, FR- og BH-id-er. Diagrammene kan være visninger av en felles modell, ikke bilder.
- **Tilstanden er per element.** Kundemøtekartet går fra nøytralt før møtet til ✓ avklart, – utelukket, ? åpen og parkert etter. Fremdriften har ✓ og ▶.
- **Før og etter er poenget.** Kartet før og etter møtet, og brukerflyt og arkitektur i v1 og v2.
- **Flere diagrammer er avledet av koden.** ER-modellen av databaseskjemaet, tilstandsmaskinen av statustypen for avvik og overgangene, og arkitekturen av pakkene. Avvik mellom diagrammet og koden er da kjernen, ikke et tillegg (#39).
- **Noen diagrammer er allerede fate-innhold.** Kundemøtekartet er en delvis ordning av spørsmål med forutsetninger, nivåer, tilstand per node og Hasse-utlegg nedenfra og opp, samme modell som tekstene i Wrapped. Fremdriften er en Hasse over planen.

## Snitt
- [ ] **Snitt 1: Research og forslag.**
  - Les kildene i RailTrack, og skriv en liste over diagrammene: slag (ER, arkitektur, tilstandsmaskin, brukerflyt, brukerreise, kobling fra spørsmål til visning til beslutning, beslutningskart, fremdrift), kilde (`.md`, `.mmd`, PNG), hva som er avledet av koden og av hvilken fil, og hvilke versjoner som finnes.
  - Skriv en liste over id-ene som går igjen: hvilke id-er står i hvilke diagrammer og dokumenter, og hvor er de definert.
  - Skriv en liste over tilstandene per element og hvordan de vises (✓, –, ?, ▶, farger, stiplet ramme).
  - For hvert slag diagram: si om det er (a) avledet av koden, (b) en visning av elementer med id-er som har sin egen tilstand, (c) en delvis ordning som allerede passer kontrakten for fate-innhold, eller (d) noe annet. Si hva kontrakten i `docs/schema/content.md` kan bruke uendret, og hva som mangler.
  - Foreslå hva som er innholdsfiler (elementene, diagrammene eller begge), hvordan versjoner som før og etter representeres, og hvordan et avvik mot koden oppdages. Vis forslaget på minst to av diagrammene i RailTrack.
  - Skriv funnene i `docs/research/fom-27-diagrammer-railtrack.md`, med [V] for det som er lest ordrett og [S] for sammendrag, som i `docs/research/fom-13-innhold-og-grafer.md`.
  - Stopp for fate-eiers beslutning. Snittene som bygger noe, skrives i denne noden etter beslutningen.

## Notat
- **Oppsett:** Noden kjøres med utfører og revisor etter [`docs/arbeidsmaate.md`](../docs/arbeidsmaate.md).
- **Avgrensning:** Snitt 1 skriver bare i `docs/research/` i fate-of-man. RailTrack leses og endres ikke.
- **Spørsmål til fate-eier, før snitt 2:**
  - **Premisset:** Beslutning 9 i FOM-13 og #13 sier at diagrammene er hjelpemidler som ikke styrer arbeidet. I RailTrack styrte kundemøtekartet møtet, og fremdriften var planen. Gjelder premisset fortsatt, eller skal noen diagrammer kunne styre?
  - **Modellen:** Elementer eller diagrammer som innholdsfiler, etter forslaget fra snitt 1.
  - **Avledet av koden:** Hører avvik mot koden til denne noden? Da løses #39 her.
  - **Versjoner:** Er før og etter git-historikk, egne filer eller tilstander i loggen?
- **Utenfor noden:**
  - **Diagrammer for fate-of-man:** fate-of-man får ikke egne diagrammer eller sin egen `fate-content.json` i denne noden. Det avgjøres når FOM-21 er levert.
  - **FateMonitor:** Visningen hører til #13.
  - **Plan og diagrammer:** Koblingen fra plan-noder til elementene hører til FOM-23 (`touches`).
  - **Utlegget:** Hasse-utlegget hører til FOM-25 og FOM-26.
  - **Reglene:** Reglene hører til FOM-28.
  - **Banen per node:** Banen per node (#24) er ikke innhold (ADR-006).

## Definition of Done
- [ ] **Snitt 1:** `docs/research/fom-27-diagrammer-railtrack.md` har listene over diagrammene, id-ene og tilstandene i RailTrack, en vurdering per slag diagram mot kontrakten, og et forslag vist på minst to diagrammer. Hver påstand om RailTrack viser til filen den er hentet fra.
- [ ] Spørsmålene i `## Notat` er avgjort av fate-eier, og snittene som bygger noe, er skrevet i noden.
- [ ] `swift test`, `fate check plan`, `fate scan` og `fate gate` gir exit 0 etter hvert snitt.
