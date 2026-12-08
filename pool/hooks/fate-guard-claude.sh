#!/bin/sh
# PreToolUse- og PostToolUse-hook for Claude Code (FOM-08/FOM-12): tynn fail-closed adapter til `fate guard`. Ingen regellogikk her.
# Exit 0 = tillat, 2 = blokker. Mangler fate, eller krasjer den, blir det 2 (ikke exec: krasj ville ellers sluppet gjennom).
F=${FATE_BIN:-fate}
command -v "$F" >/dev/null 2>&1 || { echo "BLOKKERT (fate guard): $F finnes ikke – feiler lukket" >&2; exit 2; }
"$F" guard --harness claude; rc=$?
[ "$rc" -eq 0 ] || [ "$rc" -eq 2 ] || { echo "BLOKKERT (fate guard): avsluttet med $rc – feiler lukket" >&2; exit 2; }
exit "$rc"
