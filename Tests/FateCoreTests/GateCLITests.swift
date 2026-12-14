import Foundation
import Testing
@testable import FateCore

final class CLIDataBox: @unchecked Sendable {
    var data = Data()
}

/// `fate` fra samme build som testene: katalogen der testbunten ligger. Ingen andre steder prøves,
/// så en gammel binær fra en annen konfigurasjon eller en tidligere build kan ikke bli brukt.
func findFateBinary() throws -> URL {
    let bundle = Bundle(for: CLIDataBox.self)
    let url = bundle.bundleURL.deletingLastPathComponent().appending(path: "fate")
    guard bundle.bundlePath.hasSuffix(".xctest"), FileManager.default.isExecutableFile(atPath: url.path(percentEncoded: false)) else {
        throw NSError(domain: "GateCLITests", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "fant ikke fate ved siden av testbunten (\(bundle.bundlePath)); kjør `swift build` før `swift test`",
        ])
    }
    return url
}

func runProcess(_ exe: String, _ args: [String], cwd: String? = nil, extraEnv: [String: String]? = nil) throws -> (exitCode: Int32, stdout: String, stderr: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: exe)
    p.arguments = args
    if let cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd) }
    p.environment = isolatedTestEnvironment(extraEnv ?? [:])
    let outPipe = Pipe()
    let errPipe = Pipe()
    p.standardInput = FileHandle.nullDevice
    p.standardOutput = outPipe
    p.standardError = errPipe
    try p.run()

    // stderr leses i en egen tråd, ikke i `DispatchQueue.global()`: når mange CLI-tester venter
    // samtidig, kan alle trådene køen har lov til å starte, stå i `wait()`, og da kommer leseren
    // aldri i gang (vranglås).
    let errBox = CLIDataBox()
    let done = DispatchSemaphore(value: 0)
    let reader = Thread {
        errBox.data = errPipe.fileHandleForReading.readDataToEndOfFile()
        done.signal()
    }
    reader.start()
    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
    done.wait()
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

private struct DecodedMergeEnvelope: Decodable {
    struct DataPayload: Decodable {
        let status: String
        let main_branch: String?
        let from_oid: String?
        let to_oid: String?
        let commits_merged: Int?
        let files_changed: Int?
        let block_reason: String?
        let message: String?
        let violations: [GateViolation]
    }
    let schema: String
    let command: String
    let ok: Bool
    let data: DataPayload
}

private final class ClonedGitRepo {
    let dir: URL
    var path: String { dir.path(percentEncoded: false) }

