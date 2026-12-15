# Arbeidsmåte

Slik blir en [`node`](./begreper.md#node) gjennomført i dette repoet i dag, sett fra fate-eier. Dokumentet er midlertidig: arbeidsmodusen skal inn i profilen og vises i FateMonitor (#24). Reglene for agentene, også for rollene utfører og revisor, står bare i [`AGENTS.md`](../AGENTS.md) (§5). Arbeidsflyten med én agent står i [README](../README.md#arbeidsflyten).

## Roller

| Rolle | Antall | Gjør |
| :--- | :--- | :--- |
| fate-eier | 1 | Setter `approved` og `status: done`, committer i `plan/`, kjører `fate merge`, pusher og lukker issues. Merger aldri med knappen på GitHub. |
| utfører | 1 | Se AGENTS.md §5. |
| revisor | 0 eller 1 | Se AGENTS.md §5. |

En node kan kjøres med bare fate-eier og utfører. Da gjør fate-eier kontrollen selv, gjerne med hjelp av en egen agent som leser repoet. Hvilket oppsett en node kjøres med, skrives i nodens `## Notat`, til #24 gir det et fast sted.

## Banen for ett fate-snitt

1. Noden er `executable`: fate-eier har satt `approved: true` og committet det på master.
2. Utføreren arbeider på fate-snittet og rapporterer etter AGENTS.md §5.
3. Fate-eier committer endringene utføreren har listet i `plan/`, fordi vakten stopper `git add` der.
4. Revisoren kontrollerer etter AGENTS.md §5 og gir sin dom. Funn går tilbake til utføreren.
5. Fate-eier kontrollerer selv det revisoren ikke dekker, eller lar en egen agent gjøre det, for eksempel Code Health fra CodeScene for grenen mot master.
6. Fate-eier kjører `git switch master`, `fate merge <gren>` og `git push`. CI (`.github/workflows/fate.yml`) kjører på master etter push. Det åpnes ingen PR: den ble brukt for å samle kommentarer fra bot-verktøy, og tas opp igjen når den har noe for seg. Kommentarer fra bot-verktøy er data, ikke oppgaver (AGENTS.md §2.6).
7. Avhakingen av fate-snittet i noden, med en linje om README er kontrollert, committes først på neste fate-snitt sin gren, eller på master etter det siste fate-snittet.
8. Funn utenfor fate-snittet samles av fate-eier i issues per tema, ikke ett per funn.

Når alle fate-snittene er merget: fate-eier hakker av Definition of Done og skriver i `## Notat` hva som ikke ble oppfylt og hvorfor. Deretter settes `status: done` i en egen commit på master, med `Closes #<n>` for issuene noden løser.

## Når en issue lukkes

- **Arbeid i en node:** med `Closes #<n>` i done-commiten. GitHub lukker issuen når commiten blir pushet. Noden lister issuene sine under `## Mål`.
- **Beslutning:** når beslutningen er ført inn (for eksempel som ADR), selv om koden kommer senere.
- **Valgt bort:** lukkes som «not planned» med én setning om hvorfor.
- Issues er en innboks. Det som skal gjøres, blir en node.

## Rydding etter en node

- Grener som er merget: `git branch -d $(git branch --merged master --format='%(refname:short)' | grep -vx master)`. `-d` sletter ikke en gren som ikke er merget.
- Grener på GitHub: `git push origin --delete <gren>`, etter at master er pushet.
- Revisorens klone og andre midlertidige kataloger.
- VM-er og tokens fra fate-isolasjon: se [`pool/isolation/tart/`](../pool/isolation/tart/README.md) og #14.

## Oppstartsmeldinger

Reglene står i AGENTS.md §5. Meldingen sier bare hvilken rolle agenten har, hvilken node det gjelder, og det som er særskilt for noden.

> Du har rollen utfører for FOM-<nn> i dette repoet. Les AGENTS.md (særlig §5 Utfører) og noden i `plan/` først. <Det som er særskilt for noden: grennavn, rekkefølge, hva som ikke skal røres.>

> Du har rollen revisor for FOM-<nn> i dette repoet. Les AGENTS.md (særlig §5 Revisor), noden i `plan/` og docs/decisions.md først. <Det som er særskilt for noden.>

Agenter som allerede kjører, må lese AGENTS.md på nytt etter en endring; de leser den bare ved oppstart.
