---
name: install-guards
description: Koble de fail-closed hookene i .claude/hooks/ (kopiert med en fate-of-man-profil) til .claude/settings.json og verifiser dem. Startes bare av mennesket, fordi den endrer harness-oppsettet.
disable-model-invocation: true
metadata:
  control-layer: "L4"
---

# Installer hooks (kontroll-lag L4)

Hookene er harde porter i Claude Code: exit 2 blokkerer verktøykallet. Denne skillen endrer harness-oppsettet og kan derfor bare startes av mennesket.

## Fremgangsmåte
1. **Sjekk forutsetningene:** Repoet er et git-repo, og `jq` og `bash` finnes. Mangler noe, stopper du og sier hva som mangler. Hookene ville uansett blokkert alt.
2. **Sjekk skriptene:** De skal ligge i `.claude/hooks/` med `lib/`, kopiert med profilen. Gjør dem kjørbare (`chmod +x`). Mangler noen av dem, stopper du.
3. **Flett inn `PreToolUse`-oppsettet** fra `.claude/hooks/settings.example.json` i `.claude/settings.json`.
   - Eksisterende innstillinger beholdes.
   - Finnes det allerede en hook med samme matcher, viser du konflikten og spør i stedet for å overskrive.
4. **Advar før aktivering:** Har profilen `require-executable-node.sh` og ingen node i `plan/` er Executable, vil all skriving utenfor `plan/` bli blokkert. Si det, og la mennesket bekrefte.
5. **Verifiser** hver hook med et testkall (JSON på stdin) som skal gi exit 0, og et som skal gi exit 2. Vis resultatet.

## Grenser (si dem høyt)
- `Bash` er ikke dekket, så kommandoer som `sed -i` kan omgå hookene.
- `require-executable-node.sh` sjekker at *en eller annen* node er Executable, ikke at endringen hører til den.
- Andre harnesser enn Claude Code er ikke verifisert.
