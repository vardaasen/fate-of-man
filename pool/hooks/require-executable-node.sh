#!/usr/bin/env bash
# PreToolUse-hook (Edit|Write|MultiEdit|NotebookEdit), kontroll-lag L2/L3.
# Tillater skriving i repoet bare når minst én node i plan/ er Executable.
# Unntak: plan/*.md slippes alltid gjennom – den skrivingen vernes av
# protect-approved.sh (ellers kunne agenten aldri skrive en plan for godkjenning).
# Filer utenfor repoet vurderes ikke.
set -Eeuo pipefail
HOOK_NAME=require-executable-node
trap '[ "$BASH_SUBSHELL" = 0 ] && echo "BLOKKERT ($HOOK_NAME): intern feil (linje $LINENO) – feiler lukket" >&2; exit 2' ERR
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"

fom_read_input
fom_resolve_target
[ "$INSIDE" = 1 ] || exit 0
if fom_is_plan_file; then exit 0; fi

[ -d "$ROOT/plan" ] || fom_fail "plan/ mangler i repoet – ingen node kan være Executable"
if ! ids=$("$HERE/lib/executable.sh" "$ROOT/plan"); then
  fom_fail "kunne ikke tolke plan/ (se melding over)"
fi
[ -n "$ids" ] || fom_fail "ingen Executable node i plan/. Skriv en plan i plan/ og be mennesket sette approved: true før du endrer $REL."
exit 0
