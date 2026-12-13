/// Utdataformat for kommandoer som har flere.
enum OutputFormat: Equatable {
    case text, json, mermaid
}

/// Filene git-gulvet sjekker.
enum GitMode: String, Equatable {
    case staged, tracked
}

/// Valg for `fate init`.
struct InitOptions: Equatable {
    var profile: String
    var repo: String = "."
    var pool: String?
    var name: String?
    var dryRun = false
    var force = false
    var format: OutputFormat = .text
}

/// En kommando som er tolket fra argv.
enum Command: Equatable {
    case check(path: String, format: OutputFormat)
    case contentCheck(root: String, format: OutputFormat)
    case front(path: String, format: OutputFormat)
    case hasse(path: String, format: OutputFormat)
    case scan(repo: String, format: OutputFormat, pool: String?, profile: String?)
    case guardHook(harness: String, repo: String?)
    case guardGit(mode: GitMode, repo: String?)
    case gate(GateOptions)
    case merge(MergeOptions)
    case initRepo(InitOptions)
    case tui(repo: String, ascii: Bool)
    case detect(dir: String, format: OutputFormat)
    case detectHook(harness: String)
    case help
}

struct UsageError: Error {
    let message: String
}

/// Liten, streng argv-tolker. Ukjente flagg og for mange argumenter er bruksfeil (exit 2).
enum Arguments {
    static let usage = """
    fate — FateCore-verktøy for plan-noder (FOM-04)

    Bruk:
      fate check [plan-katalog|fil] [--json]        F og I1; for en katalog også G1–G5 (standard: plan)
      fate content check [repo] [--json]            Kontrollen av fate-innhold (CL, CD, CF, CE, CG, CT, CP i
                                                    docs/schema/content.md) i et øyeblikksbilde (standard: .)
      fate front [plan-katalog] [--json]            Eligible og Executable
      fate hasse [plan-katalog] [--json|--mermaid]  Hasse-kanter og topologisk rekkefølge
      fate scan [repo] [--json] [--pool <katalog>] [--profile <navn>]
                                                    Skrivebeskyttet skanning av de 5 kontroll-lagene,
                                                    kontraktsdrift, _Avoid_-termer og profil (standard: .)
                                                    Pool: --pool, ellers FATE_POOL, ellers repoets pool/
      fate guard --harness <claude|agy|copilot> [--repo <katalog>]
                                                    PreToolUse-port: leser hook-JSON på stdin og svarer
                                                    i harnessens format (executable-node, protect-approved,
                                                    no-machine-paths). Feiler lukket.
      fate guard --git <staged|tracked> [--repo <katalog>]
                                                    Git-gulv (pre-commit og CI): bare regler som gjelder
                                                    alle (no-machine-paths), aldri approved-vern.
      fate gate <base>..<head>|<gren> --main <ref> [--repo <katalog>] [--json]
                                                    Grensekontroll på en agent-gren eller et commit-spenn:
                                                    linear-history, no-machine-paths, protect-approved og
                                                    statusoverganger per commit; sletting, plan-sjekk og
                                                    executable-node mot snittet av base og --main. Med
                                                    fate-content.json også CB0–CB5 og CL1–CP på head, med
                                                    id-en fra docs/schema/content.md som regel.
      fate merge <gren> [--from <klone|remote>] [--repo <katalog>] [--json]
                                                    Henter eventuelt fra separat klone til
                                                    refs/fate/incoming/<gren>, kjører grensekontrollen og
                                                    fast-forwarder bare sjekket-ut hovedgren når alt er grønt.
      fate init --profile <navn> [--repo <katalog>] [--pool <katalog>] [--name <prosjekt>]
                [--dry-run] [--force] [--json]
                                                    Setter opp et git-repo fra poolens profil (kopieringstabellen
                                                    i PROFILE.md). Eksisterende filer hoppes over (exit 1), aldri
                                                    stille overskrevet; --force overskriver. --dry-run skriver
                                                    ingenting. Pool: --pool, ellers FATE_POOL. Setter lokal
                                                    core.hooksPath for git-gulvet når den ikke er satt.
      fate tui [repo] [--ascii]                     Kompakt, tastaturstyrt visning for en Rex-pane (standard: .)
                                                    1 Front · 2 Graf · 3 Helse · j/k flytt (ruller i Helse)
                                                    a Godkjenn · p Pause · r Gjenoppta (via PlanWriter, med
                                                    stale-vern) · e åpner nodefilen i VISUAL/EDITOR/vi · q avslutt.
                                                    Oppdateres ved filendringer. --ascii: uten Unicode-glyfer
      fate detect [katalog] [--json]                Skrivebeskyttet varsler for øktstart (standard: .). Helt stille
                                                    utenfor git-repoer og i sunne repoer. Én linje når repoet mangler
                                                    AGENTS.md eller har kontraktsdrift. Alltid exit 0 (2 ved bruksfeil)
      fate detect --harness <claude|copilot|agy>    SessionStart-hook: leser hook-JSON på stdin (cwd/workspacePaths)
                                                    og svarer i harnessens format. Se pool/global/
      fate help                                     Denne teksten

    Exit: 0 = sunt, 1 = regelbrudd, 2 = bruks- eller lesefeil.
    For gate og merge er også dette lesefeil: en uleselig fate-content.json på base, en annen
    lesefeil fra git-treet i kontrollen av head, en ny eller endret fil eller en plan-fil med navn
    som ikke er gyldig UTF-8 (i fate-innholdet gir et slikt navn CL1), og et svar fra
    git cat-file --batch eller git ls-tree som ikke har formen gaten venter.
    """

