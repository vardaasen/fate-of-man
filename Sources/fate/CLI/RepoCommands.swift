import FateCore
import Foundation

/// `fate content check [repo] [--json]`.
struct FateContentCheck: FateCommand {
    static let names = ["content"]
    static let usage = """
      fate content check [repo] [--json]            Kontrollen av fate-innhold (CL, CD, CF, CE, CG, CT, CP i
                                                    docs/schema/content.md) i et øyeblikksbilde (standard: .)
    """

    let root: String
    let format: OutputFormat

    static func parse(_ args: [String]) throws(UsageError) -> FateContentCheck {
        guard args.first == "check" else {
            throw UsageError(message: args.first.map { "ukjent underkommando `\($0)` for `content`" }
                ?? "`content` krever en underkommando (check)")
        }
        let rest = Array(args.dropFirst())
        guard rest.filter({ $0 == "--json" }).count <= 1 else {
            throw UsageError(message: "--json er gitt flere ganger for `content check`")
        }
        let (root, format) = try Arguments.pathAndFormat("content check", rest, allowed: ["--json"], standard: ".")
        return FateContentCheck(root: root, format: format)
    }

    func run() -> Int32 {
        let report: ContentReport
        do throws(ReadError) {
            report = try ContentChecker.check(root: root)
        } catch {
            printError(TextCell.sanitize("fate: \(error.path): \(error.message)"))
            return 2
        }
        if format == .json {
            print(JSONOutput.render(Envelope(command: "content check", ok: report.ok,
                                             diagnostics: report.diagnostics, data: ContentCheckData(report))))
        } else {
            print(TextOutput.contentCheck(report))
        }
        return report.ok ? 0 : 1
    }
}

/// `fate scan [repo] [--json] [--pool <katalog>] [--profile <navn>]`.
struct FateScan: FateCommand {
    static let names = ["scan"]
    static let usage = """
      fate scan [repo] [--json] [--pool <katalog>] [--profile <navn>]
                                                    Skrivebeskyttet skanning av de 5 kontroll-lagene,
                                                    kontraktsdrift, _Avoid_-termer og profil (standard: .)
                                                    Pool: --pool, ellers FATE_POOL, ellers repoets pool/
    """

    let repo: String
    let format: OutputFormat
    let pool: String?
    let profile: String?

    static func parse(_ args: [String]) throws(UsageError) -> FateScan {
        var rest = args
        let pool = try Arguments.value(of: "--pool", in: &rest)
        let profile = try Arguments.value(of: "--profile", in: &rest)
        let (repo, format) = try Arguments.pathAndFormat("scan", rest, allowed: ["--json"], standard: ".")
        return FateScan(repo: repo, format: format, pool: pool, profile: profile)
    }

    func run() -> Int32 {
        let options = ScanOptions(pool: pool ?? ProcessInfo.processInfo.environment["FATE_POOL"], profile: profile)
        let report: ScanReport
        do throws(ScanError) {
            report = try Scanner.scan(root: repo, options: options)
        } catch {
            printError("fate: \(error.message)")
            return 2
        }
        if format == .json {
            print(JSONOutput.render(Envelope(command: "scan", ok: report.ok,
                                             diagnostics: report.planDiagnostics, data: ScanData(report))))
        } else {
            print(TextOutput.scan(report))
        }
        return report.ok ? 0 : 1
    }
}

/// `fate init --profile <navn> [--repo <katalog>] [--pool <katalog>] [--name <prosjekt>] [--dry-run] [--force] [--json]`.
struct FateInit: FateCommand {
    static let names = ["init"]
    static let usage = """
      fate init --profile <navn> [--repo <katalog>] [--pool <katalog>] [--name <prosjekt>]
                [--dry-run] [--force] [--json]
                                                    Setter opp et git-repo fra poolens profil (kopieringstabellen
                                                    i PROFILE.md). Eksisterende filer hoppes over (exit 1), aldri
                                                    stille overskrevet; --force overskriver. --dry-run skriver
                                                    ingenting. Pool: --pool, ellers FATE_POOL. Setter lokal
                                                    core.hooksPath for git-gulvet når den ikke er satt.
    """

