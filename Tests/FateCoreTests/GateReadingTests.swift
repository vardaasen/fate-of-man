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

/// Antallet git-prosesser i én kjøring av `fate gate`. `git` på `PATH` er et skript som skriver
/// underkommandoen i en logg og starter den ekte git. Utdataene fra `fate gate` er de samme.
@Suite("fate gate: antallet git-prosesser")
struct GateProcessCountTests {
    /// Ett kall til git, med underkommandoen etter `-C <repo>`.
    struct GitCall: Hashable {
        let subcommand: String
    }

    /// Kallene i loggen, ett per linje.
    static func calls(in log: URL) throws -> [GitCall] {
        try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map { GitCall(subcommand: String($0)) }
    }

    /// `valid/gate-agent-control` med `count` plan-filer og `count` innholdsfiler på begge sider, og
    /// `count` nye notater på grenen.
    static func repo(count: Int) throws -> GateExampleRepo {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        for i in 0..<count {
            let node = """
            ---
            id: T-\(i + 10)
            title: "Node T-\(i + 10)"
            level: tactical
            status: backlog
            approved: false
            depends_on: []
            tools: ["read"]
            ---

            # T-\(i + 10)

            Tekst.

            """
            try Data(node.utf8).write(to: repo.root.appending(path: "plan/\(i + 10)-n.md"))
        }
        func extras() throws {
            for i in 0..<count {
                try FileManager.default.copyItem(at: repo.root.appending(path: "tekster/TX-6.md"), to: repo.root.appending(path: "tekster/k\(i).md"))
            }
        }
        try repo.place(source.appending(path: "base"), ownOnly: false)
        try extras()
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: false)
        try extras()
        for i in 0..<count {
            try Data("Notat \(i).\n".utf8).write(to: repo.root.appending(path: "notat-\(i).md"))
        }
        try repo.commit("head")
        return repo
    }

    /// Kallene til git i `fate gate feat/example --main main --json` på et repo med `count` filer av hvert slag.
    static func gitCalls(count: Int) throws -> [GitCall] {
        let repo = try repo(count: count)
        let real = try runProcess("/bin/sh", ["-c", "command -v git"]).stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let bin = repo.temp.url.appending(path: "bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let wrapper = bin.appending(path: "git")
        try Data("#!/bin/sh\nprintf '%s\\n' \"$3\" >> \"$GATE_TEST_LOG\"\nexec \"$GATE_TEST_GIT\" \"$@\"\n".utf8).write(to: wrapper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: wrapper.path(percentEncoded: false))
        let log = repo.temp.url.appending(path: "git-calls.log")
        try Data().write(to: log)
        let path = bin.path(percentEncoded: false) + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")
        let fate = try findFateBinary()
        let result = try runProcess(fate.path(percentEncoded: false), ["gate", GateExampleRepo.branch, "--main", "main", "--repo", repo.path, "--json"],
                                    extraEnv: ["PATH": path, "GATE_TEST_LOG": log.path(percentEncoded: false), "GATE_TEST_GIT": real])
        #expect(result.exitCode == 1, "\(result.stdout)\(result.stderr)")
        return try calls(in: log)
    }

    /// Antallet git-prosesser vokser ikke med antallet plan-filer, innholdsfiler og endrede filer.
    @Test func antalletGitProsesserVokserIkkeMedAntalletFiler() throws {
        let few = try Self.gitCalls(count: 1)
        let many = try Self.gitCalls(count: 12)
        #expect(!few.isEmpty)
        #expect(many.count == few.count, "få filer: \(few.count) kall, mange filer: \(many.count) kall")
    }
}
