import FateCore
import Foundation

/// `fate guard --harness <navn> [--repo <katalog>]` og `fate guard --git <staged|tracked> [--repo <katalog>]`.
struct FateGuard: FateCommand {
    static let names = ["guard"]
    static let usage = """
      fate guard --harness <claude|agy|copilot> [--repo <katalog>]
                                                    PreToolUse-port: leser hook-JSON på stdin og svarer
                                                    i harnessens format (executable-node, protect-approved,
                                                    no-machine-paths). Feiler lukket.
      fate guard --git <staged|tracked> [--repo <katalog>]
                                                    Git-gulv (pre-commit og CI): bare regler som gjelder
                                                    alle (no-machine-paths), aldri approved-vern.
    """

    enum Mode {
        case hook(harness: String)
        case git(GitMode)
    }

    let mode: Mode
    let repo: String?

    static func parse(_ args: [String]) throws(UsageError) -> FateGuard {
        var rest = args
        let harness = try Arguments.value(of: "--harness", in: &rest)
        let git = try Arguments.value(of: "--git", in: &rest)
        let repo = try Arguments.value(of: "--repo", in: &rest)
        guard rest.isEmpty else { throw UsageError(message: "ukjent argument `\(rest[0])` for `guard`") }
        switch (harness, git) {
        case (let harness?, nil):
            return FateGuard(mode: .hook(harness: harness), repo: repo)
        case (nil, let git?):
            guard let mode = GitMode(rawValue: git) else { throw UsageError(message: "--git tar staged eller tracked") }
            return FateGuard(mode: .git(mode), repo: repo)
        default:
            throw UsageError(message: "`guard` krever enten --harness <navn> eller --git staged|tracked")
        }
    }

    func run() -> Int32 {
        switch mode {
        case .hook(let harness):
            return hook(harness)
        case .git(let mode):
            return GitFloorCommand.run(mode: mode, repo: repo)
        }
    }

    private func hook(_ harness: String) -> Int32 {
        guard let adapter = HarnessRegistry.adapter(named: harness) else {
            let known = HarnessRegistry.all.map(\.cliName).joined(separator: ", ")
            printError("BLOKKERT (fate guard): ukjent harness `\(harness)` (kjente: \(known)) – feiler lukket")
            return 2
        }
        let input = FileHandle.standardInput.readDataToEndOfFile()
        let output = Guard.run(adapter, stdin: input, environment: ProcessInfo.processInfo.environment, repoOverride: repo)
        if let out = output.stdout { print(out) }
        if let err = output.stderr { printError(err) }
        return output.exitCode
    }
}

/// `fate gate <base>..<head>|<gren> --main <ref> [--repo <katalog>] [--json]`.
struct FateGate: FateCommand {
    static let names = ["gate"]
    static let usage = """
      fate gate <base>..<head>|<gren> --main <ref> [--repo <katalog>] [--json]
                                                    Grensekontroll på en agent-gren eller et commit-spenn:
                                                    linear-history, no-machine-paths, protect-approved og
                                                    statusoverganger per commit; sletting, plan-sjekk og
                                                    executable-node mot snittet av base og --main. Med
                                                    fate-content.json også CB0–CB5 og CL1–CP på head, med
                                                    id-en fra docs/schema/content.md som regel.
    """

    let options: GateOptions

    static func parse(_ args: [String]) throws(UsageError) -> FateGate {
        var rest = args
        guard let main = try Arguments.value(of: "--main", in: &rest) else {
            throw UsageError(message: "`gate` krever --main <ref>")
        }
        let repo = try Arguments.value(of: "--repo", in: &rest)
        let (positional, json) = try Arguments.positionalAndJSON("gate", rest)
        guard positional.count == 1 else {
            throw UsageError(message: "`gate` krever nøyaktig ett mål (<base>..<head> eller <gren>)")
        }
        return FateGate(options: GateOptions(target: try target(positional[0]), main: main, repo: repo,
                                             format: json ? .json : .text))
    }

    /// `<base>..<head>` er et commit-spenn, alt annet uten `..` er en gren.
    private static func target(_ raw: String) throws(UsageError) -> GateTarget {
        if raw.contains("...") {
            throw UsageError(message: "`gate` bruker to punktum (<base>..<head>), ikke tre")
        }
        guard raw.contains("..") else { return .branch(name: raw) }
        let parts = raw.split(separator: "..", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            throw UsageError(message: "ugyldig commit-spenn `\(raw)` (forventet <base>..<head>)")
        }
        return .range(base: parts[0], head: parts[1])
    }

    func run() -> Int32 {
        GateCommand.run(options)
    }
}

/// `fate merge <gren> [--from <klone|remote>] [--repo <katalog>] [--json]`.
struct FateMerge: FateCommand {
    static let names = ["merge"]
    static let usage = """
      fate merge <gren> [--from <klone|remote>] [--repo <katalog>] [--json]
                                                    Henter eventuelt fra separat klone til
                                                    refs/fate/incoming/<gren>, kjører grensekontrollen og
                                                    fast-forwarder bare sjekket-ut hovedgren når alt er grønt.
    """

    let options: MergeOptions

    static func parse(_ args: [String]) throws(UsageError) -> FateMerge {
        var rest = args
        let from = try Arguments.value(of: "--from", in: &rest)
        let repo = try Arguments.value(of: "--repo", in: &rest)
        let (positional, json) = try Arguments.positionalAndJSON("merge", rest)
        guard positional.count == 1 else {
            throw UsageError(message: "`merge` krever nøyaktig ett grennavn")
        }
        let branch = positional[0]
        let source: MergeSource = from.map { .external(source: $0, branch: branch) } ?? .localBranch(branch)
        return FateMerge(options: MergeOptions(source: source, repo: repo, format: json ? .json : .text))
    }

    func run() -> Int32 {
        MergeCommand.run(options)
    }
}
