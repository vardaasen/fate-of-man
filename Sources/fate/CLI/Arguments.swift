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

struct UsageError: Error {
    let message: String
}

/// En kommando i `fate`: navnet, linjene i hjelpeteksten, tolkingen av argumentene etter navnet og
/// kjøringen. Hver kommando har sine egne regler for argumentene og gjør sitt eget arbeid.
protocol FateCommand {
    /// Navnene kommandoen kan kalles med (første argument).
    static var names: [String] { get }
    /// Linjene for kommandoen under «Bruk:» i hjelpeteksten.
    static var usage: String { get }
    static func parse(_ args: [String]) throws(UsageError) -> Self
    /// Exit-koden.
    func run() -> Int32
}

/// Liten, streng argv-tolker. Ukjente flagg og for mange argumenter er bruksfeil (exit 2).
enum Arguments {
    /// Kommandoene i rekkefølgen de står i hjelpeteksten.
    static var commands: [any FateCommand.Type] {
        [FateCheck.self, FateContentCheck.self, FateFront.self, FateHasse.self, FateScan.self, FateGuard.self,
         FateGate.self, FateMerge.self, FateInit.self, FateTUI.self, FateDetect.self, FateHelp.self]
    }

    static let usage = (["""
    fate — FateCore-verktøy for plan-noder (FOM-04)

    Bruk:
    """] + commands.map { $0.usage } + ["""

    Exit: 0 = sunt, 1 = regelbrudd, 2 = bruks- eller lesefeil.
    For gate og merge er også dette lesefeil: en uleselig fate-content.json på base, en annen
    lesefeil fra git-treet i kontrollen av head, en ny eller endret fil eller en plan-fil med navn
    som ikke er gyldig UTF-8 (i fate-innholdet gir et slikt navn CL1), og et svar fra
    git cat-file --batch eller git ls-tree som ikke har formen gaten venter.
    """]).joined(separator: "\n")

    static func parse(_ args: [String]) throws(UsageError) -> any FateCommand {
        guard let name = args.first else { return FateHelp() }
        guard let command = commands.first(where: { $0.names.contains(name) }) else {
            throw UsageError(message: "ukjent kommando `\(name)`")
        }
        return try command.parse(Array(args.dropFirst()))
    }

    /// Tar ut `--flagg <verdi>` fra argumentene.
    static func value(of flag: String, in args: inout [String]) throws(UsageError) -> String? {
        guard let i = args.firstIndex(of: flag) else { return nil }
        guard i + 1 < args.count, !args[i + 1].hasPrefix("-") else {
            throw UsageError(message: "\(flag) krever en verdi")
        }
        let v = args[i + 1]
        args.removeSubrange(i...(i + 1))
        guard !args.contains(flag) else { throw UsageError(message: "\(flag) er gitt flere ganger") }
        return v
    }

    /// Høyst én sti og ett av flaggene i `allowed`. Uten sti blir det `standard`.
    static func pathAndFormat(_ command: String, _ args: [String], allowed: Set<String>,
                              standard: String = "plan") throws(UsageError) -> (String, OutputFormat) {
        var positional: [String] = []
        var flags: Set<String> = []
        for a in args {
            if a.hasPrefix("-") {
                guard allowed.contains(a) else { throw UsageError(message: "ukjent flagg `\(a)` for `\(command)`") }
                flags.insert(a)
            } else {
                positional.append(a)
            }
        }
        guard positional.count <= 1 else { throw UsageError(message: "`\(command)` tar maks ett argument") }
        guard flags.count <= 1 else { throw UsageError(message: "--json og --mermaid kan ikke kombineres") }
        let format: OutputFormat = flags.contains("--json") ? .json : flags.contains("--mermaid") ? .mermaid : .text
        return (positional.first ?? standard, format)
    }

    /// Argumentene til `gate` og `merge` etter flaggene med verdi: målene og om `--json` er gitt.
    static func positionalAndJSON(_ command: String, _ args: [String]) throws(UsageError) -> ([String], Bool) {
        var positional: [String] = []
        var jsonCount = 0
        for a in args {
            if a == "--json" {
                jsonCount += 1
            } else if a.hasPrefix("-") {
                throw UsageError(message: "ukjent flagg `\(a)` for `\(command)`")
            } else {
                positional.append(a)
            }
        }
        guard jsonCount <= 1 else {
            throw UsageError(message: "--json er gitt flere ganger for `\(command)`")
        }
        return (positional, jsonCount == 1)
    }
}

/// `fate help`, `-h`, `--help` og `fate` uten argumenter. Argumentene etter navnet ignoreres.
struct FateHelp: FateCommand {
    static let names = ["help", "-h", "--help"]
    static let usage = "  fate help                                     Denne teksten"

    static func parse(_ args: [String]) -> FateHelp { FateHelp() }

    func run() -> Int32 {
        print(Arguments.usage)
        return 0
    }
}
