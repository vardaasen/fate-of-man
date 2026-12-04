---
name: execute-node
description: Utfør ett vertikalt snitt på en Executable node i plan/. Startes bare av mennesket.
disable-model-invocation: true
metadata:
  control-layer: "L2"
---

# Utfør en node (kontroll-lag L2)

`disable-model-invocation: true` gjør at bare mennesket kan starte denne skillen i Claude Code. Det er overgangen fra plan til skriving.

## Forutsetninger (sjekk før du skriver noe)
1. Noden mennesket peker på er **Executable**: den er Eligible, har `approved: true` og har ikke `status: paused` (se `docs/begreper.md`).
2. Planen for noden er godkjent i samtalen, eller står i nodefilen.

Er én av forutsetningene ikke oppfylt, stopper du og sier hvilken som mangler.

## Fremgangsmåte
1. **Sett `status: active`** på noden. `approved` lar du være.
2. **Gjennomfør ett vertikalt snitt** som følger planen. Utvider du omfanget, stopper du og spør.
3. **Verifiser** hvert punkt i Definition of Done med bevis: kommando, utdata eller filsti. Feilende tester rapporteres som de er.
4. **Kryss av** de DoD-punktene som er bevist.
5. **STOPP** med noden i `active`. Foreslå skillen `verify-node`. Status settes til `done` først når mennesket har godtatt leveransen.
