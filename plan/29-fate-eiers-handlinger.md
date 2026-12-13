---
id: FOM-29
title: "Fate-eiers handlinger som kommandoer og knapper: godkjenn, done, merge og opprydding"
level: tactical
status: backlog
approved: false
depends_on: ["FOM-20"]
tools: ["read", "edit", "bash"]
---

# FOM-29 · Fate-eiers handlinger som kommandoer og knapper

Opphav: fate-eier ville at `fate merge` skal slette grenen etter seg, «på linje med flere andre verktøy jeg vil ha som brukbare knapper for approve og commit og merge». Samler #8 og den delen av #24 som gjelder neste handling for fate-eier.

## Mål

Fate-eiers faste handlinger i banen for en node gjøres i dag for hånd i terminalen, etter kommandoer som Claude skriver i samtalen:

- godkjenning: rediger `approved` i `plan/`, `git commit -m "plan: godkjenn FOM-nn"` og push;
- done: rediger `status`, commit og push;
- merge: `git switch master`, `fate merge <gren>`, `git push`;
- opprydding: grenen ligger igjen både lokalt og på GitHub. Repoet har `delete_branch_on_merge=false`, og innstillingen ville uansett ikke slått til, fordi PR-en ikke merges på GitHub.

FateMonitor har allerede knapper for `approve`, `pause`, `resume` og `revoke` (`HumanAction`, `PlanWriter`), men de skriver bare filen og committer ikke (#8). Godkjenningen kan da ligge ucommittet når agenten starter, slik den gjorde for FOM-15.

Målet er at hver handling finnes én gang i FateCore, kan kjøres som kommando i `fate`, og vises som knapp i FateMonitor. Kommandoen kommer først, knappen kaller samme kode. Hver handling gir en commit i fate-eiers navn som bare inneholder det handlingen gjelder, og skriver aldri på en agentgren.

Rekkefølgen ved merge betyr noe for GitHub: slettes grenen på GitHub før hovedgrenen er pushet, lukkes PR-en som ikke merget, og den blir ikke merget når hovedgrenen kommer etter. Opprydding på GitHub må derfor komme etter push av hovedgrenen.

## Snitt

- [ ] **Snitt 1: `fate merge` sletter den lokale grenen.** Etter en vellykket merge slettes agentgrenen lokalt, bare når den er en forfar til hovedgrenen (som `git branch -d`). En blokkert merge rører ikke grenen. Utdataene i tekst og `--json` sier at grenen er slettet.
- [ ] **Snitt 2: `fate merge --push`.** Pusher hovedgrenen og sletter deretter agentgrenen på remote, i den rekkefølgen. Feiler push, slettes ingenting på remote.
- [ ] **Snitt 3: Godkjenn og done gir en commit (#8).** `fate approve FOM-nn` og `fate done FOM-nn` (eller navnet fate-eier velger) skriver filen med `PlanWriter` og committer bare den filen på hovedgrenen, med meldingene `plan: godkjenn FOM-nn` og `FOM-nn: done`.
- [ ] **Snitt 4: Knappene i FateMonitor committer.** Godkjenn og done i FateMonitor bruker funksjonene fra snitt 3. En avvisning fra git-gulvet eller stale-vernet vises i monitoren.
- [ ] **Snitt 5: Merge i FateMonitor.** En knapp for `fate merge` med valgene fra snitt 1 og 2, vist bare når grenen kan merges.
- [ ] **Snitt 6: Dokumentasjonen.** README, `fate help` og `docs/arbeidsmaate.md`. ADR-003 sier i dag at `complete` ikke har noen knapp. Beslutningen rettes, og ADR-en får skrevet inn hva den hvilte på: knappene skrev bare filen og committet ikke, så en done-knapp ville gjort det like lett å godta en leveranse som å trykke feil.

## Notat

### Spørsmål til fate-eier

- **Før godkjenning:** Skal `fate` røre nettverket? I dag gjør ingen kommando det. Snitt 2 krever push med fate-eiers nøkler. Alternativet er at `fate merge` skriver ut push-kommandoen, og at sletting på GitHub blir en egen kommando.
- **Før snitt 1:** Skal slettingen være standard, eller kreve et flagg (`--delete-branch`)? Standard gir minst å huske; flagg gir ingen overraskelser i andre repoer som bruker `fate init`.
- **Før snitt 3:** Hva tilbakekall gjør når godkjenningen allerede er committet (#8): ny commit, eller endre den forrige når den ikke er pushet?
- **Før snitt 3:** Hvilken gren commitene havner på når en annen gren er sjekket ut (#33, #44). Med utføreren i hovedrepoet er det i dag ofte agentgrenen som er sjekket ut.
- **Før snitt 5:** Skal FateMonitor vise PR-status og CI før merge-knappen er aktiv, eller holder det med `fate gate`?

### Utenfor noden

- Arbeidsmodus, roller og banen per node i FateMonitor (#24), utover knappene.
- Utføreren i en egen klone (#44).
- Hvilken gren som er hovedgrenen (#33).

## Definition of Done

- [ ] `fate merge` sletter agentgrenen lokalt etter en vellykket merge og rører den ikke ved en blokkert merge.
- [ ] Med `--push` pushes hovedgrenen før grenen slettes på remote, og en mislykket push sletter ingenting.
- [ ] Godkjenn og done gir hver én commit som bare inneholder node-filen, på hovedgrenen.
- [ ] Knappene i FateMonitor bruker samme funksjoner som kommandoene og viser avvisninger.
- [ ] README, `fate help`, `docs/arbeidsmaate.md` og ADR-003 stemmer med kommandoene og knappene.
