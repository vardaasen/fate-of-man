import Foundation
import Testing
@testable import FateCore

private final class CLIDataBox: @unchecked Sendable {
    var data = Data()
}

private func findFateBinary() throws -> URL {
    let fm = FileManager.default
    var candidates: [URL] = []
    for bundle in Bundle.allBundles where bundle.bundlePath.hasSuffix(".xctest") {
        candidates.append(bundle.bundleURL.deletingLastPathComponent().appending(path: "fate"))
    }
    candidates.append(URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appending(path: "fate"))
    candidates.append(repoRoot.appending(path: ".build/out/Products/Debug/fate"))
    candidates.append(repoRoot.appending(path: ".build/debug/fate"))

    for url in candidates {
        if fm.isExecutableFile(atPath: url.path(percentEncoded: false)) {
            return url
        }
    }
    throw NSError(domain: "GateCLITests", code: 1, userInfo: [NSLocalizedDescriptionKey: "fant ikke kompilert fate-binær"])
}

private func runProcess(_ exe: String, _ args: [String], cwd: String? = nil) throws -> (exitCode: Int32, stdout: String, stderr: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: exe)
    p.arguments = args
    if let cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd) }
    let outPipe = Pipe()
    let errPipe = Pipe()
    p.standardOutput = outPipe
    p.standardError = errPipe
    try p.run()

    let errBox = CLIDataBox()
    let group = DispatchGroup()
    group.enter()
    DispatchQueue.global().async {
        errBox.data = errPipe.fileHandleForReading.readDataToEndOfFile()
        group.leave()
    }
    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
    group.wait()
    p.waitUntilExit()

    return (
        p.terminationStatus,
        String(decoding: outData, as: UTF8.self),
        String(decoding: errBox.data, as: UTF8.self)
    )
}

private final class GitTestRepo {
    let dir: URL
    var path: String { dir.path(percentEncoded: false) }

    init() throws {
        dir = FileManager.default.temporaryDirectory.appending(path: "fate-gate-cli-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try git(["init", "-q", "-b", "main"])
        try git(["config", "user.name", "Test"])
        try git(["config", "user.email", "test@example.com"])
        try git(["config", "commit.gpgsign", "false"])
        try git(["config", "core.hooksPath", "/dev/null"])
    }

    deinit {
        try? FileManager.default.removeItem(at: dir)
    }

    @discardableResult
    func git(_ args: [String]) throws -> String {
        let res = try runProcess("/usr/bin/env", ["git", "-C", path] + args)
        if res.exitCode != 0 {
            throw NSError(domain: "GitTestRepo", code: Int(res.exitCode), userInfo: [
                NSLocalizedDescriptionKey: "git \(args.joined(separator: " ")) feilet: \(res.stderr)",
            ])
        }
        return res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func write(_ rel: String, _ text: String) throws {
        let url = dir.appending(path: rel)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    func writeBinary(_ rel: String, _ bytes: [UInt8]) throws {
        let url = dir.appending(path: rel)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(bytes).write(to: url)
    }

    func commit(_ message: String) throws -> String {
        try git(["add", "-A"])
        try git(["commit", "-q", "-m", message])
        return try git(["rev-parse", "HEAD"])
    }
}

private struct DecodedGateEnvelope: Decodable {
    struct DataPayload: Decodable {
        let base_oid: String
        let head_oid: String
        let main_oid: String
        let commits_checked: Int
        let files_changed: Int
        let violations: [GateViolation]
    }
    let schema: String
    let command: String
    let ok: Bool
    let data: DataPayload
}

@Suite("fate gate CLI og GitRunner (Snitt 2)")
struct GateCLITests {
    static func nodeText(id: String, status: String = "backlog", approved: Bool = false, body: String = "Tekst.\n") -> String {
        """
        ---
        id: \(id)
        title: "Node \(id)"
        level: tactical
        status: \(status)
        approved: \(approved ? "true" : "false")
        depends_on: []
        tools: ["read", "edit"]
        ---

        # \(id)

        \(body)
        """
    }

    static func fakePath() -> String {
        "/" + "Us" + "ers/alice/hemmelig.txt"
    }

    private func runFate(_ args: [String]) throws -> (exitCode: Int32, stdout: String, stderr: String) {
        let bin = try findFateBinary()
        return try runProcess(bin.path(percentEncoded: false), args)
    }

    @Test func gateGrenOgSpennBestarMedTekstOgJSONOgBinaerfil() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "backlog", approved: true))
        let baseOID = try repo.commit("init")

        try repo.git(["checkout", "-q", "-b", "feat/ok"])
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.write("Sources/App.swift", "let value = 42\n")
        try repo.writeBinary("Assets/icon.bin", [0x89, 0x50, 0x4E, 0x47, 0x00, 0x01, 0x02])
        let headOID = try repo.commit("start og legg til kode")

        let textRes = try runFate(["gate", "feat/ok", "--main", "main", "--repo", repo.path])
        #expect(textRes.exitCode == 0, "stderr: \(textRes.stderr)")
        #expect(textRes.stdout.hasPrefix("OK  "))

        let jsonRes = try runFate(["gate", "\(baseOID)..\(headOID)", "--main", "main", "--repo", repo.path, "--json"])
        #expect(jsonRes.exitCode == 0, "stderr: \(jsonRes.stderr)")
        let env = try JSONDecoder().decode(DecodedGateEnvelope.self, from: Data(jsonRes.stdout.utf8))
        #expect(env.schema == "fate/v1")
        #expect(env.command == "gate")
        #expect(env.ok)
        #expect(env.data.base_oid == baseOID)
        #expect(env.data.head_oid == headOID)
        #expect(env.data.main_oid == baseOID)
        #expect(CommitOID(env.data.base_oid) != nil)
        #expect(CommitOID(env.data.head_oid) != nil)
        #expect(env.data.commits_checked == 1)
        #expect(env.data.files_changed == 3)
        #expect(env.data.violations.isEmpty)
    }

