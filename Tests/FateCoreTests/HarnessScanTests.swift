import Foundation
import Testing
@testable import FateCore

/// Et sunt repo uten Claude Code-kobling, med valgfri agy-kobling.
func agyRepo(_ hooksJSON: String?, dir: String = ".agents", script: Bool = true, executable: Bool = true) throws -> TempRepo {
    let repo = try TempRepo.healthy()
    try repo.remove(".claude")
    if let hooksJSON { try repo.write("\(dir)/hooks.json", hooksJSON) }
    if script { try repo.write("\(dir)/hooks/fate-guard-agy.sh", "#!/bin/sh\necho '{}'\n", executable: executable) }
    return repo
}

func agyHooks(matcher: String = "edit_file|write_file", command: String = "./hooks/fate-guard-agy.sh", enabled: Bool? = nil) -> String {
    let en = enabled.map { "\"enabled\": \($0), " } ?? ""
    return """
    { "fate-guard": { \(en)"PreToolUse": [ { "matcher": "\(matcher)", "hooks": [ { "type": "command", "command": "\(command)" } ] } ] } }
    """
}

func harness(_ r: ScanReport, _ id: HarnessID) -> HarnessReport { r.harnesses.first { $0.harness == id }! }
func enforcement(_ h: HarnessReport) -> [String] { h.layers.map { "\($0.layer.rawValue) \($0.enforcement.rawValue)" } }

@Suite("Skanner: enforcement per harness")
struct HarnessScanTests {
    @Test func agyFilverktoyErHardPortForHarnessMenMykRegelPaKontrollLagene() throws {
        // Pool-malen dekker edit_file|write_file: gyldig filverktøy-port for agy, men samlet L2–L4 er myk_regel (ADR-005).
        let repo = try agyRepo(readText(repoRoot.appending(path: "pool/hooks/hooks.example.json")))
        let r = try repo.scan()
        #expect(r.ok, "\(r.findings)")
        let agy = harness(r, .agy)
        #expect(agy.wired)
        #expect(enforcement(agy) == ["L2 hard_port", "L3 hard_port", "L4 hard_port"])
        #expect(agy.findings.isEmpty)
        #expect(agy.evidence.allSatisfy { $0.enforcement == .hardPort && $0.coverage == .harness(.agy, .fileTools) })
        #expect(r.layers.map(\.enforcement) == [.mykRegel, .mykRegel, .mykRegel, .mykRegel, .mangler])
    }

    @Test func agyMedSkallDekningErHardPort() throws {
        let repo = try agyRepo(agyHooks(matcher: "edit_file|write_file|run_command"))
        let r = try repo.scan()
        #expect(r.ok, "\(r.findings)")
        let agy = harness(r, .agy)
        #expect(agy.wired)
        #expect(enforcement(agy) == ["L2 hard_port", "L3 hard_port", "L4 hard_port"])
        // Bare agy er koblet: Claude Code og git-gulvet er ikke koblet, og samlet L2–L4 er myk_regel.
        #expect(!harness(r, .claudeCode).wired)
        #expect(enforcement(harness(r, .claudeCode)) == ["L2 myk_regel", "L3 myk_regel", "L4 mangler"])
        #expect(enforcement(harness(r, .git)) == ["L2 mangler", "L3 mangler", "L4 mangler"])
        #expect(r.layers.map(\.enforcement) == [.mykRegel, .mykRegel, .mykRegel, .mykRegel, .mangler])
    }

    @Test func utenKoblingErIngenHarnessHardPort() throws {
        let r = try agyRepo(nil, script: false).scan()
        for h in r.harnesses {
            #expect(!h.wired)
            #expect(!h.layers.contains { $0.enforcement == .hardPort }, "\(h.harness.rawValue)")
        }
    }

    @Test func avslåttHookErFunnOgIngenPort() throws {
        let r = try agyRepo(agyHooks(enabled: false)).scan()
        #expect(!r.ok)
        let agy = harness(r, .agy)
        #expect(!agy.wired && agy.findings.map(\.code) == [.hookDisabled])
    }

    @Test(arguments: ["edit_file", "write_file", "run_command", "edit_.*x"])
    func matcherSomIkkeDekkerAlleVerktøyene(_ matcher: String) throws {
        let r = try agyRepo(agyHooks(matcher: matcher)).scan()
        let agy = harness(r, .agy)
        #expect(!agy.wired && agy.findings.map(\.code) == [.matcherIncomplete])
        #expect(!agy.layers.contains { $0.enforcement == .hardPort })
    }

