import Testing
@testable import FateCore

/// FOM-19 Snitt 4 (D1, D2): `NodeValidation` og grafutfallet i `CheckReport` er sum-typer. Testene
/// låser hvilket tilfelle hvert eksempel gir, og at de avledede feltene er som før.
@Suite("Sum-typer: NodeValidation og GraphOutcome")
struct CheckOutcomeTests {
    static func check(_ relative: String) throws -> CheckReport {
        try PlanChecker.check(at: repoRoot.appending(path: relative).path(percentEncoded: false))
    }

    @Test func gyldigOgUgyldigNode() {
        let valid = NodeValidator.validate(text: readText(repoRoot.appending(path: "docs/schema/examples/valid/minimal-backlog.md")))
        guard case .valid(let node) = valid else { Issue.record("forventet .valid"); return }
        #expect(valid.node == node && valid.diagnostics.isEmpty)

        let invalid = NodeValidator.validate(text: readText(repoRoot.appending(path: "docs/schema/examples/invalid/F-empty-title.md")))
        guard case .invalid(let diagnostics) = invalid else { Issue.record("forventet .invalid"); return }
        #expect(!diagnostics.isEmpty && invalid.node == nil && invalid.diagnostics == diagnostics)
    }

    @Test func enFilGirNotApplicable() throws {
        let report = try Self.check("docs/schema/examples/valid/minimal-backlog.md")
        #expect(report.outcome == .notApplicable)
        #expect(report.rulesChecked == Rule.fileRules && report.rulesSkipped == Rule.graphRules)
    }

    @Test func ugyldigFilIKatalogGirSkipped() throws {
        let repo = try TempRepo()
        try repo.write("plan/01-a.md", planFile("A-1"))
        try repo.write("plan/02-b.md", "---\nid: A-2\n---\n")
        let report = try PlanChecker.check(at: repo.path + "/plan")
        #expect(report.outcome == .skipped)
        #expect(report.graph == nil && report.graphDiagnostics.isEmpty)
        #expect(report.rulesSkipped == Rule.graphRules)
    }

    @Test func gyldigKatalogGirValidMedKatalogen() throws {
        let report = try Self.check("docs/schema/examples/valid/graph-diamond")
        guard case .valid(let graph, let catalog) = report.outcome else { Issue.record("forventet .valid"); return }
        #expect(report.graph == graph)
        #expect(catalog.entries.map(\.path) == report.files.map(\.path))
        #expect(report.rulesChecked == Rule.allCases && report.rulesSkipped.isEmpty)
    }

    @Test func bruttGrafGirInvalid() throws {
        let report = try Self.check("docs/schema/examples/invalid/G3-cycle")
        guard case .invalid(let diagnostics) = report.outcome else { Issue.record("forventet .invalid"); return }
        #expect(!diagnostics.isEmpty && report.graphDiagnostics == diagnostics && report.graph == nil)
        #expect(report.rulesChecked == Rule.allCases && report.rulesSkipped.isEmpty)
    }
}
