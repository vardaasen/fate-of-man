import FateCore
import Foundation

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

/// `fate check [plan-katalog|fil] [--json]`.
struct FateCheck: FateCommand {
    static let names = ["check"]
    static let usage = "  fate check [plan-katalog|fil] [--json]        F og I1; for en katalog også G1–G5 (standard: plan)"

    let path: String
    let format: OutputFormat

    static func parse(_ args: [String]) throws(UsageError) -> FateCheck {
        let (path, format) = try Arguments.pathAndFormat("check", args, allowed: ["--json"])
        return FateCheck(path: path, format: format)
    }

    func run() -> Int32 {
        guard let report = checkReport(path) else { return 2 }
        if format == .json {
            print(JSONOutput.render(Envelope(command: "check", ok: report.ok,
                                             diagnostics: report.diagnostics, data: CheckData(report))))
        } else {
            print(TextOutput.check(report))
        }
        return report.ok ? 0 : 1
    }
}

/// `fate front [plan-katalog] [--json]`.
struct FateFront: FateCommand {
    static let names = ["front"]
    static let usage = "  fate front [plan-katalog] [--json]            Eligible og Executable"

    let path: String
    let format: OutputFormat

    static func parse(_ args: [String]) throws(UsageError) -> FateFront {
        let (path, format) = try Arguments.pathAndFormat("front", args, allowed: ["--json"])
        return FateFront(path: path, format: format)
    }

    func run() -> Int32 {
        withGraph("front", path, format, json: { FrontData($0) }, text: TextOutput.front)
    }
}

/// `fate hasse [plan-katalog] [--json|--mermaid]`.
struct FateHasse: FateCommand {
    static let names = ["hasse"]
    static let usage = "  fate hasse [plan-katalog] [--json|--mermaid]  Hasse-kanter og topologisk rekkefølge"

    let path: String
    let format: OutputFormat

    static func parse(_ args: [String]) throws(UsageError) -> FateHasse {
        let (path, format) = try Arguments.pathAndFormat("hasse", args, allowed: ["--json", "--mermaid"])
        return FateHasse(path: path, format: format)
    }

    func run() -> Int32 {
        withGraph("hasse", path, format, json: { HasseData($0) },
                  text: format == .mermaid ? Mermaid.render : TextOutput.hasse)
    }
}
