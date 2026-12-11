# Begreper — {{PROSJEKT}}

Dette er den eneste kilden til definisjoner av begrepene i dette repoet. Andre dokumenter lenker hit i stedet for å gjenta dem.

## Domenebegreper
<!-- Ett begrep per ###-overskrift, med én til tre setningers definisjon. -->

<!-- fom:profil solo-ux fler-agent -->
## Plan-begreper
Begrepene under kommer fra fate-verktøyet. Identifikatorer fra `fate` skrives som kode. Ord som `fate` gir en egen betydning, har prefikset `fate-`.

### `node`
En arbeidspakke i `plan/`: én Markdown-fil med YAML-frontmatter (`id`, `title`, `level`, `status`, `approved`, `depends_on`, `tools`), et mål og en Definition of Done.

### fate-front
Nodene som ikke er `done`, men der alle nodene i `depends_on` er `done`, altså de som er `eligible`. `fate front` viser fate-fronten i to deler: nodene som er `executable`, og resten av dem som er `eligible`.

### `eligible`
En `node` med `status` ulik `done`, der alle nodene i `depends_on` har `status: done`. Den er synlig for mennesket slik at den kan godkjennes.

### `executable`
En `node` som er `eligible`, har `approved: true` og ikke har `status: paused`. Bare da får en agent arbeide på den.

### `approved`
Feltet som sier at mennesket har gitt en agent lov til å arbeide på en `node`. Bare mennesket setter `approved: true`.
<!-- /fom:profil -->

## Unngå (_Avoid_)

| Unngå | Bruk i stedet | Hvorfor |
| :--- | :--- | :--- |
| {{term}} | {{begrep}} | {{grunn}} |
