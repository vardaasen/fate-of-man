---
id: FOM-14
title: "Vakten skiller arbeid på en node fra endringer i forfatterens tekst"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-13", "FOM-16"]
tools: ["read", "edit", "bash"]
---

# FOM-14 · Forfatterens tekst

> Fra issue vardaasen/fate-of-man#4. Løsningen avgjøres i nodens PR.

## Mål
I et skriveprosjekt eier forfatteren teksten, og agenten endrer den aldri uten at forfatteren ber om det. Vakten kan ikke håndheve dette i dag:

- **`executable-node`** slipper gjennom alle endringer i repoet så snart én node er Executable, uansett hvilken fil som endres eller hva noden gjelder. En godkjent node om å kontrollere kildene i WR-14 åpner dermed for å endre selve teksten i WR-14 og alle andre tekster.
- **Samme fil har to eiere.** I Wrapped står forfatterens tekst under `## Tekst` i `noder/*.md`, ved siden av felt agenten skal sette, for eksempel kildekontrollen.
- **Teksten ligger ofte utenfor repoet.** I fate-of-text er planen i ett repo og teksten i et annet, og `GuardEngine` svarer `.allow` på alt utenfor repoet.

Målet er at endringer i forfatterens tekst krever at forfatteren har bedt om nettopp den endringen, også når en node er Executable. Felt agenten har lov til å sette, skal fortsatt kunne endres, også i samme fil. Det skal også finnes et svar på hvordan tekst utenfor plan-repoet behandles.

**Avhengigheter:**
- **FOM-16:** Etter ADR-005 (FOM-15) bygges vernet mot skallendringer og verktøyuavhengige filendringer på grensekontrollen (`fate gate`) i stedet for skall-hvitlister og tilbakerulling. Regelen for forfatterens tekst må derfor bygge på diff-motoren i FOM-16, i tillegg til `PreToolUse`-porten for filverktøyene.
- **FOM-13:** FOM-14 avhenger av kontrakten fra FOM-13 (skjema og deklarasjon av hvor innholdet ligger og hva som er forfatterens tekst), ikke av de taktiske oppfølgingsnodene for ruter, Hasse-utlegg og plan-kobling. Slik deklareres innholdet på ett sted uten at prosjektet får to oppsett som kan gli fra hverandre.

## Definition of Done
- [ ] Med en Executable node som gjelder noe annet, blir en endring i forfatterens tekst avvist i grensekontrollen (`fate gate`), uavhengig av om endringen ble gjort med filverktøy eller gjennom skallet, og i `PreToolUse`-porten for filverktøyene i Claude Code, `agy` og Copilot. Det er vist med tester for grensekontrollen og for alle tre filverktøy-adapterne.
- [ ] En endring av et felt agenten har lov til å sette, i samme fil som forfatterens tekst, slipper gjennom. Det er vist med en test.
- [ ] En endring som forfatteren har bedt om, slipper gjennom, og måten forfatteren ber om den på, er dokumentert.
- [ ] Tekst utenfor plan-repoet er enten vernet eller dokumentert som ikke dekket, og `fate scan` rapporterer det ærlig.
- [ ] Verifisert ende-til-ende mot Wrapped eller en kopi i et midlertidig repo. Loggen står i `## Notat` uten maskinstier.
- [ ] `swift test` er grønn.