    static func parse(_ args: [String]) throws(UsageError) -> Command {
        guard let sub = args.first else { return .help }
        let rest = Array(args.dropFirst())
        switch sub {
        case "help", "-h", "--help":
            return .help
        case "check":
            let (path, format) = try pathAndFormat(sub, rest, allowed: ["--json"])
            return .check(path: path, format: format)
        case "content":
            guard rest.first == "check" else {
                throw UsageError(message: rest.first.map { "ukjent underkommando `\($0)` for `content`" }
                    ?? "`content` krever en underkommando (check)")
            }
            let args = Array(rest.dropFirst())
            guard args.filter({ $0 == "--json" }).count <= 1 else {
                throw UsageError(message: "--json er gitt flere ganger for `content check`")
            }
            let (path, format) = try pathAndFormat("content check", args, allowed: ["--json"])
            return .contentCheck(root: args.contains(where: { !$0.hasPrefix("-") }) ? path : ".", format: format)
        case "front":
            let (path, format) = try pathAndFormat(sub, rest, allowed: ["--json"])
            return .front(path: path, format: format)
        case "hasse":
            let (path, format) = try pathAndFormat(sub, rest, allowed: ["--json", "--mermaid"])
            return .hasse(path: path, format: format)
        case "scan":
            var rest = rest
            let pool = try value(of: "--pool", in: &rest)
            let profile = try value(of: "--profile", in: &rest)
            let (path, format) = try pathAndFormat(sub, rest, allowed: ["--json"])
            return .scan(repo: rest.contains(where: { !$0.hasPrefix("-") }) ? path : ".",
                         format: format, pool: pool, profile: profile)
        case "guard":
            var rest = rest
            let harness = try value(of: "--harness", in: &rest)
            let git = try value(of: "--git", in: &rest)
            let repo = try value(of: "--repo", in: &rest)
            guard rest.isEmpty else { throw UsageError(message: "ukjent argument `\(rest[0])` for `guard`") }
            switch (harness, git) {
            case (let harness?, nil):
                return .guardHook(harness: harness, repo: repo)
            case (nil, let git?):
                guard let mode = GitMode(rawValue: git) else { throw UsageError(message: "--git tar staged eller tracked") }
                return .guardGit(mode: mode, repo: repo)
            default:
                throw UsageError(message: "`guard` krever enten --harness <navn> eller --git staged|tracked")
            }
        case "gate":
            var rest = rest
            guard let main = try value(of: "--main", in: &rest) else {
                throw UsageError(message: "`gate` krever --main <ref>")
            }
            let repo = try value(of: "--repo", in: &rest)
            var positional: [String] = []
            var jsonCount = 0
            for a in rest {
                if a == "--json" {
                    jsonCount += 1
                } else if a.hasPrefix("-") {
                    throw UsageError(message: "ukjent flagg `\(a)` for `gate`")
                } else {
                    positional.append(a)
                }
            }
            guard jsonCount <= 1 else {
                throw UsageError(message: "--json er gitt flere ganger for `gate`")
            }
            guard positional.count == 1 else {
                throw UsageError(message: "`gate` krever nøyaktig ett mål (<base>..<head> eller <gren>)")
            }
            let rawTarget = positional[0]
            let target: GateTarget
            if rawTarget.contains("...") {
                throw UsageError(message: "`gate` bruker to punktum (<base>..<head>), ikke tre")
            } else if rawTarget.contains("..") {
                let parts = rawTarget.split(separator: "..", omittingEmptySubsequences: false).map(String.init)
                guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
                    throw UsageError(message: "ugyldig commit-spenn `\(rawTarget)` (forventet <base>..<head>)")
                }
                target = .range(base: parts[0], head: parts[1])
            } else {
                target = .branch(name: rawTarget)
            }
            return .gate(GateOptions(target: target, main: main, repo: repo, format: jsonCount == 1 ? .json : .text))
        case "merge":
            var rest = rest
            let from = try value(of: "--from", in: &rest)
            let repo = try value(of: "--repo", in: &rest)
            var positional: [String] = []
            var jsonCount = 0
            for a in rest {
                if a == "--json" {
                    jsonCount += 1
                } else if a.hasPrefix("-") {
                    throw UsageError(message: "ukjent flagg `\(a)` for `merge`")
                } else {
                    positional.append(a)
                }
            }
            guard jsonCount <= 1 else {
                throw UsageError(message: "--json er gitt flere ganger for `merge`")
            }
            guard positional.count == 1 else {
                throw UsageError(message: "`merge` krever nøyaktig ett grennavn")
            }
            let branch = positional[0]
            let source: MergeSource = from.map { .external(source: $0, branch: branch) } ?? .localBranch(branch)
            return .merge(MergeOptions(source: source, repo: repo, format: jsonCount == 1 ? .json : .text))
        case "init":
            var rest = rest
            guard let profile = try value(of: "--profile", in: &rest) else {
                throw UsageError(message: "`init` krever --profile <navn>")
            }
            var options = InitOptions(profile: profile)
            options.repo = try value(of: "--repo", in: &rest) ?? "."
            options.pool = try value(of: "--pool", in: &rest)
            options.name = try value(of: "--name", in: &rest)
            for a in rest {
                switch a {
                case "--dry-run": options.dryRun = true
                case "--force": options.force = true
                case "--json": options.format = .json
                default: throw UsageError(message: "ukjent argument `\(a)` for `init`")
                }
            }
            guard Set(rest).count == rest.count else { throw UsageError(message: "et flagg er gitt flere ganger for `init`") }
            return .initRepo(options)
        case "detect":
            var rest = rest
            if let harness = try value(of: "--harness", in: &rest) {
                guard rest.isEmpty else { throw UsageError(message: "`detect --harness` tar ingen andre argumenter (katalogen kommer fra hook-JSON)") }
                return .detectHook(harness: harness)
            }
            let (path, format) = try pathAndFormat(sub, rest, allowed: ["--json"])
            return .detect(dir: rest.contains(where: { !$0.hasPrefix("-") }) ? path : ".", format: format)
        case "tui":
            let ascii = rest.contains("--ascii")
            let (path, _) = try pathAndFormat(sub, rest.filter { $0 != "--ascii" }, allowed: [])
            guard rest.filter({ $0 == "--ascii" }).count <= 1 else { throw UsageError(message: "--ascii er gitt flere ganger") }
            return .tui(repo: rest.contains(where: { !$0.hasPrefix("-") }) ? path : ".", ascii: ascii)
        default:
            throw UsageError(message: "ukjent kommando `\(sub)`")
        }
    }

    /// Tar ut `--flagg <verdi>` fra argumentene.
    private static func value(of flag: String, in args: inout [String]) throws(UsageError) -> String? {
        guard let i = args.firstIndex(of: flag) else { return nil }
        guard i + 1 < args.count, !args[i + 1].hasPrefix("-") else {
            throw UsageError(message: "\(flag) krever en verdi")
        }
        let v = args[i + 1]
        args.removeSubrange(i...(i + 1))
        guard !args.contains(flag) else { throw UsageError(message: "\(flag) er gitt flere ganger") }
        return v
    }

    private static func pathAndFormat(_ sub: String, _ args: [String], allowed: Set<String>) throws(UsageError) -> (String, OutputFormat) {
        var positional: [String] = []
        var flags: Set<String> = []
        for a in args {
            if a.hasPrefix("-") {
                guard allowed.contains(a) else { throw UsageError(message: "ukjent flagg `\(a)` for `\(sub)`") }
                flags.insert(a)
            } else {
                positional.append(a)
            }
        }
        guard positional.count <= 1 else { throw UsageError(message: "`\(sub)` tar maks ett argument") }
        guard flags.count <= 1 else { throw UsageError(message: "--json og --mermaid kan ikke kombineres") }
        let format: OutputFormat = flags.contains("--json") ? .json : flags.contains("--mermaid") ? .mermaid : .text
        return (positional.first ?? "plan", format)
    }
}
