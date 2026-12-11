---
id: FOM-11
title: "fate init kan brukes fra en tom mappe uten forkunnskap"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-07"]
tools: ["read", "edit", "bash"]
---

# FOM-11 · Enklere oppstart med `fate init`

> Fra issue vardaasen/fate-of-man#2. Løsningen avgjøres i nodens PR.

## Mål
Den som står i en tom mappe, skal kunne starte et prosjekt med `fate init` uten å vite på forhånd hva profilene (`--profile`) heter, hva poolen (`--pool`) er eller hvor Fate of Man er klonet. Oppstarten for fate-of-text krevde `fate init --profile solo-ux --pool <sti> --dry-run`, og tre spørsmål sto ubesvart:

1. **Profil:** `fate init` uten argumenter sier ikke hvilke profiler som finnes, eller hva som skiller `lett`, `solo-ux` og `fler-agent`.
2. **Pool:** `--pool` krever en sti til en katalog i Fate of Man-repoet, og ordet «pool» er ikke forklart der brukeren møter det. Det samme gjelder rådet om `fate scan --profile … --pool <pool>` etterpå.
3. **Tørrkjøring:** Om `fate init` bør vise planen som standard og kreve et eksplisitt valg for å skrive.

Det som virker i dag, skal beholdes: utskriften lister hver fil, viser feltene som må fylles ut og sier hva neste steg er.

## Definition of Done
- [ ] `fate init` uten argumenter forteller hvilke profiler som finnes og hva som skiller dem. Det er vist med en test eller en dokumentert kjøring.
- [ ] Brukeren får forklart hva poolen (`--pool`) er, og kan starte uten å skrive stien til poolen selv, eller får en feilmelding som sier nøyaktig hva som mangler. Det er vist med en test.
- [ ] Valget om tørrkjøring som standard er tatt og begrunnet i PR-en eller i `docs/decisions.md`, og oppførselen er dekket av en test.
- [ ] Rådet om `fate scan` etter `fate init` kan kjøres som det står.
- [ ] `swift test` er grønn.
