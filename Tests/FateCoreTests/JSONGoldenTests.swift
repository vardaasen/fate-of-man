import Foundation
import Testing
@testable import FateCore

/// FOM-19 Snitt 4: låser `--json`-utdata (og exit-koden) fra kommandoene som bruker typene snittet
/// omstrukturerer (`FileCheck`, `NodeValidation`, `CheckReport`, `InitReport`). `golden`-filene ligger i
/// `Tests/FateCoreTests/Golden/json/` og ble laget med koden fra før omstruktureringen.
///
/// Nye `golden`-filer lages bare med vilje: `FATE_UPDATE_GOLDEN=1 swift test --filter JSONGoldenTests`.
/// En endret `golden`-fil betyr endret JSON-form og må meldes, fordi den berører docs/schema og README.
@Suite("JSON-utdata er uendret (golden)", .serialized)
struct JSONGoldenTests {
    static let goldenDir = repoRoot.appending(path: "Tests/FateCoreTests/Golden/json")
    static let update = ProcessInfo.processInfo.environment["FATE_UPDATE_GOLDEN"] == "1"

    /// Kommandoer mot eksemplene i docs/schema, kjørt fra repo-roten så stiene blir relative.
    static let exampleCases: [(name: String, args: [String])] = [
        ("check-valid-graph-diamond", ["check", "--json", "docs/schema/examples/valid/graph-diamond"]),
        ("check-valid-minimal-backlog", ["check", "--json", "docs/schema/examples/valid/minimal-backlog.md"]),
        ("check-invalid-F-empty-title", ["check", "--json", "docs/schema/examples/invalid/F-empty-title.md"]),
        ("check-invalid-I1-active-unapproved", ["check", "--json", "docs/schema/examples/invalid/I1-active-unapproved.md"]),
        ("check-invalid-G2-missing-dep", ["check", "--json", "docs/schema/examples/invalid/G2-missing-dep"]),
        ("check-invalid-G3-cycle", ["check", "--json", "docs/schema/examples/invalid/G3-cycle"]),
        ("check-invalid-G5-filename-id-mismatch", ["check", "--json", "docs/schema/examples/invalid/G5-filename-id-mismatch"]),
        ("front-valid-graph-diamond", ["front", "--json", "docs/schema/examples/valid/graph-diamond"]),
        ("front-invalid-G3-cycle", ["front", "--json", "docs/schema/examples/invalid/G3-cycle"]),
        ("hasse-valid-graph-diamond", ["hasse", "--json", "docs/schema/examples/valid/graph-diamond"]),
        ("hasse-invalid-G1-duplicate-id", ["hasse", "--json", "docs/schema/examples/invalid/G1-duplicate-id"]),
    ]

    static func compare(_ name: String, exitCode: Int32, stdout: String) throws {
        let actual = "exit: \(exitCode)\n" + stdout
        let url = goldenDir.appending(path: "\(name).json")
        if update {
            try FileManager.default.createDirectory(at: goldenDir, withIntermediateDirectories: true)
            try Data(actual.utf8).write(to: url)
            return
        }
        let expected = try String(contentsOf: url, encoding: .utf8)
        #expect(actual == expected, "\(name): utdata avviker fra golden-filen")
    }

    private func fate(_ args: [String], cwd: String) throws -> (exitCode: Int32, stdout: String, stderr: String) {
        try runProcess(findFateBinary().path(percentEncoded: false), args, cwd: cwd)
    }

    @Test(arguments: exampleCases.map(\.name))
    func eksempel(_ name: String) throws {
        let args = try #require(Self.exampleCases.first { $0.name == name }?.args)
        let res = try fate(args, cwd: repoRoot.path(percentEncoded: false))
        try Self.compare(name, exitCode: res.exitCode, stdout: res.stdout)
    }

    /// `fate content check --json` på eksempler for fate-innhold, kopiert til en midlertidig katalog
    /// med den felles deklarasjonen, og kjørt fra kopien så stiene blir relative.
    static let contentCases: [(name: String, example: String)] = [
        ("content-check-valid-project-basic", "valid/project-basic"),
        ("content-check-invalid-CT3-requirements-unmet", "invalid/CT3-requirements-unmet"),
        ("content-check-invalid-CD1-undeclared-state", "invalid/CD1-undeclared-state"),
    ]

    @Test(arguments: contentCases.map(\.name))
    func innhold(_ name: String) throws {
        let example = try #require(Self.contentCases.first { $0.name == name }?.example)
        let temp = try ContentExamples.copy(contentExamplesDir.appending(path: example), useShared: true)
        let res = try fate(["content", "check", "--json"], cwd: temp.url.appending(path: "project").path(percentEncoded: false))
        try Self.compare(name, exitCode: res.exitCode, stdout: res.stdout)
    }

