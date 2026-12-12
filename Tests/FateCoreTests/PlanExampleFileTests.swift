import Foundation
import Testing
@testable import FateCore

/// `examples` fra FOM-02: hver gyldig enkeltfil godtas, og hver ugyldig enkeltfil avvises med
/// nøyaktig den regelen filnavnet angir (prefikset før første `-`).
@Suite("Eksempler: filregler for plan-noder (F, I1)")
struct PlanExampleFileTests {
    static let valid = markdownFiles(in: examplesDir.appending(path: "valid"))
    static let invalid = markdownFiles(in: examplesDir.appending(path: "invalid"))

    @Test func eksempleneFinnes() {
        #expect(Self.valid.count >= 4)
        #expect(Self.invalid.count >= 13)
    }

    @Test(arguments: valid)
    func gyldigEksempelGodtas(_ url: URL) {
        let result = NodeValidator.validate(text: readText(url), file: url.lastPathComponent)
        #expect(result.diagnostics == [], "\(url.lastPathComponent)")
        #expect(result.node != nil)
    }

    @Test(arguments: invalid)
    func ugyldigEksempelAvvisesMedRiktigRegel(_ url: URL) throws {
        let name = url.lastPathComponent
        let prefix = String(name.prefix(while: { $0 != "-" }))
        let expected = try #require(Rule(rawValue: prefix), "ukjent regelprefiks i \(name)")
        let result = NodeValidator.validate(text: readText(url), file: name)
        #expect(result.node == nil)
        #expect(Set(result.diagnostics.map(\.rule)) == [expected], "\(name): \(result.diagnostics.map(\.message))")
    }

    @Test func gyldigeFilerGirRiktigTypestate() throws {
        func state(_ name: String) throws -> NodeState {
            let url = examplesDir.appending(path: "valid/\(name)")
            return try #require(NodeValidator.validate(text: readText(url)).node).state
        }
        #expect(try state("minimal-backlog.md") == .backlog(.unapproved))
        #expect(try state("paused-unapproved.md") == .paused(.unapproved))
        #expect(try state("active-approved.md") == .active)
        #expect(try state("done-approved.md") == .done)
    }

    @Test func planKatalogenIDetteRepoetErGyldig() throws {
        let report = try PlanChecker.check(at: repoRoot.appending(path: "plan").path(percentEncoded: false))
        #expect(report.files.count >= 8)
        #expect(report.diagnostics == [])
    }
}