    let options: InitOptions

    static func parse(_ args: [String]) throws(UsageError) -> FateInit {
        var rest = args
        guard let profile = try Arguments.value(of: "--profile", in: &rest) else {
            throw UsageError(message: "`init` krever --profile <navn>")
        }
        var options = InitOptions(profile: profile)
        options.repo = try Arguments.value(of: "--repo", in: &rest) ?? "."
        options.pool = try Arguments.value(of: "--pool", in: &rest)
        options.name = try Arguments.value(of: "--name", in: &rest)
        for a in rest {
            switch a {
            case "--dry-run": options.dryRun = true
            case "--force": options.force = true
            case "--json": options.format = .json
            default: throw UsageError(message: "ukjent argument `\(a)` for `init`")
            }
        }
        guard Set(rest).count == rest.count else { throw UsageError(message: "et flagg er gitt flere ganger for `init`") }
        return FateInit(options: options)
    }

    func run() -> Int32 {
        InitCommand.run(options)
    }
}

/// `fate tui [repo] [--ascii]`.
struct FateTUI: FateCommand {
    static let names = ["tui"]
    static let usage = """
      fate tui [repo] [--ascii]                     Kompakt, tastaturstyrt visning for en Rex-pane (standard: .)
                                                    1 Front · 2 Graf · 3 Helse · j/k flytt (ruller i Helse)
                                                    a Godkjenn · p Pause · r Gjenoppta (via PlanWriter, med
                                                    stale-vern) · e åpner nodefilen i VISUAL/EDITOR/vi · q avslutt.
                                                    Oppdateres ved filendringer. --ascii: uten Unicode-glyfer
    """

    let repo: String
    let ascii: Bool

    static func parse(_ args: [String]) throws(UsageError) -> FateTUI {
        let (repo, _) = try Arguments.pathAndFormat("tui", args.filter { $0 != "--ascii" }, allowed: [], standard: ".")
        guard args.filter({ $0 == "--ascii" }).count <= 1 else { throw UsageError(message: "--ascii er gitt flere ganger") }
        return FateTUI(repo: repo, ascii: args.contains("--ascii"))
    }

    func run() -> Int32 {
        TUIApp.run(repo: repo, ascii: ascii)
    }
}

/// `fate detect [katalog] [--json]` og `fate detect --harness <navn>`.
struct FateDetect: FateCommand {
    static let names = ["detect"]
    static let usage = """
      fate detect [katalog] [--json]                Skrivebeskyttet varsler for øktstart (standard: .). Helt stille
                                                    utenfor git-repoer og i sunne repoer. Én linje når repoet mangler
                                                    AGENTS.md eller har kontraktsdrift. Alltid exit 0 (2 ved bruksfeil)
      fate detect --harness <claude|copilot|agy>    SessionStart-hook: leser hook-JSON på stdin (cwd/workspacePaths)
                                                    og svarer i harnessens format. Se pool/global/
    """

    enum Mode {
        case directory(String, OutputFormat)
        case hook(harness: String)
    }

    let mode: Mode

    static func parse(_ args: [String]) throws(UsageError) -> FateDetect {
        var rest = args
        if let harness = try Arguments.value(of: "--harness", in: &rest) {
            guard rest.isEmpty else { throw UsageError(message: "`detect --harness` tar ingen andre argumenter (katalogen kommer fra hook-JSON)") }
            return FateDetect(mode: .hook(harness: harness))
        }
        let (dir, format) = try Arguments.pathAndFormat("detect", rest, allowed: ["--json"], standard: ".")
        return FateDetect(mode: .directory(dir, format))
    }

    func run() -> Int32 {
        switch mode {
        case .directory(let dir, let format):
            return DetectCommand.run(directory: dir, format: format)
        case .hook(let name):
            guard let harness = DetectHarness(rawValue: name) else {
                printError("fate: ukjent harness `\(name)` for `detect` (kjente: \(DetectHarness.allCases.map(\.rawValue).joined(separator: ", ")))")
                return 2
            }
            return DetectCommand.runHook(harness, stdin: FileHandle.standardInput.readDataToEndOfFile())
        }
    }
}
