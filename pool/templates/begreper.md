# Begreper — {{PROSJEKT}}

Dette er den eneste kilden til definisjoner av begrepene i dette repoet. Andre dokumenter lenker hit i stedet for å gjenta dem.

## Domenebegreper
<!-- Ett begrep per ###-overskrift, med én til tre setningers definisjon. -->

<!-- fom:profil solo-ux fler-agent -->
## Plan-begreper

### Node
En arbeidspakke i `plan/`: én Markdown-fil med YAML-frontmatter (`id`, `title`, `level`, `status`, `approved`, `depends_on`, `tools`), et mål og en Definition of Done.

### Front
De nodene som ikke er ferdige, men der alle forutsetningene er ferdige.

### Eligible
En node med `status` ulik `done`, der alle nodene i `depends_on` har `status: done`. Den er synlig for mennesket slik at den kan godkjennes.

### Executable
En node som er Eligible, har `approved: true` og ikke har `status: paused`. Bare da får en agent arbeide på den.
<!-- /fom:profil -->

## Unngå (_Avoid_)

| Unngå | Bruk i stedet | Hvorfor |
| :--- | :--- | :--- |
| {{term}} | {{begrep}} | {{grunn}} |