    @Test(arguments: ["*", "", "edit_file|write_file", "write_file|edit_file|run_command"])
    func matcherSomDekkerAlle(_ matcher: String) throws {
        let agy = harness(try agyRepo(agyHooks(matcher: matcher)).scan(), .agy)
        #expect(agy.wired && agy.findings.isEmpty)
    }

    @Test func manglendeEllerIkkeKjørbartSkript() throws {
        let missing = harness(try agyRepo(agyHooks(), script: false).scan(), .agy)
        #expect(!missing.wired && missing.findings.map(\.code) == [.hookMissing])
        #expect(missing.findings.first?.path == ".agents/hooks/fate-guard-agy.sh")
        let notExec = harness(try agyRepo(agyHooks(), executable: false).scan(), .agy)
        #expect(!notExec.wired && notExec.findings.map(\.code) == [.hookNotExecutable])
    }

    @Test func stierRegnesRelativtTilHooksKatalogen() throws {
        let repo = try agyRepo(agyHooks(command: "FATE_BIN=fate ../tools/guard.sh"), script: false)
        try repo.write("tools/guard.sh", "#!/bin/sh\n", executable: true)
        #expect(harness(try repo.scan(), .agy).wired)
        #expect(AgyWiring.scriptPath("./hooks/x.sh", dir: ".agents") == ".agents/hooks/x.sh")
        #expect(AgyWiring.scriptPath("../../x.sh", dir: ".agents") == nil)
        #expect(AgyWiring.scriptPath("~/x.sh", dir: ".agents") == nil)
    }

    @Test func direkteFateGuardErHardPortMedAnbefaling() throws {
        let agy = harness(try agyRepo(agyHooks(command: "fate guard --harness agy"), script: false).scan(), .agy)
        #expect(agy.wired && agy.findings.isEmpty)
        #expect(agy.evidence.first?.detail.contains("wrapperen fate-guard-agy.sh er anbefalt mal") == true)
        #expect(AgyWiring.isDirectGuard("FATE_X=1 /opt/bin/fate guard --harness agy"))
        #expect(!AgyWiring.isDirectGuard("fate guard --harness claude"))
    }

    @Test func entallsKatalogOgUgyldigJSON() throws {
        #expect(harness(try agyRepo(agyHooks(), dir: ".agent").scan(), .agy).wired)
        let bad = try agyRepo("{ ikke json").scan()
        #expect(harness(bad, .agy).findings.map(\.code) == [.settingsInvalid])
    }

    @Test func gitGulvet() throws {
        let repo = try agyRepo(nil, script: false)
        try repo.write(".git/HEAD", "ref: refs/heads/main\n")
        #expect(harness(try repo.scan(), .git).wired == false)
        try repo.write(".git/hooks/pre-commit", "#!/bin/sh\nexec fate guard --git staged\n", executable: false)
        let notExec = harness(try repo.scan(), .git)
        #expect(!notExec.wired && notExec.findings.map(\.code) == [.hookNotExecutable])

        try repo.write(".git/hooks/pre-commit", "#!/bin/sh\nexec fate guard --git staged\n", executable: true)
        let rPre = try repo.scan()
        let gitPre = harness(rPre, .git)
        #expect(gitPre.wired && enforcement(gitPre) == ["L2 mangler", "L3 myk_regel", "L4 myk_regel"])
        #expect(gitPre.evidence.allSatisfy { $0.coverage == .gitHook(.commit) })
        #expect(rPre.notes.contains { $0.contains("pre-merge-commit mangler") })

        // Ikke-kjørbar pre-merge-commit gir funn.
        try repo.write(".git/hooks/pre-merge-commit", "#!/bin/sh\nexec fate gate MERGE_HEAD --main HEAD\n", executable: false)
        let badMerge = harness(try repo.scan(), .git)
        #expect(badMerge.findings.map(\.code) == [.hookNotExecutable])

        // Kjørbar pre-merge-commit dekker også L2 som myk_regel (aldri hard_port).
        try repo.write(".git/hooks/pre-merge-commit", "#!/bin/sh\nexec fate gate MERGE_HEAD --main HEAD\n", executable: true)
        let rBoth = try repo.scan()
        let gitBoth = harness(rBoth, .git)
        #expect(gitBoth.wired && gitBoth.findings.isEmpty)
        #expect(enforcement(gitBoth) == ["L2 myk_regel", "L3 myk_regel", "L4 myk_regel"])
        #expect(gitBoth.evidence.contains { $0.coverage == .gitHook(.mergeCommit) })
        #expect(!rBoth.notes.contains { $0.contains("pre-merge-commit mangler") })
        #expect(rBoth.layers.map(\.enforcement) == [.mykRegel, .mykRegel, .mykRegel, .mykRegel, .mangler])

        // En pre-commit og pre-merge-commit uten fate er ikke git-gulvet.
        try repo.write(".git/hooks/pre-commit", "#!/bin/sh\nexit 0\n", executable: true)
        try repo.write(".git/hooks/pre-merge-commit", "#!/bin/sh\nexit 0\n", executable: true)
        #expect(!harness(try repo.scan(), .git).wired)
    }

