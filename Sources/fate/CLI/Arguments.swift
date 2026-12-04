/// En kommando som er tolket fra argv.
enum Command: Equatable {
    case check(path: String, json: Bool)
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
      fate check [plan-katalog|fil] [--json]   Filregler F og I1 (standard: plan)
      fate help                                Denne teksten

    Kommer i senere snitt: front, hasse [--mermaid], scan.
    Exit: 0 = sunt, 1 = regelbrudd, 2 = bruks- eller lesefeil.
    """

    static func parse(_ args: [String]) throws(UsageError) -> Command {
        guard let sub = args.first else { return .help }
        let rest = Array(args.dropFirst())
        switch sub {
        case "help", "-h", "--help":
            return .help
        case "check":
            let (positional, flags) = try split(rest, allowed: ["--json"])
            guard positional.count <= 1 else { throw UsageError(message: "check tar maks ett argument") }
            return .check(path: positional.first ?? "plan", json: flags.contains("--json"))
        case "front", "hasse", "scan":
            throw UsageError(message: "`\(sub)` er ikke implementert ennå (FOM-04 snitt 2–3)")
        default:
            throw UsageError(message: "ukjent kommando `\(sub)`")
        }
    }

    private static func split(_ args: [String], allowed: Set<String>) throws(UsageError) -> ([String], Set<String>) {
        var positional: [String] = []
        var flags: Set<String> = []
        for a in args {
            if a.hasPrefix("-") {
                guard allowed.contains(a) else { throw UsageError(message: "ukjent flagg `\(a)`") }
                flags.insert(a)
            } else {
                positional.append(a)
            }
        }
        return (positional, flags)
    }
}