    @Test func gateAvviserMellomliggendeCommitMedMaskinsti() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        _ = try repo.commit("init")

        try repo.git(["checkout", "-q", "-b", "feat/leak"])
        try repo.write("Sources/A.swift", "let p = \"\(Self.fakePath())\"\n")
        let leakyCommit = try repo.commit("legg til maskinsti")
        try repo.write("Sources/A.swift", "let p = \"~/prosjekt\"\n")
        _ = try repo.commit("fjern maskinsti igjen")

        let res = try runFate(["gate", "feat/leak", "--main", "main", "--repo", repo.path, "--json"])
        #expect(res.exitCode == 1)
        let env = try JSONDecoder().decode(DecodedGateEnvelope.self, from: Data(res.stdout.utf8))
        #expect(!env.ok)
        #expect(env.data.commits_checked == 2)
        #expect(env.data.violations.count == 1)
        #expect(env.data.violations[0].rule == .noMachinePaths)
        #expect(env.data.violations[0].path == "Sources/A.swift")
        #expect(env.data.violations[0].commit == CommitOID(leakyCommit))
    }

    @Test func gateAvviserMellomliggendeApprovedOgStatusDone() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: false))
        _ = try repo.commit("init")

        try repo.git(["checkout", "-q", "-b", "feat/history"])
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "done", approved: true))
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: true))
        let badCommit = try repo.commit("ugyldige endringer")

        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true, body: "Tilbake.\n"))
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: false, body: "Tilbake.\n"))
        _ = try repo.commit("tilbakestill")

        let res = try runFate(["gate", "feat/history", "--main", "main", "--repo", repo.path, "--json"])
        #expect(res.exitCode == 1)
        let env = try JSONDecoder().decode(DecodedGateEnvelope.self, from: Data(res.stdout.utf8))
        #expect(!env.ok)
        let badOID = CommitOID(badCommit)
        #expect(env.data.violations.contains { $0.rule == .protectDone && $0.path == "plan/01-a.md" && $0.commit == badOID })
        #expect(env.data.violations.contains { $0.rule == .protectApproved && $0.path == "plan/02-b.md" && $0.commit == badOID })
    }

    @Test func gateAvviserNarHovedgrenHarTilbakekaltGodkjenning() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: false))
        _ = try repo.commit("init")

        try repo.git(["checkout", "-q", "-b", "feat/work"])
        try repo.write("Sources/Work.swift", "let ok = true\n")
        _ = try repo.commit("arbeid")

        // Mennesket tilbakekaller T-1 på main og godkjenner T-2 i stedet.
        try repo.git(["checkout", "-q", "main"])
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "paused", approved: false))
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: true))
        _ = try repo.commit("tilbakekall T-1 og godkjenn T-2")

        let res = try runFate(["gate", "feat/work", "--main", "main", "--repo", repo.path, "--json"])
        #expect(res.exitCode == 1)
        let env = try JSONDecoder().decode(DecodedGateEnvelope.self, from: Data(res.stdout.utf8))
        #expect(!env.ok)
        #expect(env.data.violations.contains { $0.rule == .executableNode })
    }

    @Test func gateBruksOgLesefeilGirExit2() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        _ = try repo.commit("init")

        // Manglende --main skal gi exit 2.
        let missingMain = try runFate(["gate", "main", "--repo", repo.path])
        #expect(missingMain.exitCode == 2)

        // Tre punktum skal gi exit 2.
        let threeDots = try runFate(["gate", "main...HEAD", "--main", "main", "--repo", repo.path])
        #expect(threeDots.exitCode == 2)

        // Ukjent ref skal gi exit 2.
        let unknownRef = try runFate(["gate", "finnes-ikke", "--main", "main", "--repo", repo.path])
        #expect(unknownRef.exitCode == 2)

        // Ukjent --main skal gi exit 2.
        let unknownMain = try runFate(["gate", "main", "--main", "finnes-ikke", "--repo", repo.path])
        #expect(unknownMain.exitCode == 2)

        // Katalog uten git-repo skal gi exit 2.
        let plainDir = FileManager.default.temporaryDirectory.appending(path: "fate-no-git-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: plainDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: plainDir) }
        let noRepo = try runFate(["gate", "main", "--main", "main", "--repo", plainDir.path(percentEncoded: false)])
        #expect(noRepo.exitCode == 2)
    }

    @Test func gitFloorFungererEtterBytteTilGitRunner() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        _ = try repo.commit("init")

        try repo.write("Sources/Bad.swift", "let x = \"\(Self.fakePath())\"\n")
        try repo.git(["add", "Sources/Bad.swift"])
        let blocked = try runFate(["guard", "--git", "staged", "--repo", repo.path])
        #expect(blocked.exitCode == 1)

        try repo.write("Sources/Bad.swift", "let x = \"~/ok\"\n")
        try repo.git(["add", "Sources/Bad.swift"])
        let clean = try runFate(["guard", "--git", "staged", "--repo", repo.path])
        #expect(clean.exitCode == 0)
    }
}
