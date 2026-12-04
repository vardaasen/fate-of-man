/// Utdataformat for kommandoer som har flere.
enum OutputFormat: Equatable {
    case text, json, mermaid
}

/// En kommando som er tolket fra argv.
enum Command: Equatable {
    case check(path: String, format: OutputFormat)
    case front(path: String, format: OutputFormat)
    case hasse(path: String, format: OutputFormat)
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
      fate front [plan-katalog] [--json]            Eligible og Executable
      fate hasse [plan-katalog] [--json|--mermaid]  Hasse-kanter og topologisk rekkefølge
      fate help                                     Denne teksten

    Kommer i senere snitt: scan.
    Exit: 0 = sunt, 1 = regelbrudd, 2 = bruks- eller lesefeil.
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
        case "front":
            let (path, format) = try pathAndFormat(sub, rest, allowed: ["--json"])
            return .front(path: path, format: format)
        case "hasse":
            let (path, format) = try pathAndFormat(sub, rest, allowed: ["--json", "--mermaid"])
            return .hasse(path: path, format: format)
        case "scan":
            throw UsageError(message: "`scan` er ikke implementert ennå (FOM-04 snitt 3)")
        default:
            throw UsageError(message: "ukjent kommando `\(sub)`")
        }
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
