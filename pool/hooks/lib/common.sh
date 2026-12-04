# shellcheck shell=bash
# Felles hjelpefunksjoner for hookene i pool/hooks/. Sources av hver hook
# etter at den har satt `set -Eeuo pipefail` og en ERR-trap som gir exit 2.
#
# Semantikk (Claude Code PreToolUse): exit 0 = tillat, exit 2 = blokker
# (stderr går til modellen). Alle andre feil skal ende som exit 2.

fom_fail() {
  echo "BLOKKERT (${HOOK_NAME:-hook}): $*" >&2
  exit 2
}

# Leser hook-JSON fra stdin og setter TOOL_NAME, HOOK_CWD og FILE_PATH.
fom_read_input() {
  command -v jq >/dev/null 2>&1 || fom_fail "jq mangler i PATH – feiler lukket"
  command -v git >/dev/null 2>&1 || fom_fail "git mangler i PATH – feiler lukket"
  HOOK_INPUT=$(cat)
  printf '%s' "$HOOK_INPUT" | jq -e 'type == "object"' >/dev/null 2>&1 \
    || fom_fail "ugyldig JSON på stdin – feiler lukket"
  TOOL_NAME=$(jq -r '.tool_name // ""' <<<"$HOOK_INPUT")
  HOOK_CWD=$(jq -r '.cwd // ""' <<<"$HOOK_INPUT")
  FILE_PATH=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$HOOK_INPUT")
  [ -n "$FILE_PATH" ] || fom_fail "verktøykallet mangler file_path – feiler lukket"
}

# Henter en strengverdi fra hook-JSON uten å miste avsluttende linjeskift.
fom_json_string() {
  local v
  v=$(jq -r "($1 // \"\") + \"\u0001\"" <<<"$HOOK_INPUT")
  printf '%s' "${v%$'\001'}"
}

# Fysisk, absolutt sti (symlenker løst), også når filen ikke finnes ennå:
# nærmeste eksisterende foreldrekatalog løses med `pwd -P`, resten legges til.
fom_physical() {
  local p=$1 rest=""
  case "$p" in /*) ;; *) fom_fail "intern feil: forventet absolutt sti: $p" ;; esac
  while [ ! -d "$p" ]; do
    rest="/$(basename "$p")$rest"
    p=$(dirname "$p")
  done
  case "$rest" in */..|*/../*|*/.|*/./*) fom_fail "stien inneholder . eller .. – feiler lukket: $1" ;; esac
  p=$(cd "$p" && pwd -P)
  printf '%s%s\n' "${p%/}" "$rest"
}

# Setter ROOT (fysisk repo-rot), TARGET (fysisk filsti), REL (sti relativt
# til ROOT) og INSIDE (1 hvis TARGET ligger i repoet, ellers 0).
fom_resolve_target() {
  local base top
  base=${CLAUDE_PROJECT_DIR:-${HOOK_CWD:-$PWD}}
  top=$(git -C "$base" rev-parse --show-toplevel 2>/dev/null) \
    || fom_fail "fant ikke git-repo fra $base – feiler lukket"
  ROOT=$(fom_physical "$top")
  case "$FILE_PATH" in
    /*) TARGET=$FILE_PATH ;;
    *) TARGET=${HOOK_CWD:-$base}/$FILE_PATH ;;
  esac
  TARGET=$(fom_physical "$TARGET")
  case "$TARGET" in
    "$ROOT"/*) INSIDE=1; REL=${TARGET#"$ROOT"/} ;;
    *) INSIDE=0; REL="" ;;
  esac
}

# Sann hvis REL er en plan-node direkte under plan/.
fom_is_plan_file() {
  case "$REL" in
    plan/*/*) return 1 ;;
    plan/*.md) return 0 ;;
    *) return 1 ;;
  esac
}
