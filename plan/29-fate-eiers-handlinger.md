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

I FOM-30 (desember 2026) gikk handlingene gjennom kommandoer som kontrolløren skrev i samtalen, og fate-eier limte dem inn i terminalen. Lange linjer ble brutt ved innlimingen. Det ga commit-meldinger med mellomrom midt i (bc3c9ec, e1ec32d), et linjeskift i tittelen på #65, og en merge der `git branch -d` ble kjørt uten grennavn. Fate-eier har for det meste rettet linjene for hånd. Handlinger som tekst i en samtale er skjøre. De bør være kommandoer og knapper.

## Mål

Fate-eiers faste handlinger i banen for en node gjøres i dag for hånd i terminalen, etter kommandoer som Claude skriver i samtalen:

- godkjenning: rediger `approved` i `plan/`, `git commit -m "plan: godkjenn FOM-nn"` og push;
- done: rediger `status`, commit og push;
- merge: `git switch master`, `fate merge <gren>`, `git push`, `git branch -d <gren>`;
- planen etter merge: avhaking av fate-snittet og valgene under «Avgjort i snittene» i noden, så commit og push av bare `plan/`;
- opprydding: grenen ligger igjen lokalt til den slettes for hånd. Grenene pushes ikke lenger (`docs/arbeidsmaate.md`), så det er ingen grener å rydde på GitHub.

FateMonitor har allerede knapper for `approve`, `pause`, `resume` og `revoke` (`HumanAction`, `PlanWriter`), men de skriver bare filen og committer ikke (#8). Godkjenningen kan da ligge ucommittet når agenten starter, slik den gjorde for FOM-15.

Målet er at hver handling finnes én gang i FateCore, kan kjøres som kommando i `fate`, og vises som knapp i FateMonitor. Kommandoen kommer først, knappen kaller samme kode. Hver handling gir en commit i fate-eiers navn som bare inneholder det handlingen gjelder, og skriver aldri på en agentgren.

`fate merge` gir i dag uklare feil for det fate-eier oftest gjør feil: en gren som ikke finnes eller allerede er merget, gir feilen fra git («Needed a single revision»), og merge krever at hovedgrenen er sjekket ut (#64).

## Snitt

- [ ] **Snitt 1: `fate merge` sletter den lokale grenen og sier hva som er galt.** Etter en vellykket merge slettes agentgrenen lokalt, bare når den er en forfar til hovedgrenen (som `git branch -d`). En blokkert merge rører ikke grenen. Utdataene i tekst og `--json` sier at grenen er slettet. En gren som ikke finnes, eller som allerede er merget, gir en melding som sier det, ikke feilen fra git. Om merge skal kreve at hovedgrenen er sjekket ut, avgjøres med #64.
- [ ] **Snitt 2: `fate merge --push`.** Pusher hovedgrenen etter en vellykket merge. Feiler push, sier utdataene det, og den lokale grenen er likevel slettet bare hvis merge lyktes.
- [ ] **Snitt 3: Godkjenn og done gir en commit (#8).** `fate approve FOM-nn` og `fate done FOM-nn` (eller navnet fate-eier velger) skriver filen med `PlanWriter` og committer bare den filen på hovedgrenen, med meldingene `plan: godkjenn FOM-nn` og `FOM-nn: done`. På samme måte committer en kommando endringene i en node etter merge (avhaking og «Avgjort i snittene»), bare i `plan/` og med en melding som kommandoen lager.
- [ ] **Snitt 4: Knappene i FateMonitor committer.** Godkjenn og done i FateMonitor bruker funksjonene fra snitt 3. En avvisning fra git-gulvet eller stale-vernet vises i monitoren.
- [ ] **Snitt 5: Merge i FateMonitor.** En knapp for `fate merge` med valgene fra snitt 1 og 2, vist bare når grenen kan merges.
- [ ] **Snitt 6: Dokumentasjonen.** README, `fate help` og `docs/arbeidsmaate.md`. ADR-003 sier i dag at `complete` ikke har noen knapp. Beslutningen rettes, og ADR-en får skrevet inn hva den hvilte på: knappene skrev bare filen og committet ikke, så en done-knapp ville gjort det like lett å godta en leveranse som å trykke feil.

## Notat

### Spørsmål til fate-eier

- **Før godkjenning:** Skal FOM-11 (`fate init` fra en tom mappe) lande først, som `depends_on`? Fate-eier mener det kan være nyttig. `fate init` avgjør hvordan et repo settes opp, med poolen og hookene, og kommandoene her skal virke i repoer satt opp slik.

- **Før godkjenning:** Skal `fate` røre nettverket? I dag gjør ingen kommando det. Snitt 2 krever push med fate-eiers nøkler. Alternativet er at `fate merge` skriver ut push-kommandoen, og at sletting på GitHub blir en egen kommando.
- **Før snitt 1:** Skal slettingen være standard, eller kreve et flagg (`--delete-branch`)? Standard gir minst å huske; flagg gir ingen overraskelser i andre repoer som bruker `fate init`.
- **Før snitt 3:** Hva tilbakekall gjør når godkjenningen allerede er committet (#8): ny commit, eller endre den forrige når den ikke er pushet?
- **Før snitt 3:** Hvilken gren commitene havner på når en annen gren er sjekket ut (#33, #44). Med utføreren i hovedrepoet er det i dag ofte agentgrenen som er sjekket ut.
- **Før snitt 5:** Skal FateMonitor vise status fra CI på master etter merge, eller holder det med `fate gate` før merge? Det er ingen PR før merge (`docs/arbeidsmaate.md`).

### Utenfor noden

- Arbeidsmodus, roller og banen per node i FateMonitor (#24), utover knappene.
- Utføreren i en egen klone (#44).
- Hvilken gren som er hovedgrenen (#33).
- Hvordan `fate` og FateMonitor kommer til brukeren, og at `fate` må bygges på nytt etter `rm -rf .build` (#65).

## Definition of Done

- [ ] `fate merge` sletter agentgrenen lokalt etter en vellykket merge og rører den ikke ved en blokkert merge.
- [ ] Med `--push` pushes hovedgrenen etter en vellykket merge, og en mislykket push sies tydelig.
- [ ] En gren som ikke finnes eller allerede er merget, gir en melding som sier det.
- [ ] Godkjenn, done og endringene i en node etter merge gir hver én commit som bare inneholder node-filen, på hovedgrenen.
- [ ] Knappene i FateMonitor bruker samme funksjoner som kommandoene og viser avvisninger.
- [ ] README, `fate help`, `docs/arbeidsmaate.md` og ADR-003 stemmer med kommandoene og knappene.
