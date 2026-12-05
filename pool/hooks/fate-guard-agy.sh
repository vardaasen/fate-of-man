#!/bin/sh
# PreToolUse-hook for agy (FOM-08): tynn fail-closed adapter til `fate guard`. Ingen regellogikk her.
# Svarer alltid med JSON på stdout og exit 0. Tomt svar ville sluppet kallet gjennom i agy, så feil blir deny.
F=${FATE_BIN:-fate}
deny() { printf '{"decision":"deny","reason":"BLOKKERT (fate guard): %s – feiler lukket"}\n' "$1"; exit 0; }
command -v "$F" >/dev/null 2>&1 || deny "fate finnes ikke"
out=$("$F" guard --harness agy) || deny "fate guard avsluttet med feil"
[ -n "$out" ] || deny "fate guard ga tomt svar"
printf '%s\n' "$out"
