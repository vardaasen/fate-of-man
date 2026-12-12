import Foundation
import Testing
@testable import FateCore

/// Et midlertidig git-repo der `base/` i et CB-eksempel er hovedgrenen `main` og `head/` er
/// fate-agentgrenen `feat/example`. Eksemplene har ingen `plan/`, så repoet får en minimal gyldig
/// `plan/` med en executable node på begge sider. Ellers ville gaten avvist alt med `executable-node`.
final class GateExampleRepo {
    let temp: TempDir
    var root: URL { temp.url.appending(path: "repo") }
    var path: String { root.path(percentEncoded: false) }
    static let branch = "feat/example"

    init() throws {
        temp = try TempDir("fate-gate-example")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try git(["init", "-q", "-b", "main"])
        try git(["config", "user.name", "Test"])
        try git(["config", "user.email", "test@example.com"])
        try git(["config", "commit.gpgsign", "false"])
        try git(["config", "core.hooksPath", "/dev/null"])
    }

    @discardableResult
    func git(_ args: [String]) throws -> String {
        let res = try runProcess("/usr/bin/env", ["git", "-C", path] + args)
        guard res.exitCode == 0 else {
            throw NSError(domain: "GateExampleRepo", code: Int(res.exitCode), userInfo: [
                NSLocalizedDescriptionKey: "git \(args.joined(separator: " ")) feilet: \(res.stderr)",
            ])
        }
        return res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Fjerner alt i arbeidstreet unntatt `.git` og `plan/`.
    func clear() throws {
        for name in try FileManager.default.contentsOfDirectory(atPath: path) where name != ".git" && name != "plan" {
            try FileManager.default.removeItem(at: root.appending(path: name))
        }
    }

    /// Kopierer innholdet i `side` inn i roten. Uten egen deklarasjon legges den felles inn, unntatt
    /// i par som tester deklarasjonen («Deklarasjonen i eksemplene» i `content.md`).
    func place(_ side: URL, ownOnly: Bool) throws {
        for name in try FileManager.default.contentsOfDirectory(atPath: side.path(percentEncoded: false)) where !name.hasPrefix(".") {
            try FileManager.default.copyItem(at: side.appending(path: name), to: root.appending(path: name))
        }
        let own = root.appending(path: ContentChecker.declarationName)
        if !ownOnly, !FileManager.default.fileExists(atPath: own.path(percentEncoded: false)) {
            try FileManager.default.copyItem(at: ContentExamples.shared, to: own)
        }
    }

    func writePlan() throws {
        let dir = root.appending(path: "plan")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let node = """
        ---
        id: T-1
        title: "Node T-1"
        level: tactical
        status: active
        approved: true
        depends_on: []
        tools: ["read", "edit"]
        ---

        # T-1

        Tekst.

        """
        try Data(node.utf8).write(to: dir.appending(path: "01-a.md"))
    }

    func commit(_ message: String) throws {
        try git(["add", "-A"])
        try git(["commit", "-q", "--allow-empty", "-m", message])
    }

    /// Lager repoet av `base/` og `head/` i eksempelet. `transform` får endre `head` før commit.
    static func make(_ name: String, transform: (GateExampleRepo) throws -> Void = { _ in }) throws -> GateExampleRepo {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: name)
        let ownOnly = ContentExamples.testsDeclaration(name)
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: ownOnly)
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: ownOnly)
        try transform(repo)
        try repo.commit("head")
        return repo
    }

    /// `fate gate feat/example --main main --json`: exit-koden og reglene i bruddene.
    func gate() throws -> (exitCode: Int32, rules: [String], stdout: String) {
        let bin = try findFateBinary()
        let res = try runProcess(bin.path(percentEncoded: false), ["gate", Self.branch, "--main", "main", "--repo", path, "--json"])
        let envelope = try JSONDecoder().decode(GateEnvelope.self, from: Data(res.stdout.utf8))
        return (res.exitCode, envelope.data.violations.map(\.rule), res.stdout + res.stderr)
    }

    /// Reglene leses som strenger, så testen kan lese utdataene også før regelen finnes i `GateRule`.
    struct GateEnvelope: Decodable {
        struct Violation: Decodable { let rule: String }
        struct Payload: Decodable { let violations: [Violation] }
        let data: Payload
    }
}

@Suite("Eksempler: fate-innhold gjennom fate gate (CB)")
struct ContentGateExampleTests {
    static var valid: [String] { ContentExamples.gateExamples.filter { $0.hasPrefix("valid/") } }
    static var invalid: [String] { ContentExamples.gateExamples.filter { $0.hasPrefix("invalid/") } }

    @Test(arguments: valid)
    func gyldigGrenBestårGaten(_ name: String) throws {
        let result = try GateExampleRepo.make(name).gate()
        #expect(result.exitCode == 0, "\(name): \(result.stdout)")
        #expect(result.rules == [], "\(name)")
    }

    @Test(arguments: invalid)
    func ugyldigGrenAvvisesMedRegelenINavnet(_ name: String) throws {
        let expected = ContentExamples.rule(in: String(name.dropFirst("invalid/".count)))
        let result = try GateExampleRepo.make(name).gate()
        #expect(result.exitCode == 1, "\(name): \(result.stdout)")
        #expect(result.rules == [expected], "\(name): \(result.stdout)")
    }

    // MARK: CB0: symlenker, modus og navn lages av testen

    /// Deklarasjonen på `head` erstattes av en symlenke til en kopi med de samme bytene.
    @Test func symlenketDeklarasjonPåHeadAvvisesMedCB0() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            try Self.replaceWithLink(repo)
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB0"], "\(result.stdout)")
    }

    /// En symlenke er ikke en deklarasjon, heller ikke når den er uendret fra `base` til `head`.
    @Test func symlenketDeklarasjonPåBeggeSiderAvvisesMedCB0() throws {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        try Self.replaceWithLink(repo)
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try FileManager.default.removeItem(at: repo.root.appending(path: "logg"))
        try FileManager.default.removeItem(at: repo.root.appending(path: "tekster"))
        for name in ["logg", "tekster"] {
            try FileManager.default.copyItem(at: source.appending(path: "head/\(name)"), to: repo.root.appending(path: name))
        }
        try repo.commit("head")
        let result = try repo.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB0"], "\(result.stdout)")
    }

    /// CB0 krever modus `100644` eller `100755` på begge sider og de samme bytene. Kjørbar modus på
    /// `head` med uendrede bytes bryter ikke regelen.
    @Test func kjørbarDeklarasjonMedSammeBytesBestår() throws {
        let repo = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            let declaration = repo.root.appending(path: ContentChecker.declarationName)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: declaration.path(percentEncoded: false))
        }
        #expect(try repo.git(["ls-tree", GateExampleRepo.branch, ContentChecker.declarationName]).hasPrefix("100755 "))
        let result = try repo.gate()
        #expect(result.exitCode == 0, "\(result.stdout)")
        #expect(result.rules == [], "\(result.stdout)")
    }

    static func replaceWithLink(_ repo: GateExampleRepo) throws {
        let declaration = repo.root.appending(path: ContentChecker.declarationName)
        try FileManager.default.removeItem(at: declaration)
        try FileManager.default.copyItem(at: ContentExamples.shared, to: repo.root.appending(path: "kopi.json"))
        try FileManager.default.createSymbolicLink(atPath: declaration.path(percentEncoded: false), withDestinationPath: "kopi.json")
    }
}