    init(from source: GitTestRepo) throws {
        dir = FileManager.default.temporaryDirectory.appending(path: "fate-clone-\(UUID().uuidString)")
        let res = try runProcess("/usr/bin/env", ["git", "clone", "-q", source.path, dir.path(percentEncoded: false)])
        if res.exitCode != 0 {
            throw NSError(domain: "ClonedGitRepo", code: Int(res.exitCode), userInfo: [
                NSLocalizedDescriptionKey: "git clone feilet: \(res.stderr)",
            ])
        }
        try git(["config", "user.name", "Agent"])
        try git(["config", "user.email", "agent@example.com"])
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
            throw NSError(domain: "ClonedGitRepo", code: Int(res.exitCode), userInfo: [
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

    func remove(_ rel: String) throws {
        try FileManager.default.removeItem(at: dir.appending(path: rel))
    }

    func commit(_ message: String) throws -> String {
        try git(["add", "-A"])
        try git(["commit", "-q", "-m", message])
        return try git(["rev-parse", "HEAD"])
    }
}

@Suite("fate gate og fate merge CLI (Snitt 2–3)", .serialized)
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

    private func runFate(_ args: [String], extraEnv: [String: String]? = nil) throws -> (exitCode: Int32, stdout: String, stderr: String) {
        let bin = try findFateBinary()
        return try runProcess(bin.path(percentEncoded: false), args, extraEnv: extraEnv)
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

    // MARK: - linear-history og fate merge (Snitt 3)

    @Test func gateAvviserMergeCommitFraMainInnIAgentgren() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: false))
        _ = try repo.commit("init")

        try repo.git(["checkout", "-q", "-b", "feat/merged"])
        try repo.write("Sources/Work.swift", "let w = 1\n")
        _ = try repo.commit("agent-arbeid")

        // Mennesket godkjenner T-2 på main.
        try repo.git(["checkout", "-q", "main"])
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: true))
        _ = try repo.commit("menneske godkjenner T-2")

        // Agenten merger main inn i agentgrenen i stedet for å rebase.
        try repo.git(["checkout", "-q", "feat/merged"])
        try repo.git(["merge", "--no-ff", "--no-edit", "main"])
        let mergeOID = try repo.git(["rev-parse", "HEAD"])

        let res = try runFate(["gate", "feat/merged", "--main", "main", "--repo", repo.path, "--json"])
        #expect(res.exitCode == 1)
        let env = try JSONDecoder().decode(DecodedGateEnvelope.self, from: Data(res.stdout.utf8))
        #expect(!env.ok)
        #expect(env.data.violations.count == 1)
        #expect(env.data.violations[0].rule == .linearHistory)
        #expect(env.data.violations[0].commit == CommitOID(mergeOID))
        #expect(env.data.violations[0].message == "agentgrenen må være lineær; rebase på hovedgrenen")
    }

    /// En merge-commit legger til to filer med maskinstier, `é.txt` med U+00E9 og `é.txt` med U+0065 U+0301.
    /// Git ser to stier, men `String` sammenligner etter kanonisk ekvivalens. Nettodiffen melder
    /// `no-machine-paths` for den første og hopper over den andre, som en sti den allerede har meldt.
    /// Testen låser oppførselen på master `7bb0bb5`, ikke om den er riktig (#48).
    @Test func kanoniskLikeStierINettodiffenMeldesÉnGang() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        let first = try repo.commit("init")
        try repo.write("Notes.md", "hovedgrenen\n")
        let main = try repo.commit("hovedgrenen går videre")

        // Stiene legges rett i indeksen som bytes, så verken testkoden eller filsystemet normaliserer dem.
        let temp = FileManager.default.temporaryDirectory.appending(path: "fate-nfc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let blob = temp.appending(path: "blob")
        try Data("let p = \"\(Self.fakePath())\"\n".utf8).write(to: blob)
        let oid = try repo.git(["hash-object", "-w", blob.path(percentEncoded: false)])
        let precomposed: [UInt8] = [0xC3, 0xA9] + Array(".txt".utf8)
        let decomposed: [UInt8] = [0x65, 0xCC, 0x81] + Array(".txt".utf8)
        var info = Data()
        for path in [precomposed, decomposed] {
            info += Data("100644 \(oid)\t".utf8) + Data(path) + Data([0])
        }
        let infoFile = temp.appending(path: "index-info")
        try info.write(to: infoFile)
        let update = try runProcess("/bin/sh", [
            "-c", "git -C \"$1\" update-index -z --index-info < \"$2\"",
            "sh", repo.path, infoFile.path(percentEncoded: false),
        ])
        #expect(update.exitCode == 0, "stderr: \(update.stderr)")
        let tree = try repo.git(["write-tree"])
        let merge = try repo.git(["commit-tree", tree, "-p", main, "-p", first, "-m", "merge med to stier"])
        try repo.git(["update-ref", "refs/heads/feat/nfc", merge])

        // To oppføringer i commiten, sammenlignet som bytes og sortert etter bytes. Med `-z` siterer ikke git stiene, uansett
        // `core.quotePath`. Utdataene er gyldig UTF-8, så `utf8` gir bytene git skrev.
        let listing = try repo.git(["ls-tree", "-z", "--name-only", merge])
        let entries = Array(listing.utf8).split(separator: 0).map(Array.init)
        #expect(entries == [Array("Notes.md".utf8), decomposed, Array("plan".utf8), precomposed])

        let res = try runFate(["gate", "feat/nfc", "--main", "main", "--repo", repo.path, "--json"])
        #expect(res.exitCode == 1, "stdout: \(res.stdout)")
        let env = try JSONDecoder().decode(DecodedGateEnvelope.self, from: Data(res.stdout.utf8))
        #expect(env.data.violations.map(\.rule.id) == ["linear-history", "no-machine-paths"])
    }

    @Test func mergeE2EMedSeparatKloneLovligOgAvvisning() throws {
        let mainRepo = try GitTestRepo()
        try mainRepo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try mainRepo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: false))
        try mainRepo.write("plan/03-c.md", Self.nodeText(id: "T-3", status: "backlog", approved: false))
        let initialMain = try mainRepo.commit("init")

        let clone = try ClonedGitRepo(from: mainRepo)

        // 1. Lovlig arbeid i separat klone -> fate merge --from fast-forwarder main.
        try clone.git(["checkout", "-q", "-b", "feat/ok"])
        try clone.write("Sources/Ok.swift", "let ok = true\n")
        let okHead = try clone.commit("lovlig arbeid")

        let okRes = try runFate(["merge", "feat/ok", "--from", clone.path, "--repo", mainRepo.path, "--json"])
        #expect(okRes.exitCode == 0, "stderr: \(okRes.stderr)\nstdout: \(okRes.stdout)")
        let okEnv = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(okRes.stdout.utf8))
        #expect(okEnv.ok)
        #expect(okEnv.data.status == "merged")
        #expect(okEnv.data.main_branch == "main")
        #expect(okEnv.data.from_oid == initialMain)
        #expect(okEnv.data.to_oid == okHead)
        #expect(try mainRepo.git(["rev-parse", "HEAD"]) == okHead)
        #expect(try mainRepo.git(["rev-parse", "refs/fate/incoming/feat/ok"]) == okHead)
        #expect(FileManager.default.fileExists(atPath: mainRepo.path + "/Sources/Ok.swift"))

        // 2. Regelbrudd i separat klone -> avvises uten å røre main.
        try clone.git(["checkout", "-q", "-b", "feat/bad"])
        try clone.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "done", approved: true))
        try clone.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: true))
        try clone.remove("plan/03-c.md")
        try clone.write("Sources/Bad.swift", "let p = \"\(Self.fakePath())\"\n")
        _ = try clone.commit("alle brudd")

        let badRes = try runFate(["merge", "feat/bad", "--from", clone.path, "--repo", mainRepo.path, "--json"])
        #expect(badRes.exitCode == 1)
        let badEnv = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(badRes.stdout.utf8))
        #expect(!badEnv.ok)
        #expect(badEnv.data.status == "rejected")
        let rules = Set(badEnv.data.violations.map(\.rule))
        #expect(rules.contains(.protectDone))
        #expect(rules.contains(.protectApproved))
        #expect(rules.contains(.planDeleted))
        #expect(rules.contains(.noMachinePaths))
        // Hovedgrenen må være helt urørt.
        #expect(try mainRepo.git(["rev-parse", "HEAD"]) == okHead)
    }

    @Test func mergeE2EMedHovedgrenSomHarGattVidereOgRebase() throws {
        let mainRepo = try GitTestRepo()
        try mainRepo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try mainRepo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: false))
        try mainRepo.write("plan/03-c.md", Self.nodeText(id: "T-3", status: "active", approved: true))
        _ = try mainRepo.commit("init")

        let clone = try ClonedGitRepo(from: mainRepo)
        try clone.git(["checkout", "-q", "-b", "feat/work"])
        try clone.write("Sources/Work1.swift", "let step = 1\n")
        _ = try clone.commit("arbeid 1")

        // A. Ny godkjenning på main -> blokkert før rebase (not-fast-forward), OK etter rebase.
        try mainRepo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: true))
        let mainAfterApprove = try mainRepo.commit("menneske godkjenner T-2")

        let beforeRebase = try runFate(["merge", "feat/work", "--from", clone.path, "--repo", mainRepo.path, "--json"])
        #expect(beforeRebase.exitCode == 1)
        let blockedEnv = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(beforeRebase.stdout.utf8))
        #expect(blockedEnv.data.status == "blocked")
        #expect(blockedEnv.data.block_reason == "not-fast-forward")
        #expect(try mainRepo.git(["rev-parse", "HEAD"]) == mainAfterApprove)

        try clone.git(["fetch", "-q", "origin"])
        try clone.git(["rebase", "-q", "origin/main"])
        let rebasedWork1 = try clone.git(["rev-parse", "HEAD"])

        let afterApproveRebase = try runFate(["merge", "feat/work", "--from", clone.path, "--repo", mainRepo.path])
        #expect(afterApproveRebase.exitCode == 0, "stderr: \(afterApproveRebase.stderr)")
        #expect(try mainRepo.git(["rev-parse", "HEAD"]) == rebasedWork1)

        // B. Ny done på main -> OK etter rebase når T-1 fortsatt er Executable.
        try clone.git(["checkout", "-q", "-b", "feat/work2"])
        try clone.write("Sources/Work2.swift", "let step = 2\n")
        _ = try clone.commit("arbeid 2")

        try mainRepo.write("plan/03-c.md", Self.nodeText(id: "T-3", status: "done", approved: true))
        _ = try mainRepo.commit("menneske setter T-3 done")

        try clone.git(["fetch", "-q", "origin"])
        try clone.git(["rebase", "-q", "origin/main"])
        let rebasedWork2 = try clone.git(["rev-parse", "HEAD"])

        let afterDoneRebase = try runFate(["merge", "feat/work2", "--from", clone.path, "--repo", mainRepo.path])
        #expect(afterDoneRebase.exitCode == 0, "stderr: \(afterDoneRebase.stderr)")
        #expect(try mainRepo.git(["rev-parse", "HEAD"]) == rebasedWork2)

        // C. Tilbakekalt godkjenning på main -> avvises etter rebase uten å røre main.
        try clone.git(["checkout", "-q", "-b", "feat/work3"])
        try clone.write("Sources/Work3.swift", "let step = 3\n")
        _ = try clone.commit("arbeid 3")

        try mainRepo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "paused", approved: false))
        try mainRepo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: false))
        let mainAfterRevoke = try mainRepo.commit("menneske tilbakekaller alle")

        try clone.git(["fetch", "-q", "origin"])
        try clone.git(["rebase", "-q", "origin/main"])

        let afterRevokeRebase = try runFate(["merge", "feat/work3", "--from", clone.path, "--repo", mainRepo.path, "--json"])
        #expect(afterRevokeRebase.exitCode == 1)
        let revokedEnv = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(afterRevokeRebase.stdout.utf8))
        #expect(!revokedEnv.ok)
        #expect(revokedEnv.data.status == "rejected")
        #expect(revokedEnv.data.violations.contains { $0.rule == .executableNode })
        #expect(try mainRepo.git(["rev-parse", "HEAD"]) == mainAfterRevoke)
    }

    @Test func mergeBlokkererSkittentArbeidstreDetachedHeadOgStotterLokalGren() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        let mainOID = try repo.commit("init")

        try repo.git(["checkout", "-q", "-b", "feat/local"])
        try repo.write("Sources/Local.swift", "let local = true\n")
        let localOID = try repo.commit("lokalt arbeid")

        try repo.git(["checkout", "-q", "main"])

        // 1. Skittent arbeidstre blokkeres.
        try repo.write("untracked.txt", "skitt\n")
        let dirty = try runFate(["merge", "feat/local", "--repo", repo.path, "--json"])
        #expect(dirty.exitCode == 1)
        let dirtyEnv = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(dirty.stdout.utf8))
        #expect(dirtyEnv.data.block_reason == "dirty-working-tree")
        #expect(try repo.git(["rev-parse", "HEAD"]) == mainOID)
        try FileManager.default.removeItem(atPath: repo.path + "/untracked.txt")

        // 2. Detached HEAD blokkeres.
        try repo.git(["checkout", "-q", "--detach", mainOID])
        let detached = try runFate(["merge", "feat/local", "--repo", repo.path, "--json"])
        #expect(detached.exitCode == 1)
        let detachedEnv = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(detached.stdout.utf8))
        #expect(detachedEnv.data.block_reason == "detached-head")
        #expect(try repo.git(["rev-parse", "HEAD"]) == mainOID)

        // 3. Tilbake på main: lokal gren uten --from fast-forwardes.
        try repo.git(["checkout", "-q", "main"])
        let ok = try runFate(["merge", "feat/local", "--repo", repo.path])
        #expect(ok.exitCode == 0, "stderr: \(ok.stderr)")
        #expect(ok.stdout.hasPrefix("MERGED  main:"))
        #expect(try repo.git(["rev-parse", "HEAD"]) == localOID)

        // 4. Bruksfeil gir exit 2.
        let usageErr = try runFate(["merge", "--repo", repo.path])
        #expect(usageErr.exitCode == 2)
    }

    // MARK: - samme gren og ingenting å merge (FOM-20 snitt 1)

    @Test func mergeBlokkererGrenenSomErSjekketUt() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        _ = try repo.commit("init")
        let clone = try ClonedGitRepo(from: repo)

        try repo.git(["checkout", "-q", "-b", "feat/same"])
        try repo.write("Sources/Same.swift", "let same = true\n")
        let sameOID = try repo.commit("arbeid på agentgrenen")

        // 1. Lokal gren: agentgrenen selv er sjekket ut.
        let text = try runFate(["merge", "feat/same", "--repo", repo.path])
        #expect(text.exitCode == 1, "stdout: \(text.stdout)")
        #expect(text.stdout.hasPrefix("BLOKKERT [same-branch]"))
        #expect(text.stdout.contains("hovedgrenen"))
        #expect(!text.stdout.contains("MERGED"))

        let json = try runFate(["merge", "feat/same", "--repo", repo.path, "--json"])
        #expect(json.exitCode == 1)
        let env = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(json.stdout.utf8))
        #expect(!env.ok)
        #expect(env.data.status == "blocked")
        #expect(env.data.block_reason == "same-branch")
        #expect(try repo.git(["rev-parse", "HEAD"]) == sameOID)

        // 2. --from: grenen i klonen har samme navn som grenen som er sjekket ut.
        try clone.git(["checkout", "-q", "-b", "feat/same"])
        try clone.write("Sources/Other.swift", "let other = true\n")
        _ = try clone.commit("arbeid i klonen")

        let fromText = try runFate(["merge", "feat/same", "--from", clone.path, "--repo", repo.path])
        #expect(fromText.exitCode == 1, "stdout: \(fromText.stdout)")
        #expect(fromText.stdout.hasPrefix("BLOKKERT [same-branch]"))

        let fromJSON = try runFate(["merge", "feat/same", "--from", clone.path, "--repo", repo.path, "--json"])
        #expect(fromJSON.exitCode == 1)
        let fromEnv = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(fromJSON.stdout.utf8))
        #expect(fromEnv.data.status == "blocked")
        #expect(fromEnv.data.block_reason == "same-branch")
        #expect(try repo.git(["rev-parse", "HEAD"]) == sameOID)
        #expect(try repo.git(["branch", "--show-current"]) == "feat/same")
    }

    @Test func sammeGrenGjelderFulltRefNavnOgHovedgrenenSelv() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        let mainOID = try repo.commit("init")

        // 1. `fate merge main` med main sjekket ut: meldingen forutsetter ikke at en annen gren er hovedgrenen.
        let main = try runFate(["merge", "main", "--repo", repo.path])
        #expect(main.exitCode == 1, "stdout: \(main.stdout)")
        #expect(main.stdout.hasPrefix("BLOKKERT [same-branch]"))
        #expect(!main.stdout.contains("sjekk ut hovedgrenen før"))
        #expect(main.stdout.contains("grenen som er sjekket ut"))

        // 2. Fullt ref-navn til grenen som er sjekket ut.
        try repo.git(["checkout", "-q", "-b", "feat/same"])
        try repo.write("Sources/Same.swift", "let same = true\n")
        let sameOID = try repo.commit("arbeid")
        let full = try runFate(["merge", "refs/heads/feat/same", "--repo", repo.path, "--json"])
        #expect(full.exitCode == 1)
        let env = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(full.stdout.utf8))
        #expect(env.data.block_reason == "same-branch")
        #expect(try repo.git(["rev-parse", "HEAD"]) == sameOID)
        #expect(try repo.git(["rev-parse", "main"]) == mainOID)
    }

    @Test func mergeBlokkererNarIngentingErAMerge() throws {
        // Planen er ugyldig, så `fate gate` avviser også et tomt spenn. Grunnen må likevel
        // være nothing-to-merge: sjekken kommer før gate.
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", "---\nid: T-1\nuavsluttet\n")
        let mainOID = try repo.commit("init")
        try repo.git(["branch", "feat/even"])

        let gate = try runFate(["gate", "feat/even", "--main", "main", "--repo", repo.path])
        #expect(gate.exitCode == 1, "gate skal avvise her, ellers viser ikke testen rekkefølgen")

        // 1. Lokal gren som peker på samme commit som hovedgrenen.
        let text = try runFate(["merge", "feat/even", "--repo", repo.path])
        #expect(text.exitCode == 1, "stdout: \(text.stdout)")
        #expect(text.stdout.hasPrefix("BLOKKERT [nothing-to-merge]"))
        #expect(!text.stdout.contains("MERGED"))

        let json = try runFate(["merge", "feat/even", "--repo", repo.path, "--json"])
        #expect(json.exitCode == 1)
        let env = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(json.stdout.utf8))
        #expect(!env.ok)
        #expect(env.data.status == "blocked")
        #expect(env.data.block_reason == "nothing-to-merge")
        #expect(env.data.violations.isEmpty)
        #expect(try repo.git(["rev-parse", "HEAD"]) == mainOID)

        // 2. --from: grenen i klonen har ingen commits utover hovedgrenen.
        let clone = try ClonedGitRepo(from: repo)
        try clone.git(["checkout", "-q", "-b", "feat/clone-even"])

        let fromText = try runFate(["merge", "feat/clone-even", "--from", clone.path, "--repo", repo.path])
        #expect(fromText.exitCode == 1, "stdout: \(fromText.stdout)")
        #expect(fromText.stdout.hasPrefix("BLOKKERT [nothing-to-merge]"))

        let fromJSON = try runFate(["merge", "feat/clone-even", "--from", clone.path, "--repo", repo.path, "--json"])
        #expect(fromJSON.exitCode == 1)
        let fromEnv = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(fromJSON.stdout.utf8))
        #expect(fromEnv.data.status == "blocked")
        #expect(fromEnv.data.block_reason == "nothing-to-merge")
        #expect(try repo.git(["rev-parse", "HEAD"]) == mainOID)
    }

    @Test func mergeBlokkererGrenSomAlleredeErIHovedgrenen() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        _ = try repo.commit("init")

        // feat/old merges inn, og hovedgrenen får en commit etterpå (som når status: done committes).
        try repo.git(["checkout", "-q", "-b", "feat/old"])
        try repo.write("Sources/Old.swift", "let old = true\n")
        _ = try repo.commit("gammelt arbeid")
        try repo.git(["checkout", "-q", "main"])
        try repo.git(["merge", "-q", "--ff-only", "feat/old"])
        try repo.write("Notes.md", "etter merge\n")
        let mainOID = try repo.commit("hovedgrenen går videre")

        let text = try runFate(["merge", "feat/old", "--repo", repo.path])
        #expect(text.exitCode == 1, "stdout: \(text.stdout)")
        #expect(text.stdout.hasPrefix("BLOKKERT [nothing-to-merge]"))
        #expect(!text.stdout.contains("rebase"))

        let json = try runFate(["merge", "feat/old", "--repo", repo.path, "--json"])
        #expect(json.exitCode == 1)
        let env = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(json.stdout.utf8))
        #expect(env.data.status == "blocked")
        #expect(env.data.block_reason == "nothing-to-merge")
        #expect(try repo.git(["rev-parse", "HEAD"]) == mainOID)
    }

    // MARK: - fate merge med brudd på fate-innhold (FOM-30 snitt 1)

    /// En fate-agentgren med brudd på fate-innhold, bygd av eksemplene som `fate gate` testes med.
    enum ContentBreach: String, CaseIterable, Sendable {
        /// `invalid/CB4-control-own-edit`: agenten kontrollerer tekst den selv har endret.
        case cb
        /// `valid/gate-agent-control` med et felt typen ikke har i TX-6 på `head`: består CB0–CB5, men
        /// bryter CF1 i kontrollen av `head`.
        case head

        var rules: [String] {
            switch self {
            case .cb: ["CB4"]
            case .head: ["CF1"]
            }
        }

        func make() throws -> GateExampleRepo {
            switch self {
            case .cb:
                return try GateExampleRepo.make("invalid/CB4-control-own-edit")
            case .head:
                return try GateExampleRepo.make("valid/gate-agent-control") { repo in
                    try ContentGateExampleTests.replace(repo, "tekster/TX-6.md", "chain: beta\n", "chain: beta\nukjent: x\n")
                }
            }
        }
    }

    /// `fate merge` avviser grenen med de samme reglene som `fate gate`, med exit 1, og hovedgrenen og
    /// arbeidstreet er urørt.
    @Test(arguments: ContentBreach.allCases)
    func mergeAvviserGrenMedBruddPåFateInnholdOgRørerIkkeHovedgrenen(_ breach: ContentBreach) throws {
        let repo = try breach.make()
        try repo.git(["checkout", "-q", "main"])
        let mainBefore = try repo.git(["rev-parse", "main"])
        let branchBefore = try repo.git(["rev-parse", GateExampleRepo.branch])

        let res = try runFate(["merge", GateExampleRepo.branch, "--repo", repo.path, "--json"])
        #expect(res.exitCode == 1, "\(breach): \(res.stdout)\(res.stderr)")
        let env = try JSONDecoder().decode(DecodedMergeEnvelope.self, from: Data(res.stdout.utf8))
        #expect(!env.ok, "\(breach)")
        #expect(env.data.status == "rejected", "\(breach): \(res.stdout)")
        #expect(env.data.violations.map(\.rule.id) == breach.rules, "\(breach): \(res.stdout)")

        #expect(try repo.git(["rev-parse", "main"]) == mainBefore, "\(breach)")
        #expect(try repo.git(["rev-parse", "HEAD"]) == mainBefore, "\(breach)")
        #expect(try repo.git(["symbolic-ref", "HEAD"]) == "refs/heads/main", "\(breach)")
        #expect(try repo.git(["status", "--porcelain"]).isEmpty, "\(breach)")
        #expect(try repo.git(["rev-parse", GateExampleRepo.branch]) == branchBefore, "\(breach)")
    }

    // MARK: - pre-merge-commit og GIT_DIR-rensing (FOM-17 Snitt 2)

    @Test func preMergeCommitHookGodtarLovligOgAvviserUlovligMerge() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: false))
        _ = try repo.commit("init")

        // Installer den ekte pool-hooken i .githooks/pre-merge-commit.
        let hookSrc = readText(repoRoot.appending(path: "pool/git-hooks/pre-merge-commit"))
        try repo.write(".githooks/pre-merge-commit", hookSrc)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: repo.path + "/.githooks/pre-merge-commit"
        )
        try repo.git(["config", "--local", "core.hooksPath", ".githooks"])
        let fateBin = try findFateBinary().path(percentEncoded: false)

        // 1. Lovlig gren -> git merge --no-ff passerer pre-merge-commit.
        try repo.git(["checkout", "-q", "-b", "feat/ok"])
        try repo.write("Sources/Ok.swift", "let ok = true\n")
        _ = try repo.commit("lovlig kode")

        try repo.git(["checkout", "-q", "main"])
        let mainBeforeOk = try repo.git(["rev-parse", "HEAD"])
        let okMerge = try runProcess(
            "/usr/bin/env",
            ["git", "-C", repo.path, "merge", "--no-ff", "--no-edit", "feat/ok"],
            extraEnv: ["FATE_BIN": fateBin]
        )
        #expect(okMerge.exitCode == 0, "stdout: \(okMerge.stdout)\nstderr: \(okMerge.stderr)")
        let mainAfterOk = try repo.git(["rev-parse", "HEAD"])
        #expect(mainAfterOk != mainBeforeOk)
        #expect(FileManager.default.fileExists(atPath: repo.path + "/Sources/Ok.swift"))

        // 2. Ulovlig gren (approved endret) -> pre-merge-commit avviser mergen.
        try repo.git(["checkout", "-q", "-b", "feat/bad"])
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: true))
        _ = try repo.commit("ugyldig approved")

        try repo.git(["checkout", "-q", "main"])
        let badMerge = try runProcess(
            "/usr/bin/env",
            ["git", "-C", repo.path, "merge", "--no-ff", "--no-edit", "feat/bad"],
            extraEnv: ["FATE_BIN": fateBin]
        )
        #expect(badMerge.exitCode != 0)
        #expect(try repo.git(["rev-parse", "HEAD"]) == mainAfterOk)
        #expect((badMerge.stdout + badMerge.stderr).contains("protect-approved"))
        try repo.git(["merge", "--abort"])

        // 3. Manglende fate -> feiler lukket og stopper mergen.
        try repo.git(["checkout", "-q", "-b", "feat/ok2"])
        try repo.write("Sources/Ok2.swift", "let ok2 = true\n")
        _ = try repo.commit("lovlig kode 2")
        try repo.git(["checkout", "-q", "main"])
        let failClosed = try runProcess(
            "/usr/bin/env",
            ["git", "-C", repo.path, "merge", "--no-ff", "--no-edit", "feat/ok2"],
            extraEnv: ["FATE_BIN": "/finnes-ikke/fate"]
        )
        #expect(failClosed.exitCode != 0)
        #expect(failClosed.stderr.contains("finnes ikke"))
        #expect(try repo.git(["rev-parse", "HEAD"]) == mainAfterOk)
        try repo.git(["merge", "--abort"])
    }

    @Test func preCommitAvviserUlovligGrenEtterKonfliktmerge() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: false))
        try repo.write("Sources/Shared.swift", "let v = \"base\"\n")
        _ = try repo.commit("init")

        // Installer begge git-hookene fra poolen.
        for hook in ["pre-commit", "pre-merge-commit"] {
            let src = readText(repoRoot.appending(path: "pool/git-hooks/\(hook)"))
            try repo.write(".githooks/\(hook)", src)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755],
                ofItemAtPath: repo.path + "/.githooks/\(hook)"
            )
        }
        try repo.git(["config", "--local", "core.hooksPath", ".githooks"])
        let fateBin = try findFateBinary().path(percentEncoded: false)

        // Agentgrenen endrer Shared.swift (gir konflikt) og setter ulovlig approved: true på T-2.
        try repo.git(["checkout", "-q", "-b", "feat/conflict-bad"])
        try repo.write("Sources/Shared.swift", "let v = \"agent\"\n")
        try repo.write("plan/02-b.md", Self.nodeText(id: "T-2", status: "backlog", approved: true))
        try repo.git(["add", "-A"])
        // Bypass pre-commit på agentgrenen for å simulere en commit laget i agentens klone.
        try repo.git(["commit", "-q", "--no-verify", "-m", "agent med ulovlig approved"])

        // Mennesket endrer Shared.swift på main for å fremprovosere en ekte merge-konflikt.
        try repo.git(["checkout", "-q", "main"])
        try repo.write("Sources/Shared.swift", "let v = \"main\"\n")
        try repo.git(["add", "Sources/Shared.swift"])
        try repo.git(["commit", "-q", "--no-verify", "-m", "main-endring"])
        let mainBefore = try repo.git(["rev-parse", "HEAD"])

        // git merge --no-ff stopper i konflikt (pre-merge-commit kjører ikke).
        let conflicted = try runProcess(
            "/usr/bin/env",
            ["git", "-C", repo.path, "merge", "--no-ff", "--no-edit", "feat/conflict-bad"],
            extraEnv: ["FATE_BIN": fateBin]
        )
        #expect(conflicted.exitCode != 0)

        // Konflikten løses for hånd og avsluttes med git commit -> pre-commit kjører fate gate på MERGE_HEAD.
        try repo.write("Sources/Shared.swift", "let v = \"resolved\"\n")
        try repo.git(["add", "Sources/Shared.swift"])
        let commitRes = try runProcess(
            "/usr/bin/env",
            ["git", "-C", repo.path, "commit", "--no-edit"],
            extraEnv: ["FATE_BIN": fateBin]
        )
        #expect(commitRes.exitCode != 0)
        #expect((commitRes.stdout + commitRes.stderr).contains("protect-approved"))
        #expect(try repo.git(["rev-parse", "HEAD"]) == mainBefore)
        try repo.git(["merge", "--abort"])
    }

    // MARK: - pre-commit med hookens index (FOM-19 Snitt 1, F1)

    /// Repo med pool-hooken `pre-commit` installert og én ren commit med `plan/` og `Sources/A.swift`.
    private func repoMedPreCommitHook() throws -> (repo: GitTestRepo, fateBin: String, head: String) {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.write("Sources/A.swift", "let p = \"~/ok\"\n")
        let src = readText(repoRoot.appending(path: "pool/git-hooks/pre-commit"))
        try repo.write(".githooks/pre-commit", src)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: repo.path + "/.githooks/pre-commit"
        )
        try repo.git(["config", "--local", "core.hooksPath", ".githooks"])
        let fateBin = try findFateBinary().path(percentEncoded: false)
        try repo.git(["add", "plan/01-a.md", "Sources/A.swift", ".githooks/pre-commit"])
        let initial = try runProcess(
            "/usr/bin/env",
            ["git", "-C", repo.path, "commit", "-q", "-m", "init"],
            extraEnv: ["FATE_BIN": fateBin]
        )
        #expect(initial.exitCode == 0, "stderr: \(initial.stderr)")
        return (repo, fateBin, try repo.git(["rev-parse", "HEAD"]))
    }

    @Test func preCommitStopperMaskinstiVedCommitMedDashA() throws {
        let (repo, fateBin, head) = try repoMedPreCommitHook()
        // Endringen er ikke staget: `git commit -a` bygger en egen index som hooken får i GIT_INDEX_FILE.
        try repo.write("Sources/A.swift", "let p = \"\(Self.fakePath())\"\n")
        let res = try runProcess(
            "/usr/bin/env",
            ["git", "-C", repo.path, "commit", "-a", "-q", "-m", "lekker maskinsti"],
            extraEnv: ["FATE_BIN": fateBin]
        )
        #expect(res.exitCode != 0, "stdout: \(res.stdout)\nstderr: \(res.stderr)")
        #expect(res.stderr.contains("no-machine-paths"), "stderr: \(res.stderr)")
        #expect(try repo.git(["rev-parse", "HEAD"]) == head)
    }

    @Test func preCommitStopperMaskinstiVedCommitMedSti() throws {
        let (repo, fateBin, head) = try repoMedPreCommitHook()
        // `git commit <sti>` bruker en midlertidig index; `.git/index` har fortsatt den rene versjonen.
        try repo.write("Sources/A.swift", "let p = \"\(Self.fakePath())\"\n")
        let res = try runProcess(
            "/usr/bin/env",
            ["git", "-C", repo.path, "commit", "-q", "-m", "lekker maskinsti", "--", "Sources/A.swift"],
            extraEnv: ["FATE_BIN": fateBin]
        )
        #expect(res.exitCode != 0, "stdout: \(res.stdout)\nstderr: \(res.stderr)")
        #expect(res.stderr.contains("no-machine-paths"), "stderr: \(res.stderr)")
        #expect(try repo.git(["rev-parse", "HEAD"]) == head)
    }

    // MARK: - git-gulvet feiler lukket og kjenner igjen undermoduler (FOM-19 Snitt 1, R1)

    @Test func gitFloorFeilerLukketNarStagetBlobIkkeKanLeses() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.git(["add", "plan/01-a.md"])
        try repo.git(["commit", "-q", "-m", "init"])
        // En index-oppføring som peker på en blob som ikke finnes i objektdatabasen.
        let missing = String(repeating: "ab", count: 20)
        try repo.git(["update-index", "--add", "--cacheinfo", "100644,\(missing),Sources/Borte.swift"])
        let res = try runFate(["guard", "--git", "staged", "--repo", repo.path])
        #expect(res.exitCode == 2, "stderr: \(res.stderr)")
        #expect(res.stderr.contains("Sources/Borte.swift"), "stderr: \(res.stderr)")
    }

    @Test func gitFloorHopperOverUndermodulMenSjekkerResten() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.git(["add", "plan/01-a.md"])
        try repo.git(["commit", "-q", "-m", "init"])
        // Gitlink til en commit som ikke finnes her, slik en undermodul står i indexen.
        let submoduleCommit = String(repeating: "cd", count: 20)
        try repo.git(["update-index", "--add", "--cacheinfo", "160000,\(submoduleCommit),vendor/lib"])
        let onlyGitlink = try runFate(["guard", "--git", "staged", "--repo", repo.path])
        #expect(onlyGitlink.exitCode == 0, "stderr: \(onlyGitlink.stderr)")

        try repo.write("Sources/Bad.swift", "let x = \"\(Self.fakePath())\"\n")
        try repo.git(["add", "Sources/Bad.swift"])
        let staged = try runFate(["guard", "--git", "staged", "--repo", repo.path])
        #expect(staged.exitCode == 1, "stderr: \(staged.stderr)")

        let tracked = try runFate(["guard", "--git", "tracked", "--repo", repo.path])
        #expect(tracked.exitCode == 1, "stderr: \(tracked.stderr)")
        #expect(!tracked.stderr.contains("vendor/lib"), "stderr: \(tracked.stderr)")
    }

    @Test func gitFloorTrackedLeserSymlenkemaletOgHopperOverSlettetFil() throws {
        let repo = try GitTestRepo()
        try repo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        try repo.write("Sources/Slettes.swift", "let s = 1\n")
        try FileManager.default.createSymbolicLink(atPath: repo.path + "/lenke", withDestinationPath: "plan")
        try repo.git(["add", "plan/01-a.md", "Sources/Slettes.swift", "lenke"])
        try repo.git(["commit", "-q", "-m", "init"])
        // Slettet i arbeidstreet, men fortsatt sporet: ingenting å vurdere.
        try FileManager.default.removeItem(atPath: repo.path + "/Sources/Slettes.swift")
        let res = try runFate(["guard", "--git", "tracked", "--repo", repo.path])
        #expect(res.exitCode == 0, "stderr: \(res.stderr)")
    }

    // MARK: - arvet GIT_INDEX_FILE må høre til målrepoet (FOM-19 Snitt 1, revisorfunn 2)

    /// Repo med én commit og en staget maskinsti i `Sources/Bad.swift`.
    private func repoMedStagetMaskinsti() throws -> GitTestRepo {
        let repo = try GitTestRepo()
        try repo.write("README.md", "hei\n")
        try repo.git(["add", "README.md"])
        try repo.git(["commit", "-q", "-m", "init"])
        try repo.write("Sources/Bad.swift", "let x = \"\(Self.fakePath())\"\n")
        try repo.git(["add", "Sources/Bad.swift"])
        return repo
    }

    @Test func gitFloorFeilerLukketNarArvetIndexMangler() throws {
        let repo = try repoMedStagetMaskinsti()
        let res = try runFate(["guard", "--git", "staged", "--repo", repo.path],
                              extraEnv: ["GIT_INDEX_FILE": repo.path + "/.git/finnes-ikke-index"])
        #expect(res.exitCode == 2, "stderr: \(res.stderr)")
    }

    @Test func gitFloorFeilerLukketNarArvetIndexHorerTilEtAnnetRepo() throws {
        let other = try GitTestRepo()
        try other.write("README.md", "hei\n")
        try other.git(["add", "README.md"])
        try other.git(["commit", "-q", "-m", "init"])
        let repo = try repoMedStagetMaskinsti()
        let res = try runFate(["guard", "--git", "staged", "--repo", repo.path],
                              extraEnv: ["GIT_INDEX_FILE": other.path + "/.git/index"])
        #expect(res.exitCode == 2, "stderr: \(res.stderr)")
    }

    @Test func gitFloorLoserRelativIndexMotCwdIkkeMotRepo() throws {
        let other = try GitTestRepo()
        try other.write("README.md", "hei\n")
        try other.git(["add", "README.md"])
        try other.git(["commit", "-q", "-m", "init"])
        let repo = try repoMedStagetMaskinsti()
        let fate = try findFateBinary().path(percentEncoded: false)
        let args = ["guard", "--git", "staged", "--repo", repo.path]

        // Relativ sti fra et annet repo som cwd peker på det repoets index: avvises.
        let foreign = try runProcess(fate, args, cwd: other.path, extraEnv: ["GIT_INDEX_FILE": ".git/index"])
        #expect(foreign.exitCode == 2, "stderr: \(foreign.stderr)")

        // Samme relative sti med målrepoet som cwd er målrepoets egen index: maskinstien stoppes.
        let own = try runProcess(fate, args, cwd: repo.path, extraEnv: ["GIT_INDEX_FILE": ".git/index"])
        #expect(own.exitCode == 1, "stderr: \(own.stderr)")
    }

    @Test func preCommitMedDashAIWorktreeGodtarRenOgStopperMaskinsti() throws {
        let (repo, fateBin, _) = try repoMedPreCommitHook()
        let wt = FileManager.default.temporaryDirectory.appending(path: "fate-wt-\(UUID().uuidString)").path(percentEncoded: false)
        defer { try? FileManager.default.removeItem(atPath: wt) }
        try repo.git(["worktree", "add", "-q", "-b", "feat/wt", wt])

        // Indexen ligger under .git/worktrees/<navn>; den hører til repoet og skal godtas.
        try Data("let p = \"~/annet\"\n".utf8).write(to: URL(fileURLWithPath: wt + "/Sources/A.swift"))
        let clean = try runProcess("/usr/bin/env", ["git", "-C", wt, "commit", "-a", "-q", "-m", "ren endring"],
                                   extraEnv: ["FATE_BIN": fateBin])
        #expect(clean.exitCode == 0, "stderr: \(clean.stderr)")

        try Data("let p = \"\(Self.fakePath())\"\n".utf8).write(to: URL(fileURLWithPath: wt + "/Sources/A.swift"))
        let leak = try runProcess("/usr/bin/env", ["git", "-C", wt, "commit", "-a", "-q", "-m", "lekker"],
                                  extraEnv: ["FATE_BIN": fateBin])
        #expect(leak.exitCode != 0, "stderr: \(leak.stderr)")
        #expect(leak.stderr.contains("no-machine-paths"), "stderr: \(leak.stderr)")
    }

    // MARK: - fate init leser core.hooksPath (FOM-19 Snitt 1, R8)

    @Test func initSkillerIkkeSattFraSattHooksPath() throws {
        let repo = try GitTestRepo()
        try repo.git(["config", "--local", "--unset", "core.hooksPath"])
        let pool = repoRoot.appending(path: "pool").path(percentEncoded: false)
        let args = ["init", "--profile", "fler-agent", "--pool", pool, "--repo", repo.path, "--json"]

        let first = try runFate(args)
        #expect(first.exitCode == 0, "stderr: \(first.stderr)")
        #expect(first.stdout.contains("\"action\" : \"set\""), "stdout: \(first.stdout)")
        #expect(try repo.git(["config", "--local", "--get", "core.hooksPath"]) == ".githooks")

        let second = try runFate(args + ["--dry-run"])
        #expect(second.exitCode == 0, "stderr: \(second.stderr)")
        #expect(second.stdout.contains("\"action\" : \"unchanged\""), "stdout: \(second.stdout)")
    }

    @Test func gitRunnerIgnorererSattGitDirMiljovariabel() throws {
        let wrongRepo = try GitTestRepo()
        try wrongRepo.write("README.md", "feil repo\n")
        _ = try wrongRepo.commit("feil init")

        let targetRepo = try GitTestRepo()
        try targetRepo.write("plan/01-a.md", Self.nodeText(id: "T-1", status: "active", approved: true))
        _ = try targetRepo.commit("init")
        try targetRepo.git(["checkout", "-q", "-b", "feat/right"])
        try targetRepo.write("Sources/Right.swift", "let right = true\n")
        let rightHead = try targetRepo.commit("riktig arbeid")

        let res = try runFate(
            ["gate", "feat/right", "--main", "main", "--repo", targetRepo.path, "--json"],
            extraEnv: [
                "GIT_DIR": wrongRepo.path + "/.git",
                "GIT_WORK_TREE": wrongRepo.path,
                "GIT_INDEX_FILE": wrongRepo.path + "/.git/index",
                "GIT_OBJECT_DIRECTORY": wrongRepo.path + "/.git/objects",
            ]
        )
        #expect(res.exitCode == 0, "stdout: \(res.stdout)\nstderr: \(res.stderr)")
        let env = try JSONDecoder().decode(DecodedGateEnvelope.self, from: Data(res.stdout.utf8))
        #expect(env.ok)
        #expect(env.data.head_oid == rightHead)
    }
}
