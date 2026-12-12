import FateCore
import Foundation

func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
}

/// Kjører `fate check` og returnerer rapporten. `nil` betyr lesefeil (meldt på stderr, exit 2).
func checkReport(_ path: String) -> CheckReport? {
    do throws(ReadError) {
        return try PlanChecker.check(at: path)
    } catch {
        printError("fate: \(error.path): \(error.message)")
        return nil
    }
}

/// Felles for front og hasse: krever en gyldig plan-katalog.
func withGraph<D: Encodable>(_ command: String, _ path: String, _ format: OutputFormat,
               json: (PlanGraph?) -> D,
               text: (PlanGraph) -> String) -> Int32 {
    guard FileSystemReader().kind(of: path) == .directory else {
        printError("fate: `\(command)` krever en plan-katalog, ikke `\(path)`")
        return 2
    }
    guard let report = checkReport(path) else { return 2 }
    if format == .json {
        print(JSONOutput.render(Envelope(command: command, ok: report.ok,
                                         diagnostics: report.diagnostics, data: json(report.graph))))
    } else if let graph = report.graph {
        print(text(graph))
    } else {
        printError(TextOutput.invalid(report))
    }
    return report.graph == nil ? 1 : 0
}

func run(_ args: [String]) -> Int32 {
    let command: Command
    do throws(UsageError) {
        command = try Arguments.parse(args)
    } catch {
        printError("fate: \(error.message)\n\n\(Arguments.usage)")
        return 2
    }

    switch command {
    case .help:
        print(Arguments.usage)
        return 0

    case .check(let path, let format):
        guard let report = checkReport(path) else { return 2 }
        if format == .json {
            print(JSONOutput.render(Envelope(command: "check", ok: report.ok,
                                             diagnostics: report.diagnostics, data: CheckData(report))))
        } else {
            print(TextOutput.check(report))
        }
        return report.ok ? 0 : 1

    case .contentCheck(let root, let format):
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

    case .front(let path, let format):
        return withGraph("front", path, format, json: { FrontData($0) }, text: TextOutput.front)

    case .hasse(let path, let format):
        return withGraph("hasse", path, format, json: { HasseData($0) },
                         text: format == .mermaid ? Mermaid.render : TextOutput.hasse)

    case .guardHook(let harness, let repo):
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

    case .initRepo(let options):
        return InitCommand.run(options)

    case .detect(let dir, let format):
        return DetectCommand.run(directory: dir, format: format)

    case .detectHook(let name):
        guard let harness = DetectHarness(rawValue: name) else {
            printError("fate: ukjent harness `\(name)` for `detect` (kjente: \(DetectHarness.allCases.map(\.rawValue).joined(separator: ", ")))")
            return 2
        }
        return DetectCommand.runHook(harness, stdin: FileHandle.standardInput.readDataToEndOfFile())

    case .tui(let repo, let ascii):
        return TUIApp.run(repo: repo, ascii: ascii)

    case .guardGit(let mode, let repo):
        return GitFloorCommand.run(mode: mode, repo: repo)

    case .gate(let options):
        return GateCommand.run(options)

    case .merge(let options):
        return MergeCommand.run(options)

    case .scan(let repo, let format, let pool, let profile):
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

exit(run(Array(CommandLine.arguments.dropFirst())))