    /// `fate scan` på et lite repo med én ugyldig node, så både `plan_invalid` og
    /// `diagnostics` er med.
    @Test func scanMedUgyldigPlan() throws {
        let repo = try TempRepo.healthy()
        try repo.write("plan/02-b.md", "---\nid: A-2\ntitle: \"\"\nlevel: tactical\nstatus: backlog\napproved: false\ndepends_on: []\ntools: [\"read\"]\n---\n")
        let res = try fate(["scan", "--json", "."], cwd: repo.path)
        try Self.compare("scan-healthy-with-invalid-node", exitCode: res.exitCode, stdout: res.stdout)
    }

    @Test func scanSunt() throws {
        let repo = try TempRepo.healthy()
        let res = try fate(["scan", "--json", "."], cwd: repo.path)
        try Self.compare("scan-healthy", exitCode: res.exitCode, stdout: res.stdout)
    }

    /// Feilene fra `fate scan` (exit 2) og meldingen på stderr er uendret (D6).
    @Test func scanFeilmeldinger() throws {
        let repo = try TempRepo.healthy()
        let missing = try fate(["scan", "finnes-ikke"], cwd: repo.path)
        #expect(missing.exitCode == 2)
        #expect(missing.stderr == "fate: `finnes-ikke` er ikke en katalog\n")

        // Testmiljøet har ingen FATE_POOL (se isolatedTestEnvironment).
        let noPool = try fate(["scan", "--profile", "lett", "."], cwd: repo.path)
        #expect(noPool.exitCode == 2)
        #expect(noPool.stderr == "fate: --profile lett krever en pool (--pool eller FATE_POOL)\n")

        let pool = repoRoot.appending(path: "pool").path(percentEncoded: false)
        let unknown = try fate(["scan", "--profile", "finnes-ikke", "--pool", pool, "."], cwd: repo.path)
        #expect(unknown.exitCode == 2)
        #expect(unknown.stderr == "fate: ukjent profil `finnes-ikke`; finnes: fler-agent, lett, solo-ux\n")
    }

    /// `fate init --dry-run` i et tomt git-repo og i et der filer finnes fra før (skip) og
    /// `core.hooksPath` peker et annet sted (conflict). Absolutte stier byttes med plassholdere.
    @Test func initTorrkjoring() throws {
        let pool = repoRoot.appending(path: "pool").path(percentEncoded: false)
        func normalized(_ text: String, repo: GitTestRepoForInit) -> String {
            text.replacingOccurrences(of: repo.physicalPath, with: "<REPO>")
                .replacingOccurrences(of: repo.path, with: "<REPO>")
                .replacingOccurrences(of: pool, with: "<POOL>")
        }

        let empty = try GitTestRepoForInit()
        for profile in ["lett", "fler-agent"] {
            let res = try fate(["init", "--profile", profile, "--pool", pool, "--repo", empty.path, "--name", "demo",
                                "--dry-run", "--json"], cwd: empty.path)
            try Self.compare("init-dry-run-\(profile)", exitCode: res.exitCode, stdout: normalized(res.stdout, repo: empty))
        }

        let existing = try GitTestRepoForInit()
        try existing.write("AGENTS.md", "# finnes\n")
        try existing.write(".githooks/pre-commit", "#!/bin/sh\nexit 0\n")
        try existing.git(["config", "--local", "core.hooksPath", "annen-katalog"])
        let res = try fate(["init", "--profile", "fler-agent", "--pool", pool, "--repo", existing.path, "--name", "demo",
                            "--dry-run", "--json"], cwd: existing.path)
        try Self.compare("init-dry-run-skip-and-conflict", exitCode: res.exitCode, stdout: normalized(res.stdout, repo: existing))
    }
}

/// Tomt git-repo for `fate init` (uten hooksPath fra testoppsettet til `GitTestRepo`).
final class GitTestRepoForInit {
    let dir: URL
    var path: String { dir.path(percentEncoded: false) }
    /// `fate init` skriver den fysiske stien (`/private/var/...`).
    var physicalPath: String { (try? PathResolution.physical(path)) ?? path }

    init() throws {
        dir = FileManager.default.temporaryDirectory.appending(path: "fate-init-golden-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try git(["init", "-q", "-b", "main"])
    }

    deinit { try? FileManager.default.removeItem(at: dir) }

    @discardableResult
    func git(_ args: [String]) throws -> String {
        let res = try runProcess("/usr/bin/env", ["git", "-C", path] + args)
        guard res.exitCode == 0 else {
            throw NSError(domain: "GitTestRepoForInit", code: Int(res.exitCode),
                          userInfo: [NSLocalizedDescriptionKey: "git \(args.joined(separator: " ")): \(res.stderr)"])
        }
        return res.stdout
    }

    func write(_ rel: String, _ text: String) throws {
        let url = dir.appending(path: rel)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
}
