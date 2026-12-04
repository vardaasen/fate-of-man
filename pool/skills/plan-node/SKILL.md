---
name: plan-node
description: Opprett eller oppdater en node i plan/ fra malen og legg frem en kort plan for menneske-godkjenning. Bruk når intensjonen er avklart og arbeidet skal inn i avhengighetsgrafen. Utfører aldri arbeidet selv.
metadata:
  control-layer: "L3"
---

# Planlegg en node (kontroll-lag L3)

Denne skillen skriver bare i `plan/`. Den gir aldri agenten lov til å utføre arbeid.

## Fremgangsmåte
1. **Les `plan/`** og finn hvilke noder som er Eligible og hvilke som er Executable (se `docs/begreper.md`).
2. **Ny node:** Kopier `plan/`-malen (en eksisterende node, eller malen fra poolen) til `plan/<nummer>-<kortnavn>.md`.
   - Nummeret i filnavnet er likt tallet i `id`.
   - `status: backlog` og `approved: false`.
   - `depends_on` lister nodens sanne, direkte avhengigheter, også dem som i tillegg følger indirekte.
   - `tools` lister bare kapabilitetene noden trenger (`read`, `edit`, `bash`, `web`).
3. **Mål og Definition of Done:** Hvert DoD-punkt er etterprøvbart, med en test, kommando eller fil som bevis.
4. **Kort plan:** Beskriv ett vertikalt snitt med hva som legges til, hva som fjernes, hvilke filer som berøres og hvordan det verifiseres.
5. **STOPP.** Be mennesket se gjennom planen og eventuelt sette `approved: true`.

## Regler
- Du endrer aldri `approved`. Hooken `protect-approved.sh` blokkerer det der den er installert.
- Du setter aldri `status: active` på en node som ikke er Executable.
- Du starter ikke arbeidet. Utførelsen gjøres med skillen `execute-node`, og bare mennesket kan starte den.
