# Begreper

Dette er den eneste kilden til definisjoner av begrepene i Fate of Man. Andre dokumenter lenker hit i stedet for å gjenta definisjonene. Felt, typer og formelle predikater (blant annet **Eligible** og **Executable**) defineres derimot i frontmatter-skjemaet ([FOM-02](../plan/02-frontmatter-skjema.md)).

## Graf og plan

### Node
En arbeidspakke i `plan/`: én Markdown-fil med YAML-frontmatter, et mål og en Definition of Done.

### Avhengighet
Node *B* avhenger av node *A* når *B* ikke kan påbegynnes før *A* er ferdig. Hver node deklarerer sine sanne, direkte avhengigheter, også de som i tillegg følger indirekte via andre noder.

### Poset
En delvis ordnet mengde: nodene sammen med den transitive tillukningen av avhengighetene. Den må være asyklisk.

### Hasse-kant
En *dekkende* relasjon: *A* → *B* der det ikke finnes noen node *C* slik at *A* → *C* → *B*. Hasse-diagrammet viser bare disse kantene.

### Transitiv reduksjon
Operasjonen som fjerner alle kanter som følger av andre kanter, slik at bare Hasse-kantene står igjen. Den utføres av motoren, ikke av den som skriver nodene.

### Front
Konseptuelt: de nodene som ikke er ferdige, men der alle forutsetningene er ferdige. Det er altså neste lovlige steg i grafen. Den formelle definisjonen, med skillet mellom Eligible og Executable, står i FOM-02.

### Plannivå
Om en node er **strategisk** (retning, fundament, langsiktig verdi) eller **taktisk** (konkret leveranse). Plannivå er ikke det samme som kontroll-lag.

## Kontrollflyt

### Kontroll-lag
Ett av fem ortogonale kontroll-lag, L1–L5, som regulerer hver sin feilmåte i agentisk koding. De er beskrevet i [`kontrollflyt-5-lag.md`](./kontrollflyt-5-lag.md). Kontroll-lag er ikke det samme som plannivå.

### Myk regel
Kontroll uttrykt som tekst (i `AGENTS.md`, en prompt eller en skill) som agenten må velge å følge. Den er portabel og billig, men svikter under tidspress og i lang kontekst.

### Hard port
Kontroll som håndheves utenfor modellens skjønn, av harnessen, en hook, typesystemet eller en maskinell sjekk. Den holder uavhengig av hva modellen «tror».

### Menneske-godkjenning
En eksplisitt beslutning som bare mennesket kan ta, og som gir en agent lov til å utføre arbeid. Det er ikke en godkjenning når en annen agent sier ja, eller når en observasjon, kritikk eller idé blir tolket som en ordre.

### Agent-gren
En git-gren reservert for agentens commits, slik at hele diffen mot hovedgrenen (`merge-base..agent-gren`) per definisjon er agentens arbeid og kan vurderes etter agent-reglene.

### Grensekontroll
Maskinell kontroll av hele diffen mellom hovedgrenen og en agent-gren før sammenslåing (`base..head`), som avviser regelbrudd før de kommer inn i hovedgrenen i stedet for å rulle tilbake etterpå.

## Kontrakt og pool

### Pekerfil
En tynn inngangsfil for en bestemt harness (for eksempel `CLAUDE.md` eller `.github/copilot-instructions.md`) som bare peker til `AGENTS.md` og ikke har eget regelinnhold.

### Kontraktsdrift
Når to inngangsfiler gir ulike svar på det samme spørsmålet, typisk fordi en pekerfil har duplisert innhold som senere er endret ett sted.

### Pool
Den kuraterte, portable samlingen av skills, maler, profiler og hooks i `pool/`. Den er domenenøytral og uten maskinstier.

### Profil
En ferdig kombinasjon av kontrakt og verktøy fra poolen, tilpasset én arbeidssituasjon (for eksempel *Lett*, *Solo-UX* eller *Fler-agent*).

## Unngå (_Avoid_)
Begrepene under skal ikke brukes i dokumentasjon, plan-noder eller agentsvar. Bruk det foreslåtte begrepet i stedet.

| Unngå | Bruk i stedet | Hvorfor |
| :--- | :--- | :--- |
| «lag» alene | [kontroll-lag](#kontroll-lag) eller [plannivå](#plannivå) | Ordet er tvetydig mellom L1–L5 og strategisk/taktisk |
| «delvis hard», «halvhard», «myk port» | [myk regel](#myk-regel) eller [hard port](#hard-port) | Håndhevingen er enten utenfor modellens skjønn eller ikke. Mellomting skjuler svakheter |
| «sak», «ticket», «oppgave» (om plan-enheter) | [node](#node) | Én enhet, ett navn |
| «godkjent» om ja fra en agent eller om en observasjon | [menneske-godkjenning](#menneske-godkjenning) | Bare mennesket kan godkjenne |
| «front» om alle noder uten innkommende kanter | [front](#front) | Ferdige noder skal ikke regnes med |
