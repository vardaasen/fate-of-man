#!/usr/bin/env bash
# Skriver ut id-ene til alle Executable noder i en plan-katalog, én per linje.
#   Bruk: executable.sh <plan-katalog>
# Executable(n) = n.status != done ∧ alle depends_on er done ∧ approved == true ∧ n.status != paused
#
# Tolker bare det smale frontmatter-formatet skjemaet tillater (`nøkkel: verdi`
# per linje, flytlister som ["A", "B"]). Alt annet – ukjente nøkler, dupliserte
# id-er, manglende avhengigheter, filer uten frontmatter – gir exit 2.
# Full validering er FOM-04 (`fate check`), som skal erstatte dette skriptet.
set -Eeuo pipefail
trap '[ "$BASH_SUBSHELL" = 0 ] && echo "executable.sh: intern feil (linje $LINENO) – feiler lukket" >&2; exit 2' ERR

dir=${1:-}
[ -d "$dir" ] || { echo "executable.sh: katalog mangler: $dir" >&2; exit 2; }
shopt -s nullglob
files=("$dir"/*.md)
[ ${#files[@]} -gt 0 ] || { echo "executable.sh: ingen noder i $dir" >&2; exit 2; }

awk -v nfiles="${#files[@]}" '
function badf(f, msg) { printf "executable.sh: %s: %s\n", f, msg > "/dev/stderr"; err = 1; exit 2 }
function bad(msg) { badf(FILENAME, msg) }
function finish() {
  if (cur == "") return
  if (state != 2) badf(cur, "frontmatter er ikke avsluttet med ---")
  if (id == "" || st == "" || ap == "" || !hasdeps) badf(cur, "mangler id, status, approved eller depends_on")
  if (id in status) badf(cur, "duplisert id " id)
  status[id] = st; approved[id] = ap; deps[id] = dp; order[++n] = id
}
FNR == 1 { finish(); cur = FILENAME; state = 0; id = st = ap = dp = ""; hasdeps = 0 }
state == 0 { if ($0 == "---") { state = 1; next } else bad("filen starter ikke med ---") }
state == 1 {
  if ($0 == "---") { state = 2; next }
  if (!match($0, /^[a-z_]+: /)) bad("kan ikke tolke linjen: " $0)
  key = substr($0, 1, RLENGTH - 2); val = substr($0, RLENGTH + 1)
  if (key == "id") {
    if (val !~ /^[A-Z][A-Z0-9]*-[0-9]+$/) bad("ugyldig id: " val); id = val
  } else if (key == "status") {
    if (val !~ /^(backlog|active|paused|done)$/) bad("ugyldig status: " val); st = val
  } else if (key == "approved") {
    if (val !~ /^(true|false)$/) bad("ugyldig approved: " val); ap = val
  } else if (key == "depends_on") {
    if (val == "[]") { dp = "" }
    else if (val ~ /^\["[A-Z][A-Z0-9]*-[0-9]+"(, "[A-Z][A-Z0-9]*-[0-9]+")*\]$/) {
      dp = val; gsub(/[\[\]" ]/, "", dp)
    } else bad("ugyldig depends_on: " val)
    hasdeps = 1
  } else if (key != "title" && key != "level" && key != "tools") {
    bad("ukjent felt: " key)
  }
  next
}
END {
  if (err) exit 2
  finish()
  if (n != nfiles) { print "executable.sh: tom fil eller fil uten innhold i katalogen" > "/dev/stderr"; exit 2 }
  for (i = 1; i <= n; i++) {
    x = order[i]
    if (status[x] == "done") continue
    ok = 1
    if (deps[x] != "") {
      k = split(deps[x], d, ",")
      for (j = 1; j <= k; j++) {
        if (!(d[j] in status)) { printf "executable.sh: %s avhenger av ukjent node %s\n", x, d[j] > "/dev/stderr"; exit 2 }
        if (status[d[j]] != "done") ok = 0
      }
    }
    if (ok && approved[x] == "true" && status[x] != "paused") print x
  }
}
' "${files[@]}" || exit 2  # awk avslutter med 2 ved tolkefeil (meldingen er allerede skrevet)
