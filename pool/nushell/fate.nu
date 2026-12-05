# Nushell-kommandoer over `fate … --json` (konvolutt `fate/v1`).
#
#   use fate.nu *
#   fate-front | where approved == false
#
# Binæren er `$env.FATE_BIN` når den er satt, ellers `fate` i PATH.

# Kjører `fate <args> --json` og gir konvolutten som record. Exit 1 (regelbrudd) gir fortsatt
# data; exit 2 (bruks- eller lesefeil) blir en Nushell-feil med meldingen fra stderr.
def fate-json [...args: string]: nothing -> record {
    let bin = ($env.FATE_BIN? | default "fate")
    let result = (^$bin ...$args --json | complete)
    if $result.exit_code == 2 or ($result.stdout | is-empty) {
        error make { msg: $"fate ($args | str join ' '): ($result.stderr | str trim)" }
    }
    $result.stdout | from json
}

# Front og Hasse krever en gyldig graf. Ellers er dataene tomme, så regelbruddene blir en feil.
def require-graph [envelope: record]: nothing -> record {
    if not $envelope.ok {
        let rules = ($envelope.diagnostics | each {|d| $"($d.rule): ($d.message)" } | str join "\n")
        error make { msg: $"Planen bryter reglene:\n($rules)" }
    }
    $envelope.data
}

# Nodene på fronten: Executable, eller alle Eligible med --all.
export def fate-front [
    plan: path = "plan"  # plan-katalogen
    --all (-a)           # alle Eligible, ikke bare Executable
]: nothing -> table {
    let data = (require-graph (fate-json front $plan))
    $data | get (if $all { "eligible" } else { "executable" })
        | select id title status approved depends_on file
}

# De fem kontroll-lagene med håndheving og antall bevis og funn.
export def fate-scan [
    repo: path = "."  # repoet som skannes
]: nothing -> table {
    (fate-json scan $repo).data.layers | each {|l|
        { layer: $l.layer, enforcement: $l.enforcement, evidence: ($l.evidence | length), findings: ($l.findings | length) }
    }
}

# Harnessene med håndheving per kontroll-lag som egne kolonner (L2, L3, …). Et lag som ikke
# gjelder for harnessen (for eksempel L2 for git-gulvet), er `null`.
export def fate-harnesses [
    repo: path = "."  # repoet som skannes
]: nothing -> table {
    let harnesses = (fate-json scan $repo).data.harnesses
    let columns = ($harnesses | get layers | flatten | get layer | uniq | sort)
    $harnesses | each {|h|
        let base = { harness: $h.harness, wired: $h.wired, findings: ($h.findings | length) }
        let empty = ($columns | reduce --fold $base {|layer, acc| $acc | insert $layer null })
        $h.layers | reduce --fold $empty {|it, acc| $acc | update $it.layer $it.enforcement }
    }
}

# Hasse-kantene (fra avhengighet til avhengig node).
export def fate-hasse [
    plan: path = "plan"  # plan-katalogen
]: nothing -> table {
    (require-graph (fate-json hasse $plan)).edges
}

# Bruk av _Avoid_-termer fra begreper.md.
export def fate-avoid [
    repo: path = "."  # repoet som skannes
]: nothing -> table {
    (fate-json scan $repo).data.avoid_terms
}
