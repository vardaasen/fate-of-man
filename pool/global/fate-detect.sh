#!/bin/sh
# Global SessionStart-varsler (FOM-06): tynn adapter til `fate detect --harness <navn>`. Ingen regellogikk her.
# Skrivebeskyttet, og feiler ÅPENT og STILLE: dette er en varsler, ikke en port. Mangler fate, eller feiler
# den, skal økten starte som vanlig uten noe varsel. For agy er stille svar `{}` (gyldig JSON).
H=${1:?bruk: fate-detect.sh <claude|copilot|agy>}
F=${FATE_BIN:-fate}
quiet() { [ "$H" = agy ] && printf '{}\n'; exit 0; }
command -v "$F" >/dev/null 2>&1 || quiet
out=$("$F" detect --harness "$H" 2>/dev/null) || quiet
[ -n "$out" ] || quiet
printf '%s\n' "$out"
