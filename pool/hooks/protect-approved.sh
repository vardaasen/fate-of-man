#!/usr/bin/env bash
# PreToolUse-hook (Edit|Write|MultiEdit), kontroll-lag L2.
# Gjelder bare plan/*.md i repoet. Regner ut filens innhold ETTER endringen og
# blokkerer når:
#   - approved får en annen verdi enn før (bare mennesket endrer approved),
#   - en ny node opprettes med approved: true,
#   - resultatet bryter I1 (status active/done uten approved: true).
set -Eeuo pipefail
HOOK_NAME=protect-approved
trap '[ "$BASH_SUBSHELL" = 0 ] && echo "BLOKKERT ($HOOK_NAME): intern feil (linje $LINENO) – feiler lukket" >&2; exit 2' ERR
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"

fom_read_input
fom_resolve_target
[ "$INSIDE" = 1 ] || exit 0
if ! fom_is_plan_file; then exit 0; fi

# Verdien til et frontmatter-felt i innhold på stdin, uten ledende og
# etterfølgende whitespace ("" hvis feltet eller frontmatter mangler).
field() {
  awk -v key="$1" '
    NR == 1 { if ($0 != "---") exit; fm = 1; next }
    fm && $0 == "---" { exit }
    fm && index($0, key ":") == 1 {
      v = substr($0, length(key) + 2)
      gsub(/^[ \t]+|[ \t\r]+$/, "", v)
      print v; exit
    }
  '
}

existed=0
before=""
if [ -f "$TARGET" ]; then
  existed=1
  before=$(cat "$TARGET"; printf x)
  before=${before%x}
fi

after=$before
case "$TOOL_NAME" in
  Write)
    after=$(fom_json_string '.tool_input.content')
    ;;
  Edit)
    old=$(fom_json_string '.tool_input.old_string')
    new=$(fom_json_string '.tool_input.new_string')
    [ -n "$old" ] || fom_fail "Edit uten old_string – feiler lukket"
    if [ "$(jq -r '.tool_input.replace_all // false' <<<"$HOOK_INPUT")" = true ]; then
      after=${after//"$old"/"$new"}
    else
      after=${after/"$old"/"$new"}
    fi
    ;;
  MultiEdit)
    count=$(jq -r '.tool_input.edits | length' <<<"$HOOK_INPUT")
    i=0
    while [ "$i" -lt "$count" ]; do
      old=$(fom_json_string ".tool_input.edits[$i].old_string")
      new=$(fom_json_string ".tool_input.edits[$i].new_string")
      [ -n "$old" ] || fom_fail "MultiEdit uten old_string – feiler lukket"
      if [ "$(jq -r ".tool_input.edits[$i].replace_all // false" <<<"$HOOK_INPUT")" = true ]; then
        after=${after//"$old"/"$new"}
      else
        after=${after/"$old"/"$new"}
      fi
      i=$((i + 1))
    done
    ;;
  *)
    fom_fail "ukjent verktøy for plan-fil: $TOOL_NAME – feiler lukket"
    ;;
esac

b_ap=$(printf '%s' "$before" | field approved)
a_ap=$(printf '%s' "$after" | field approved)
a_st=$(printf '%s' "$after" | field status)

if [ "$existed" = 1 ] && [ -n "$b_ap" ] && [ "$a_ap" != "$b_ap" ]; then
  fom_fail "$REL: approved kan bare endres av mennesket (${b_ap} → ${a_ap:-<fjernet>})."
fi
# Hvitliste: en ny node (eller en fil uten approved fra før) må ha nøyaktig approved: false.
if [ -z "$b_ap" ] && [ "$a_ap" != false ]; then
  fom_fail "$REL: en ny node må opprettes med approved: false (fikk ${a_ap:-<mangler>}). Mennesket godkjenner."
fi
case "$a_st" in
  active|done)
    [ "$a_ap" = true ] || fom_fail "$REL: status $a_st krever approved: true (I1)."
    ;;
esac
exit 0
