---
name: clarify-intent
description: Avklar intensjon, invarianter og domenebegreper før det lages en plan. Bruk når en forespørsel er uklar, når brukeren deler en idé eller observasjon, eller når samme symptom har vært forsøkt fikset mer enn én gang.
metadata:
  control-layer: "L1"
---

# Avklar intensjon (kontroll-lag L1)

Målet er å finne ut *hva* som skal oppnås og *hva som er forbudt* før noen plan skrives. Du endrer ingen filer i denne skillen.

## Fremgangsmåte
1. **Gjenta intensjonen** med egne ord i én til to setninger. Skill mellom det brukeren sa og det du antar.
2. **Finn invariantene** som berøres, i `AGENTS.md` §3. Si fra med én gang hvis forespørselen bryter en av dem.
3. **Sjekk domenespråket** mot `docs/begreper.md`:
   - Bruk de definerte begrepene.
   - Er et begrep i _Avoid_-tabellen, bruker du begrepet som står i stedet.
   - Mangler et begrep, foreslår du en definisjon. Du skriver den ikke inn.
4. **Falsifiser:** Nevn én konkret observasjon som ville vist at forståelsen din er feil.
5. **Løkkedetektor:** Har samme symptom vært forsøkt fikset før i samtalen, stopper du. Beskriv antatt rotårsak før du foreslår et nytt forsøk.
6. **Spør høyst tre spørsmål.** Hvert spørsmål skal ha et anbefalt svar. Still bare spørsmål der svaret endrer hva som bygges.

## Utdata
- Intensjon (én til to setninger)
- Berørte invarianter
- Begreper (brukt, manglende, _Avoid_-treff)
- Falsifiseringskriterium
- Spørsmål (høyst tre), eller «klar for plan»

Avslutt der. Neste steg er skillen `plan-node`.
