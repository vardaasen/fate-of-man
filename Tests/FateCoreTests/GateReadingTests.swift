import Foundation
import Testing
@testable import FateCore

/// Lesingen av git-trærne i `fate gate` (FOM-21 snitt 8): stier som ikke er gyldig UTF-8.
@Suite("fate gate: lesingen av git-trærne")
struct GateReadingTests {
    static func invalidName(_ prefix: String, _ suffix: String) -> Data {
        Data(prefix.utf8) + Data([0xFF]) + Data(suffix.utf8)
    }

    static let note = GateExampleRepo.RawEntry(mode: "100644", path: invalidName("notat", ".md"), bytes: Data("Et notat.\n".utf8))

    /// `valid/gate-agent-control` med `base` og `head` fra eksempelet, og `onBase` og `onHead` i
    /// indeksen på hver side.
    static func repo(onBase: [GateExampleRepo.RawEntry], onHead: [GateExampleRepo.RawEntry]) throws -> GateExampleRepo {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        try repo.commit("base", raw: onBase)
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: false)
        try repo.commit("head", raw: onHead)
        return repo
    }

    /// En plan-fil med et navn som ikke er gyldig UTF-8, kan ikke leses. Gaten feiler lukket med exit 2.
    @Test func planFilMedUgyldigNavnGirExit2() throws {
        let plan = GateExampleRepo.RawEntry(mode: "100644", path: Self.invalidName("plan/", ".md"), bytes: Data("Tekst.\n".utf8))
        let result = try Self.repo(onBase: [plan], onHead: [plan]).runGate()
        #expect(result.exitCode == 2, "\(result.stdout)\(result.stderr)")
        #expect(!result.stdout.contains("\"ok\" : true"), "\(result.stdout)")
    }

    /// En ny fil utenfor `plan/` og fate-innholdet med et navn som ikke er gyldig UTF-8, i diffen og i
    /// commiten. Gaten feiler lukket med exit 2.
    @Test func nyFilMedUgyldigNavnIDiffenGirExit2() throws {
        let result = try Self.repo(onBase: [], onHead: [Self.note]).runGate()
        #expect(result.exitCode == 2, "\(result.stdout)\(result.stderr)")
        #expect(!result.stdout.contains("\"ok\" : true"), "\(result.stdout)")
    }

    /// En endret fil med et navn som ikke er gyldig UTF-8. Gaten feiler lukket med exit 2.
    @Test func endretFilMedUgyldigNavnIDiffenGirExit2() throws {
        let changed = GateExampleRepo.RawEntry(mode: "100644", path: Self.note.path, bytes: Data("Et annet notat.\n".utf8))
        let result = try Self.repo(onBase: [Self.note], onHead: [changed]).runGate()
        #expect(result.exitCode == 2, "\(result.stdout)\(result.stderr)")
        #expect(!result.stdout.contains("\"ok\" : true"), "\(result.stdout)")
    }

    /// En slettet fil med et navn som ikke er gyldig UTF-8, leses ikke, og gaten består som i dag.
    @Test func slettetFilMedUgyldigNavnBestår() throws {
        let result = try Self.repo(onBase: [Self.note], onHead: []).runGate()
        #expect(result.exitCode == 0, "\(result.stdout)\(result.stderr)")
    }
}
