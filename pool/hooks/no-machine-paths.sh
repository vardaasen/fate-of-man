#!/usr/bin/env bash
# PreToolUse-hook (Edit|Write|MultiEdit|NotebookEdit), kontroll-lag L4.
# Håndhever invarianten «ingen maskinstier i versjonskontrollerte filer»:
# blokkerer ny tekst i repoet som inneholder personlige hjemmekatalog-stier.
# Bruk plassholdere som <navn> eller ~ i dokumentasjon.
set -Eeuo pipefail
HOOK_NAME=no-machine-paths
trap '[ "$BASH_SUBSHELL" = 0 ] && echo "BLOKKERT ($HOOK_NAME): intern feil (linje $LINENO) – feiler lukket" >&2; exit 2' ERR
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"

fom_read_input
fom_resolve_target
[ "$INSIDE" = 1 ] || exit 0

# Mønsteret er satt sammen av deler slik at dette skriptet ikke selv inneholder en treffende sti.
u='Us''ers'; h='ho''me'
pattern="/${u}/[A-Za-z0-9._-]+|/${h}/[A-Za-z0-9._-]+|[A-Za-z]:\\\\${u}\\\\[A-Za-z0-9._-]+"

text=$(jq -r '[.tool_input.content?, .tool_input.new_string?, .tool_input.new_source?, (.tool_input.edits[]?.new_string)] | map(select(. != null)) | join("\n")' <<<"$HOOK_INPUT")
if hit=$(printf '%s' "$text" | grep -Eo "$pattern" | head -n 1) && [ -n "$hit" ]; then
  fom_fail "$REL: inneholder maskinsti ($hit). Bruk en plassholder i stedet."
fi
exit 0
