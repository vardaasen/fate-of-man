# Issues og ADR: hva som gjør dem lesbare etter at konteksten er borte (2026-12-21)

Dette er kildemateriale, ikke regler. Ingenting her gjelder før fate-eier har avgjort det. Forslagene i del 4 og 5 blir regler først når de er skrevet inn i `docs/arbeidsmaate.md` eller i en ADR.

## 1. Spørsmålet

Issues i dette repoet er skrevet midt i et arbeid, ofte av en agent som hadde hele samtalen foran seg. Når de leses senere, er målingene og stiene konkrete, men det er uklart hva som skal avgjøres. #49 er eksempelet. Den måler `Arguments.parse` og `run`, og den lister to forslag. Spørsmålet som faktisk skal avgjøres, står ikke i den: *Skal fate ta inn sin første eksterne avhengighet for å få hjelpetekst og parser fra samme definisjon?*

Det samme gjelder ADR-ene. En ADR er et tidsskille: slik så vi det da, med det vi visste da. I `docs/decisions.md` har ingen ADR en statuslinje, og ingen er merket som erstattet. ADR-006 er endret i seks commits etter at den ble skrevet (`git log -- docs/decisions.md`). Det var riktig mens noden pågikk. Men en leser kan ikke se hvilken versjon som var beslutningen, eller om den fortsatt gjelder fullt ut.

Rollene står allerede i `docs/arbeidsmaate.md`: issues er en innboks for problemer og ideer, og det som skal gjøres, blir en node. Denne filen handler om hvordan innboksen og beslutningsloggen skrives, så de kan leses av en som ikke var der. I en agentisk arbeidsflyt er leseren ofte en agent som starter uten kontekst hver gang.

## 2. Kildene

Bare kilder som er lest i dag står under «Kontrollert». Sitatene er ordrett fra kilden.

### Kontrollert

