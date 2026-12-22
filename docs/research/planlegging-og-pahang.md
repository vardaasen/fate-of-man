# Planlegging og påheng: hvor innboksen bor, hvor mye som venter, og hvilke verktøy som henger på fate (2026-12-22)

Dette er kildemateriale, ikke regler. Ingenting her gjelder før fate-eier har avgjort det. Filen bygger videre på `docs/research/issues-og-adr.md`.

**Status:** under arbeid. Kildene fylles inn etter hvert som de er lest.

## 1. Spørsmålene

Utgangspunktet er FateMonitor 2026-12-22, master 626d36b.

1. **Hvor skal innboksen bo?** Plan-nodene og dokumentene viser til GitHub-issues med `#nn`. FateMonitor viser dem ikke, `fate` kan ikke kontrollere dem uten nett, og de virker ikke i en klone uten GitHub (jf. #64 og #65). Det er to kilder for det samme: planen i repoet og innboksen på GitHub. Spørsmålet er om innboksen skal ligge utenfor repoet i det hele tatt.
2. **Hvor mye skal få vente?** Front viser ti noder som er Eligible og venter på fate-eier. Det er i tillegg rundt 30 åpne issues og en rekke spørsmål i nodene. Det er tre køer, og ingen av dem har en grense.
3. **Hvilke påheng skal fate ha, og hvordan vises de?** CodeScene måler kodens helse, CI måler verifikasjon, og GitHub holder innboksen. Hvert påheng er en egen dimensjon. Et påheng som ikke er satt opp, gjør sitt eget standardoppsett til en spesifikasjon ingen har valgt (CodeScene i FOM-30 snitt 7). Hvert påheng trenger et oppsett i repoet, en plass i fate der dataene er data og ikke instruks (AGENTS.md:16), og en eier.
4. **Det store bildet.** Snittene og nodene er en måte å bygge på. Gir plan-grafen et bilde av hva fate-of-man skal være, eller bare av rekkefølgen?

## 2. Kildene

Samme regler som i `issues-og-adr.md`: bare det som er lest, står som kontrollert. Svar fra O'Reilly-assistenten merkes slik, og et svar som bygger på andre bøker enn den som er åpen, brukes ikke.

### Lest ordrett

**Jeff Patton, *User Story Mapping* (O'Reilly, 2014), forordene.** Limt inn fra boka av fate-eier.
- Martin Fowler: oppdelingen i små biter har en pris, «it's easy to lose the big picture of what a software system should do. You can end up with a jumble of pieces that don't fit into a coherent whole.» Og: «Story mapping is a technique that provides the big picture that a pile of stories so often misses.» Han skriver også at historier fra starten skulle «spark conversations», og ikke være beskjeder én vei.
- Alan Cooper: «developers are using their construction method as a design tool, but the two are not interchangeable.» Én egenskap om gangen som designmetode gir «a Frankenstein monster of a program».
- Marty Cagan: «Bad teams hold meetings to generate prioritized roadmaps.»
- **For oss:** Snitt og noder er en byggemetode. Spørsmål 4 er om planen også trenger et kart over helheten, og hvor det i så fall skal stå.

**Fra `issues-og-adr.md`:**
- Shape Up, kapittel 7: «Backlogs are a big weight we don't need to carry.» Og: «Really important ideas will come back to you.»
- Richards og Ford, «Email-Driven Architecture» (gjengitt av O'Reilly-assistenten): en beslutning i et annet system enn der den gjelder, gir «multiple systems of record».
- Harmel-Law, kapittel 6 (lest ordrett): ADR-er i et saksystem gir status, id, forfatter og dato som felt med typer. «Start simple», og bytt verktøy når det trengs.

### Gjengitt av O'Reilly-assistenten

Fate-eier spurte assistenten med boka åpen (2026-12-22) og ba om svar bare fra den boka. Sitatene er slik assistenten gjengav dem, med kapittel og seksjon, men uten sidetall.

**Martin Fowler, *Refactoring*, 2. utgave (2018), kapittel 2 «Principles in Refactoring», seksjonen «When Should We Refactor?».**
- Refaktorering er en del av programmeringen: «I don't put time on my plans to do refactoring; most refactoring happens while I'm doing other things.»
- «The Rule of Three» (etter Don Roberts): tredje gang noe likt gjøres, refaktoreres det.
- «Preparatory Refactoring»: «The best time to refactor is just before I need to add a new feature to the code base.»
- Planlagt refaktorering er ikke alltid galt. Har et team forsømt det, trengs det egen tid, og «Sometimes, even with regular refactoring I'll see a problem area grow to the point when it needs some concerted effort to fix. But such planned refactoring episodes should be rare.»
- «Long-Term Refactoring»: også for store omlegginger foretrekker han at alle som går nær koden i «the refactoring zone», flytter den litt i riktig retning, framfor at et team gjør bare det.
- Å skille refaktorering og ny funksjon i egne commits er «not a self-evident principle—it's only worthwhile if it makes life easier».
- **For oss:** FOM-30 er den sjeldne planlagte typen. Koden vokste «regel for regel» mens arbeidet handlet om å få kontrollene riktige, akkurat det Fowler beskriver. Det fate-eier har sagt, «forenkle fortløpende», er Fowlers normaltilstand. Regelen i FOM-30 snitt 9 bør derfor si at refaktorering hører til hvert snitt, og at en node som FOM-30 er unntaket. Hotspotene fra CodeScene kan være Fowlers «refactoring zone»: et område der hvert snitt som går nær, flytter koden litt. Testene som committes før refaktoreringen i FOM-30, er noe annet enn det han advarer mot: de skiller vern fra endring, ikke refaktorering fra funksjon.

**Nicole Forsgren, Jez Humble og Gene Kim, *Accelerate* (2018).**
- Kapittel 2: fire mål for leveranse, «delivery lead time, deployment frequency, time to restore service, and change fail rate». Målene skal gjelde utfall, ikke mengde arbeid. «There is no tradeoff between improving performance and achieving higher levels of stability and quality.»
- Tillegg A: 24 egenskaper i fem grupper. Under Lean-styring (kapittel 7) står blant annet «Change approval processes», «WIP limits» og «Visualizing work». Under produkt og prosess (kapittel 8) står «Working in small batches».
- Kapittel 7 om godkjenning av endringer: «teams that required approval by an external body achieved lower performance». Ekstern godkjenning ga lengre ledetid, sjeldnere leveranser og lengre tid til gjenoppretting, og ingen sammenheng med hvor ofte en endring feilet. Anbefalingen er «a lightweight change approval process based on peer review […] combined with a deployment pipeline to detect and reject bad changes».
- Tillegg A om trunk-basert utvikling: «fewer than three active branches», grener som lever kortere enn omtrent en dag før de merges, og ingen perioder der ingen kan sjekke inn.
- **For oss:**
  - Revisoren er fagfellevurderingen, og `fate gate`, pre-commit og CI er pipelinen som avviser dårlige endringer. Det er formen Accelerate anbefaler.
  - At PR-steget ble droppet (2026-12-15), og at hvert snitt lever på én gren som merges innen omtrent en dag, er trunk-basert utvikling slik boka beskriver den.
  - Fate-eiers `approved` er godkjenning av planen før arbeidet starter, ikke godkjenning av en endring før den går ut. Funnet om ekstern godkjenning gjelder derfor ikke direkte. Men WIP-grenser og å gjøre arbeidet synlig er egenskaper boka måler, og de gjelder de tre køene i spørsmål 2.

**Matthew Skelton og Manuel Pais, *Team Topologies*, 1. utgave (engelsk).** En tysk utgave med arbeidseksempler ga samme innhold som parafrase. Den er ikke brukt.
- Kapittel 3: kognitiv last etter John Sweller, «the total amount of mental effort being used in the working memory», i tre typer. Den indre lasten hører til selve problemet. Den ytre lasten hører til omgivelsene («How do I deploy this component again?»). Den læringsrelaterte lasten er der verdien skapes. Den indre skal ned, den ytre skal bort, ofte ved automatisering, så det blir plass til den læringsrelaterte.
- Hvordan den måles: spør teamet «Do you feel like you're effective and able to respond in a timely fashion to the work you are asked to do?».
- Grenser: «organizations should not allow a software subsystem to grow beyond the cognitive load of the team responsible for the software». Et team med et komplekst domene skal ikke få flere domener, heller ikke et enkelt.
- Kapittel 5, «The Thinnest Viable Platform»: «The simplest platform is purely a list on a wiki page of underlying components or services used by consuming software.» Svaret ble kuttet her.
- **For oss:**
  - Teamet er fate-eier og agentene, og fate-eier bærer den kognitive lasten for hele flyten.
  - Kommandoene som brytes når de limes inn, merge-sekvensen for hånd og det å sende rapporter mellom utfører, revisor og kontrollør er ytre last. FOM-29 skal fjerne den. Det er Team Topologies' grunn til å prioritere den.
  - Fate er plattformen for agentene. Påhengene er tjenester under den. Den tynneste plattformen er en liste over dem: hva de måler, hvor oppsettet ligger og hvem som eier dem. Det er svaret på spørsmål 3 i sin enkleste form.

**Jeff Patton, *User Story Mapping* (2014).**
- Kapittel 5, «Distill Your Map to Make a Backbone»: aktivitetene øverst står i en fortellende rekkefølge, «The row of stickies is the backbone of the map.» Kartet deles ved å lese ryggraden høyt med «…and then they…» mellom hver aktivitet.
- Samme kapittel, «Slice Out Tasks That Help You Reach a Specific Outcome»: en vannrett linje skiller det som trengs for ett utfall fra resten. Aktivitetene blir stående også når det ikke er noe under dem, for å vise hva som ikke nås. «Use slices to identify all the tasks and details relevant to a specific outcome.»
- Helheten: «Seeing the story organized in a narrative flow allows you to more easily see the parts of the story that are missing.»
- Kapittel 16, «Refine, Define, and Build»: et team gikk fra skrevne fortellinger til samtaler rundt visuelle modeller. Før var historiene «little different from the functional specifications except in scale; the lines of communication did not change».
- Assistenten fant ikke uttrykket «walking skeleton» i boka, og ikke teksten i kapittel 2 «Plan to Build Less», bare tittelen. Det er ikke brukt.
- **For oss:**
  - Plan-grafen er ordnet etter avhengighet, altså etter hvordan ting bygges. Et kart etter Patton er ordnet etter hva brukeren gjør, i rekkefølge.
  - For fate-of-man er brukeren fate-eier, og ryggraden finnes allerede, spredt: godkjenne, starte, sende prompt, lese rapport, sende til revisor, merge, krysse av, done. FOM-29 lister mange av de samme handlingene.
  - Et kart med den ryggraden ville vist hvilke handlinger fate dekker og hvilke som fortsatt gjøres for hånd. Det er spørsmål 4, og det er det FateMonitor ikke viser i dag.
  - Snittene i FOM-30 er delt etter funksjon i koden, ikke etter utfall for brukeren. For en refaktorering er det riktig. For noder som skal gi fate-eier en ny handling, er Pattons snitt per utfall den beste modellen.

### Tatt ut

- **David Anderson, *Kanban* (2010).** Han tilpasset Kanban fra Toyota-produksjonssystemet (Taiichi Ohno) til kunnskapsarbeid. Grensene for arbeid som pågår er målt i *Accelerate* og brukes derfra. Ohno nevnes som opphav, men er ikke lest.
- **Donald Reinertsen, *The Principles of Product Development Flow* (2009).** Finnes i O'Reilly-biblioteket bare gjennom bøker som siterer den. Fate-eier valgte å ikke bruke den som kilde. Køene og WIP-grensene dekkes av *Accelerate*, som har målt dem. Reinertsen gikk fra *Managing the Design Factory* (1997) til flyt (2009). En oppsummering uten kilder som fate-eier fant 2026-12-22, sier at han senere har lagt vekt på lukkede økonomiske kontrollsløyfer, og at bransjen bruker ideene hans på KI: når det blir billig å lage kode, flytter køen seg til verifikasjon, integrasjon og beslutninger. Det er ikke brukt som kilde.

## 3. En hypotese vi kan måle selv

Påstanden at køen flytter seg fra å lage kode til å verifisere og beslutte, trenger ingen kilde, fordi vi har dataene. Hver rapport fra utføreren og revisoren har tidsstempel, og git har tidspunktet for hver commit og merge. FOM-30 snitt 8: utføreren arbeidet i omtrent 28 minutter og leverte 15:23. Revisoren svarte 15:37, og runde 2 var levert 15:45. Tiden fra snittet var klart til det ble merget, og tiden Eligible-noder venter på `approved`, er ikke målt.

Det er ledetiden fra *Accelerate*, delt opp per steg i banen. Fate kan regne ut deler av den fra git: første commit på grenen, merge til hovedgrenen, og `approved` og `status` i plan-nodene over tid. Stegene uten spor i git, som prompten, rapporten og dommen, er det #24 handler om. Hvor køen står, avgjør hva det lønner seg å automatisere først.