    @Test func worktreeGirMerknadOgIngenHardPort() throws {
        let repo = try agyRepo(nil, script: false)
        try repo.write(".git", "gitdir: /utenfor/hovedrepo/.git/worktrees/wt1\n")
        let r = try repo.scan()
        #expect(r.ok, "\(r.findings)")
        let git = harness(r, .git)
        #expect(!git.wired)
        #expect(enforcement(git) == ["L2 mangler", "L3 mangler", "L4 mangler"])
        #expect(r.notes.contains { $0.contains("worktree") && $0.contains("utenfor repo-roten") })
        #expect(!r.layers.contains { $0.enforcement == .hardPort })
    }

    @Test func coreHooksPath() throws {
        let repo = try agyRepo(nil, script: false)
        try repo.write(".git/config", "[core]\n\tbare = false\n\thooksPath = pool/git-hooks\n")
        try repo.write("pool/git-hooks/pre-commit", readText(repoRoot.appending(path: "pool/git-hooks/pre-commit")), executable: true)
        #expect(harness(try repo.scan(), .git).wired)
        try repo.write(".git/config", "[core]\n\thooksPath = ~/hooks\n")
        let r = try repo.scan()
        #expect(!harness(r, .git).wired && r.notes.contains { $0.contains("core.hooksPath") })
    }

    @Test func evidensUtenHarnessErNullIJSON() throws {
        let allEv = Evidence(enforcement: .mykRegel, path: "AGENTS.md", detail: "x")
        let data = try JSONEncoder().encode(allEv)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(json?["harness"] is NSNull)
        let cov = json?["coverage"] as? [String: Any]
        #expect(cov?["kind"] as? String == "all_actors")
        #expect(try JSONDecoder().decode(Evidence.self, from: data) == allEv)

        let agyEv = Evidence(enforcement: .hardPort, path: ".agents/hooks.json", detail: "y", coverage: .harness(.agy, .fileTools))
        let agyData = try JSONEncoder().encode(agyEv)
        let agyJson = try JSONSerialization.jsonObject(with: agyData) as? [String: Any]
        #expect(agyJson?["harness"] as? String == "agy")
        let agyCov = agyJson?["coverage"] as? [String: Any]
        #expect(agyCov?["kind"] as? String == "harness")
        #expect(agyCov?["harness"] as? String == "agy")
        #expect(agyCov?["scope"] as? String == "file_tools")
        #expect(try JSONDecoder().decode(Evidence.self, from: agyData) == agyEv)

        let gitEv = Evidence(enforcement: .mykRegel, path: ".githooks/pre-merge-commit", detail: "z", coverage: .gitHook(.mergeCommit))
        let gitData = try JSONEncoder().encode(gitEv)
        let gitJson = try JSONSerialization.jsonObject(with: gitData) as? [String: Any]
        #expect(gitJson?["harness"] as? String == "git")
        let gitCov = gitJson?["coverage"] as? [String: Any]
        #expect(gitCov?["kind"] as? String == "git_hook")
        #expect(gitCov?["scope"] as? String == "merge_commit")
        #expect(try JSONDecoder().decode(Evidence.self, from: gitData) == gitEv)
    }

    @Test func detteRepoetPerHarness() throws {
        let r = try Scanner.scan(root: repoRoot.path(percentEncoded: false))
        #expect(harness(r, .claudeCode).wired)
        #expect(r.harnesses.map(\.harness) == [.claudeCode, .agy, .copilot, .git])
    }
}