**Peter Naur, «Programming as Theory Building» (1985).** Lest i utdraget i Alistair Cockburn, *Agile Software Development*, tillegget «Naur, Ehn, Musashi», s. 393 og videre (PDF på gwern.net/doc/cs/algorithm/1985-naur.pdf; boka finnes i O'Reilly-biblioteket). Cockburn skriver at essayet ble trykt på nytt i Naurs *Computing: A Human Activity* (1992).
- Naurs påstand er at det programmererne bygger, er en teori om hvordan programmet henger sammen med verden, og at den teorien går foran programteksten og dokumentasjonen: «the theory built by the programmers has primacy over such other products as program texts, user documentation, and additional documentation».
- Et program «dør» når teamet som har teorien, går i oppløsning: «The death of a program happens when the programmer team possessing its theory is dissolved.»
- Teorien kan ikke gjenopprettes fra dokumentene alene: «program revival, that is reestablishing the theory of a program merely from the documentation, is strictly impossible.»
- **For oss:** Dette er tåken. En issue skrevet midt i en samtale er en bit av teorien som var i samtalen. Uten samtalen er den en bit uten resten. En agent som leser issuen, har aldri hatt teorien. Vi kan ikke skrive teorien ned (Naur sier det er umulig), men vi kan kreve at hver issue og ADR sier det som *kan* skrives ned: hva som er observert, hva som skal avgjøres og når den er ferdig.

**Simon Tatham, «How to Report Bugs Effectively» (1999).** chiark.greenend.org.uk/~sgtatham/bugs.html
- Skill fakta fra tolkning: «try to make very clear what are actual facts ("I was at the computer and this happened") and what are speculations». Og: «Leave out speculations if you want to, but don't leave out facts.»
- Skriv for en leser som ikke kan spørre: «If you say too little, they have to come back and ask more questions.»
- Både det man så og det man ventet: «State what you saw, and also state what you expected to see.»

**Bettenburg, Just, Schröter, Weiss, Premraj og Zimmermann, «What Makes a Good Bug Report?» (FSE 2008, s. 308–318, doi 10.1145/1453101.1453146).** Lest i PDF-en på web.eecs.umich.edu/~xwangsd/courses/w23/readings/bugreport.pdf (konferanseversjonen).
- En spørreundersøkelse blant utviklere og brukere av Apache, Eclipse og Mozilla, med 466 svar. Den fant «an information mismatch between what developers need and what users supply».
- «Most developers consider steps to reproduce, stack traces, and test cases as helpful, which are at the same time most difficult to provide for users.»
- **For oss:** Det som er lettest for den som skriver, er ikke det leseren trenger. Agenten som skriver en issue, har konteksten og ser ikke at den mangler i teksten.

**Joel Spolsky, «Painless Bug Tracking» (2000).** joelonsoftware.com/2000/11/08/painless-bug-tracking/
- «Every good bug report needs exactly three things»: stegene for å gjenskape feilen, det man ventet å se, og det man så i stedet.
- Hans regel om «exactly one person» gjelder hvem en feil er tildelt, ikke én feil per rapport.

**Mozilla, «Bug Writing Guidelines».** bugzilla.mozilla.org/page.cgi?id=bug-writing.html
- Ett problem per rapport: «If you have multiple issues, please file separate bug reports.»
- Tittelen beskriver problemet: «It should explain the problem, not your suggested solution.» Under 60 tegn, omtrent 10 ord.
- «Clearly separate facts (observations) from speculations.»

**Michael Nygard, «Documenting Architecture Decisions» (2011).** cognitect.com/blog/2011/11/15/documenting-architecture-decisions
- Fem deler: tittel, kontekst, beslutning, status og konsekvenser.
- Status er «proposed» eller «accepted», og senere eventuelt «deprecated» eller «superseded» med en henvisning til den som erstatter den.
- En ADR redigeres ikke når synet endrer seg: «If a decision is reversed, we will keep the old one around, but mark it as superseded.»
- «ADRs will be numbered sequentially and monotonically. Numbers will not be reused.»
- Konteksten er nøytral: «The language in this section is value-neutral. It is simply describing facts.»

**MADR 4.0.0 (2024).** adr.github.io/madr/
- Delene: «Context and Problem Statement», «Decision Drivers», «Considered Options», «Decision Outcome» (med «Consequences» og «Confirmation»), «Pros and Cons of the Options» og «More Information».
- Status er et valgfritt felt i frontmatter, med verdier som `proposed`, `rejected`, `accepted`, `deprecated` og `superseded by ADR-0123`.
- **For oss:** «Confirmation» svarer på hvordan man kan sjekke at beslutningen følges. Det er det fate kan gjøre maskinelt.

**Olaf Zimmermann, Y-statements (SATURN 2012).** ozimmer.ch/practices/2020/04/27/ArchitectureDecisionMaking.html og socadk.github.io/design-practice-repository/artifact-templates/DPR-ArchitecturalDecisionRecordYForm
- Én setning i seks deler: «In the context of…», «facing…», «we decided for…», «and neglected…», «to achieve…», «accepting that…». Et ekstra ledd som starter med «because» kan gi mer begrunnelse.
- Zimmermann advarer mot å dokumentere alt: «an AD log with more than 100 entries will probably put you readers (and you) to sleep.»
- **For oss:** Formen fungerer også for et spørsmål som ikke er avgjort ennå. Da står «we decided for» åpen, og resten av setningen sier hva valget handler om.

**Ryan Singer, *Shape Up* (Basecamp, 2019).** basecamp.com/shapeup
- Kapittel 6, «Write the Pitch»: fem deler, Problem, Appetite, Solution, Rabbit Holes og No Gos. «The best problem definition consists of a single specific story that shows why the status quo doesn't work.»
- Kapittel 7, «Bets, Not Backlogs»: «Backlogs are a big weight we don't need to carry.» Og: «Really important ideas will come back to you.»
- **For oss:** «Appetite» er hvor mye problemet er verdt, satt før løsningen. Det svarer til «Avgrensning» i issuene våre. Kapittel 7 støtter at issues er en innboks og ikke en liste som styrer arbeidet.

**PEP 12 (Python) og RFC-malen i Rust.** peps.python.org/pep-0012/ og github.com/rust-lang/rfcs/blob/master/0000-template.md
- PEP 12 har blant annet «Motivation», «Rationale», «Rejected Ideas» og «Open Issues». «Rejected Ideas» er «Why certain ideas that were brought while discussing this PEP were not ultimately pursued.»
- Rust har blant annet «Motivation», «Drawbacks», «Rationale and alternatives», «Prior art» og «Unresolved questions».
- **For oss:** Begge skiller det som er avgjort, fra det som står åpent, og tar vare på alternativene som ble forkastet. Uten «forkastet» kommer de samme forslagene tilbake.

### Gjengitt av O'Reilly-assistenten

Fate-eier hadde bøkene åpne i O'Reilly-biblioteket og spurte assistenten der (2026-12-21). Sitatene under er slik assistenten gjengav dem, med kapittel og seksjon, men uten sidetall. De er ikke lest ordrett av kontrolløren. Naurs sitater i samme runde stemte ordrett med PDF-en over, og det styrker de andre, men beviser dem ikke. Før noe herfra blir en regel, bør sitatet slås opp i boka.

**Mark Richards og Neal Ford, *Fundamentals of Software Architecture*.** 1. utgave kapittel 19 «Architecture Decisions», 2. utgave (2025) kapittel 21 «Architectural Decisions». Svarene var like for begge utgavene på punktene under.
- Nygards fem deler, pluss to som forfatterne anbefaler: **Compliance** og **Notes**. Om Compliance: «It forces the architect to think about how the architecture decision will be measured and governed», og kontrollen kan være manuell eller automatisert med en «fitness function».
- Tre statuser: Proposed, Accepted og Superseded. «Superseded status always assumes the prior ADR status was accepted; a proposed ADR would never be superseded by another ADR, but rather continued to be modified until accepted.»
- En ekstra status, Request for Comments, med en frist, for å unngå «Analysis Paralysis».
- Tre antimønstre. **Groundhog Day**: «people don't know why a decision was made, so it keeps getting discussed over and over». **Email-Driven Architecture**: en beslutning i e-post gir «multiple systems of record». Botemiddelet er én kilde og en lenke til den.
- 2. utgave om eksisterende systemer: skriv ADR-er i ettertid for de viktigste beslutningene, og spør om de fortsatt er riktige.

**Andrew Harmel-Law, *Facilitating Software Architecture*, kapittel 6 «Architectural Decision Records».** Seksjonene «The ADR Lifecycle», «Nonstandard ADR Statuses», «Managing ADRs», «ADRs in Work-Ticketing Systems», «Curating ADRs» og «Conclusion» med fotnotene er lest ordrett i skjermbilder fra fate-eier (2026-12-21). Punktene merket *(assistenten)* er ikke sett i boka.
- Fire standardstatuser: Draft, Proposed, Accepted og Superseded. «Remember, ADRs are immutable. Once decided, they exist in the historical record of your architecture.» En senere beslutning tas «on top of the previous one», og den gamle får Superseded, «ideally linked explicitly to the new ADR».
- Draft er ikke med hos Nygard, «most likely because he conceived of ADRs as records, entirely post-decision» (fotnote 9).
- Boka bruker to ord for samme status. Livsløpet sier «Accepted». Avsnittet om filer i kildekontroll sier: «pull requests can be used during the "Draft" and "Proposed" stages, with a merge resulting in a move to "Adopted."»
- To statuser som ikke er standard. **Expired:** en beslutning med frist, som skal tas opp igjen. **Retired:** «things just come to the end of their natural life and there is no replacement».
- Mot en egen status for avvist: «"Rejected" puts the wrong spin on matters. What you really have in these circumstances is a decision to do nothing and stick with the status quo.» Den får Accepted, med valget «keep going as we are».
- ADR-er i et saksystem gir tre fordeler: status, id, forfatter og dato blir felt med typer, varsler kan styres av at statusen endres, og ADR-ene kan søkes fram. «Start simple», og bytt verktøy når det trengs.
- Samlet forteller ADR-ene historien om arkitekturen. Kuratering: en endringslogg med alle ADR-er som ikke er utkast, nyeste først, unike id-er og «titles that make the decisions clear». De viktigste er de ved et veiskille, og de trenger ikke være veien som ble valgt: en retning som ble vurdert nøye og forkastet, er like viktig.
- «Back up your ADRs because you don't want to lose them.»
- *(assistenten)* Alternativer: minst to, helst tre til fem, og «having only one option is a bad smell». Konsekvensene skrives som «Selected because…», «Selected despite…», «Rejected because…» og «Rejected despite…».

**Michael Keeling, *Design It!*, kapittel 5, «Capture Quality Attributes as Scenarios».**
- «Two people who read the same quality attribute scenario should come away with the same understanding.»
- Et scenario har seks deler: Stimulus, Source, Artifact, Response, Response Measure og Environment. De fire første pluss målet er ofte nok.
- **For oss:** «Response Measure» er det samme som «ferdig når» i del 4. Det er målet som gjør at to lesere forstår det samme.

### Ikke kontrollert

- **Kepner-Tregoe, *The New Rational Manager*, kapittel 2 «Problem Analysis»** (spesifisering med «er / er ikke»). Lenken til kapittelet på kepner-tregoe.com ga forsiden og ikke PDF-en. Brukes ikke.

## 3. Hva kildene er enige om

1. **Skill observasjon fra tolkning** (Tatham, Mozilla, Nygard om konteksten).
2. **Si både det som skjer og det som burde skjedd** (Tatham, Spolsky, Mozilla).
3. **Ett problem per issue, og tittelen beskriver problemet, ikke løsningen** (Mozilla, Shape Up).
4. **Skriv for en leser som ikke kan spørre deg** (Tatham, Bettenburg, Naur).
5. **Skill det som er avgjort fra det som står åpent, og ta vare på det som ble forkastet** (PEP, Rust RFC, MADR, Y-statements).
6. **En beslutning redigeres ikke når synet endrer seg. Den erstattes, og den gamle beholdes og merkes** (Nygard, MADR, Richards og Ford, Harmel-Law).
7. **Et forslag kan endres fritt til det er vedtatt. Etter det erstattes det** (Richards og Ford, Harmel-Law).
8. **Si hvordan man ser at beslutningen følges** (MADR «Confirmation», Richards og Ford «Compliance»).
9. **En beslutning uten begrunnelse kommer tilbake** (Richards og Ford «Groundhog Day», PEP «Rejected Ideas», Harmel-Law «Rejected because…»).

## 4. Forslag: regler for issues

En issue skal kunne leses av en som ikke var der da den ble skrevet.

1. **Tittelen sier hva som er galt, ikke løsningen.** Eksempel: «fate: hjelpeteksten og parseren må holdes like for hånd», ikke «Ta inn Swift Argument Parser».
2. **Observert:** fil og linje, commit og dato. Hver måling har kilde og den commiten den er tatt på. Det som er tolkning, står for seg.
3. **Hvem det rammer, og hvordan:** fate-eier, en agent, CI eller brukeren, og hva som skjer med dem. Er det ufarlig, står det.
4. **Hvorfor nå, eller hva som skal utløse arbeidet:** for eksempel en ny kommando eller en bestemt node. Uten utløser står det at det ikke haster.
5. **Spørsmålet som skal avgjøres:** én setning som ender med spørsmålstegn, med alternativene og hva hvert koster. Er ingenting å avgjøre, står det.
6. **Ferdig når:** et kriterium som kan sjekkes. Eksempel: «`fate help` og parseren leser samme definisjon».
7. **Ingen lokale ord uten forklaring.** Snitt, node, kontroll-lag og liknende lenker til `docs/begreper.md` eller til noden. Ikke vis til «det vi snakket om».

Punkt 2 og 3 dekkes delvis av mønsteret «Hva skjer / Forslag / Avgrensning» som issuene allerede bruker. Det som mangler mest, er punkt 5 og 6.

**Eksempel, #49 skrevet om etter punkt 5:** «Skal fate dele `parse` og `run` per kommando i egen kode (ingen avhengighet), eller ta inn Swift Argument Parser (hjelpetekst fra samme definisjon, men repoets første eksterne avhengighet)?»

## 5. Forslag: ADR-ene

1. **Status på hver ADR:** `foreslått`, `gjeldende`, `erstattet av ADR-nnn` eller `forlatt` (uten erstatter, som Harmel-Laws Retired). Fra Nygard, MADR, Richards og Ford og Harmel-Law. Ingen status for «avvist». Å la være er også en beslutning (Harmel-Law). Ett ord per status, ikke to slik Harmel-Law har Accepted og Adopted. Ordene må føres inn i `docs/begreper.md` før de brukes.
2. **To slags rettelser:**
   - En *faktafeil* (feil sti, feil påstand om koden slik den var da) rettes i ADR-en, med en linje som sier hva som ble rettet og når.
   - Et *syn som er endret*, rettes ikke. Det skrives en ny ADR, og den gamle får `erstattet av`.

   Det svarer på at det ikke skal være feil i en ADR. En ADR kan være utdatert, men den skal være riktig om det den sa da.
3. **Endringer mens noden pågår:** en ADR er `foreslått` til noden som innfører den, er merget, og kan endres fritt til da. Etter det gjelder punkt 2. Det er samme regel som hos Richards og Ford og Harmel-Law, der en pull request bærer forslaget og merge vedtar det. Hos oss er det `fate merge`. Slik ADR-006 ble endret i FOM-13 snitt 2 og 3, er det riktig, men det bør synes på statusen.
4. **Én setning først:** en Y-setning øverst i hver ADR, før kontekst og beslutning. Den gir et kort svar på hva som ble valgt, fremfor hva, og hva det koster.
5. **Alternativene og hvorfor de ble forkastet:** minst to alternativer, med «valgt fordi», «valgt til tross for», «forkastet fordi» og «forkastet til tross for» (Harmel-Law). Det hindrer at det samme forslaget kommer tilbake (Groundhog Day).
6. **Kontroll:** hver ADR sier hvordan det kan sees at den følges, og hvor hardt: `hard_port`, `myk_regel` eller `mangler`. Det er Compliance hos Richards og Ford og Confirmation i MADR, og det er det samme spørsmålet som #26 stiller for reglene.

## 6. Hvor fate kan hjelpe

Det fate gjør med `plan/` i dag, kan gjøres for ADR-ene. Dette er en idé til en node, ikke en del av noen node ennå.

Harmel-Law foretrekker et saksystem fordi status, id, forfatter og dato da blir felt med typer, som kan søkes fram og varsles på. Plan-nodene har allerede det samme i frontmatter, kontrollert av `fate check plan`, og uten et saksystem. Får ADR-ene frontmatter med id, status, dato og `erstattet av`, får de de samme fordelene i git. Endringsloggen han beskriver, blir en liste fate lager, og ikke en side noen må holde ved like.
- Kontrollere at stier, node-id-er, issue-numre og ADR-numre som en ADR viser til, finnes.
- Kontrollere at en ADR med `erstattet av ADR-nnn` viser til en ADR som finnes, og at den nye viser tilbake.
- Vise hvilke ADR-er en node eller en fil berører, i `fate` og i FateMonitor.
- Kjøre kontrollen som en ADR oppgir i del 5 punkt 6, der den er en `hard_port`. Det er det Richards og Ford kaller en «fitness function».
- Gå gjennom ADR-001 til ADR-006 én gang og spørre om de fortsatt gjelder, slik Richards og Ford anbefaler for eksisterende systemer. Det gir statusene en start.
- For issues: en mal i `.github/ISSUE_TEMPLATE/` med punktene i del 4. En mal er en `myk_regel`, ikke en `hard_port`.

Alt dette er filer og en kommando, så det virker like godt uten agenter.

## 7. Spørsmål til fate-eier

1. Skal reglene i del 4 inn i `docs/arbeidsmaate.md`, og i så fall nå eller i FOM-30 snitt 9?
2. Skal ADR-ene få status (del 5), og skal det skrives i en ny ADR?
3. Skal kontrollen av ADR-ene (del 6) bli en node?
4. Skal de åpne issuene skrives om etter reglene, eller bare nye issues og de som tas opp?
