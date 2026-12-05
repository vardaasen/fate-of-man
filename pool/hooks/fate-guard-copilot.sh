#!/bin/sh
# preToolUse-hook for GitHub Copilot CLI (FOM-09): tynn fail-closed adapter til `fate guard`. Ingen regellogikk her.
# Svarer alltid med JSON på stdout og exit 0. Copilot slipper kallet gjennom ved `{}`, tom stdout og ugyldig
# JSON, så alt som ikke er et svar fra `fate guard` blir deny.
F=${FATE_BIN:-fate}
deny() { printf '{"permissionDecision":"deny","permissionDecisionReason":"BLOKKERT (fate guard): %s – feiler lukket"}\n' "$1"; exit 0; }
command -v "$F" >/dev/null 2>&1 || deny "fate finnes ikke"
out=$("$F" guard --harness copilot) || deny "fate guard avsluttet med feil"
case "$out" in
  '{"permissionDecision'*) printf '%s\n' "$out" ;;
  '') deny "fate guard ga tomt svar" ;;
  *) deny "fate guard ga et ukjent svar" ;;
esac
