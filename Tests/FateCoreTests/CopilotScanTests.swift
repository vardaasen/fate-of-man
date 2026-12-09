import Foundation
import Testing
@testable import FateCore

/// Et sunt repo uten Claude Code-kobling, med valgfri Copilot-kobling i `.github/hooks/`.
func copilotRepo(_ hooksJSON: String?, script: Bool = true, executable: Bool = true,
                 settings: String? = nil, keepClaude: Bool = false) throws -> TempRepo {
    let repo = try TempRepo.healthy()
    if !keepClaude { try repo.remove(".claude") }
    if let hooksJSON { try repo.write(".github/hooks/fate-guard.json", hooksJSON) }
    if script { try repo.write(".github/hooks/fate-guard-copilot.sh", "#!/bin/sh\necho '{}'\n", executable: executable) }
    if let settings { try repo.write(".github/copilot/settings.json", settings) }
    return repo
}

func copilotHooks(matcher: String? = "create|edit|apply_patch",
                  bash: String = "\\\"$COPILOT_HOOK_DIR/fate-guard-copilot.sh\\\"", cwd: String? = nil) -> String {
    let m = matcher.map { ", \"matcher\": \"\($0)\"" } ?? ""
    let c = cwd.map { ", \"cwd\": \"\($0)\"" } ?? ""
    return """
    { "version": 1, "hooks": { "preToolUse": [ { "type": "command", "bash": "\(bash)"\(m)\(c), "timeoutSec": 30 } ] } }
    """
}

@Suite("Skanner: Copilot CLI")
struct CopilotScanTests {
    @Test func copilotFilverktoyErHardPortForHarnessMenMykRegelPaKontrollLagene() throws {
        // Pool-malen dekker create|edit|apply_patch: gyldig filverktøy-port for Copilot, men samlet L2–L4 er myk_regel (ADR-005).
        let r = try copilotRepo(readText(repoRoot.appending(path: "pool/hooks/copilot-hooks.example.json"))).scan()
        #expect(r.ok, "\(r.findings)")
        let copilot = harness(r, .copilot)
        #expect(copilot.wired)
        #expect(enforcement(copilot) == ["L2 hard_port", "L3 hard_port", "L4 hard_port"])
        #expect(copilot.findings.isEmpty)
        #expect(copilot.evidence.allSatisfy { $0.enforcement == .hardPort && $0.coverage == .harness(.copilot, .fileTools) })
        #expect(r.layers.map(\.enforcement) == [.mykRegel, .mykRegel, .mykRegel, .mykRegel, .mangler])
    }

    @Test func copilotMedSkallDekningErHardPort() throws {
        let r = try copilotRepo(copilotHooks(matcher: "create|edit|apply_patch|bash")).scan()
        #expect(r.ok, "\(r.findings)")
        let copilot = harness(r, .copilot)
        #expect(copilot.wired && copilot.findings.isEmpty)
        #expect(enforcement(copilot) == ["L2 hard_port", "L3 hard_port", "L4 hard_port"])
        #expect(copilot.evidence.allSatisfy { $0.detail.contains("tidsavbrudd") })
        #expect(!harness(r, .claudeCode).wired && !harness(r, .agy).wired)
        #expect(r.layers.map(\.enforcement) == [.mykRegel, .mykRegel, .mykRegel, .mykRegel, .mangler])
    }

    @Test func utenKoblingErCopilotAldriHardPort() throws {
        let r = try copilotRepo(nil, script: false).scan()
        let copilot = harness(r, .copilot)
        #expect(!copilot.wired && !copilot.layers.contains { $0.enforcement == .hardPort })
        #expect(r.ok)
    }

    @Test func bareClaudeSettingsErStilleHullIkkeFunn() throws {
        // Det sunne repoet har PreToolUse-hooks i .claude/settings.json, men ingen .github/hooks/.
        let r = try copilotRepo(nil, script: false, keepClaude: true).scan()
        #expect(r.ok, "det stille hullet er ikke et funn i layers")
        let copilot = harness(r, .copilot)
        #expect(!copilot.wired && copilot.findings.isEmpty)
        #expect(enforcement(copilot) == ["L2 myk_regel", "L3 myk_regel", "L4 mangler"])
        #expect(r.notes.contains { $0.contains("Copilot CLI kjører også PreToolUse-hookene i .claude/settings.json") })
        #expect(harness(r, .claudeCode).wired)
    }

    @Test(arguments: ["create|edit", "edit|apply_patch", "bash", "Edit|Write"])
    func matcherSomIkkeDekkerAlleVerktøyene(_ matcher: String) throws {
        let r = try copilotRepo(copilotHooks(matcher: matcher)).scan()
        #expect(!r.ok)
        let copilot = harness(r, .copilot)
        #expect(!copilot.wired && copilot.findings.map(\.code) == [.matcherIncomplete])
        #expect(!copilot.layers.contains { $0.enforcement == .hardPort })
    }

    @Test(arguments: [nil, "", ".*", "create|edit|apply_patch", "create|edit|apply_patch|bash"] as [String?])
    func matcherSomDekkerAlle(_ matcher: String?) throws {
        let copilot = harness(try copilotRepo(copilotHooks(matcher: matcher)).scan(), .copilot)
        #expect(copilot.wired && copilot.findings.isEmpty)
    }

    @Test func skriptSomManglerEllerIkkeErKjørbart() throws {
        let missing = harness(try copilotRepo(copilotHooks(), script: false).scan(), .copilot)
        #expect(!missing.wired && missing.findings.map(\.code) == [.hookMissing])
        #expect(missing.findings.first?.path == ".github/hooks/fate-guard-copilot.sh")
        let notExec = harness(try copilotRepo(copilotHooks(), executable: false).scan(), .copilot)
        #expect(!notExec.wired && notExec.findings.map(\.code) == [.hookNotExecutable])
    }

    @Test func skriptstierLøses() throws {
        #expect(CopilotWiring.scriptPath("\"$COPILOT_HOOK_DIR/x.sh\"", hookDir: ".github/hooks", cwd: nil) == ".github/hooks/x.sh")
        #expect(CopilotWiring.scriptPath("\"$COPILOT_HOOK_DIR\"/x.sh arg", hookDir: ".github/hooks", cwd: nil) == ".github/hooks/x.sh")
        #expect(CopilotWiring.scriptPath("${COPILOT_HOOK_DIR}/../x.sh", hookDir: ".github/hooks", cwd: nil) == ".github/x.sh")
        #expect(CopilotWiring.scriptPath("./scripts/x.sh", hookDir: ".github/hooks", cwd: nil) == "scripts/x.sh",
                "relative stier starter i repo-roten, ikke ved hookfilen")
        #expect(CopilotWiring.scriptPath("./x.sh", hookDir: ".github/hooks", cwd: "tools") == "tools/x.sh")
        #expect(CopilotWiring.scriptPath("\"$COPILOT_PROJECT_DIR\"/x.sh", hookDir: ".github/hooks", cwd: "tools") == "x.sh")
        for unresolvable in ["/abs/x.sh", "~/x.sh", "x.sh", "$HOME/x.sh", "../../x.sh"] {
            #expect(CopilotWiring.scriptPath(unresolvable, hookDir: ".github/hooks", cwd: nil) == nil, "\(unresolvable)")
        }
    }

    @Test func relativStiFraRepoRotenUtenSkriptGirFunn() throws {
        // `./fate-guard-copilot.sh` løses fra repo-roten, der skriptet ikke ligger.
        let r = try copilotRepo(copilotHooks(bash: "./fate-guard-copilot.sh")).scan()
        let copilot = harness(r, .copilot)
        #expect(!copilot.wired && copilot.findings.map(\.code) == [.hookMissing])
        let abs = harness(try copilotRepo(copilotHooks(bash: "/opt/x.sh")).scan(), .copilot)
        #expect(!abs.wired && abs.findings.map(\.code) == [.hookMissing])
    }

    @Test func disableAllHooksGirFunn() throws {
        let r = try copilotRepo(copilotHooks(), settings: #"{"disableAllHooks": true}"#).scan()
        #expect(!r.ok)
        let copilot = harness(r, .copilot)
        #expect(!copilot.wired && copilot.findings.map(\.code) == [.hookDisabled])
        #expect(copilot.findings.first?.message.contains(".github/copilot/settings.json") == true)
        // Copilot leser disableAllHooks også fra .claude/settings.json.
        let viaClaude = try copilotRepo(copilotHooks())
        try viaClaude.write(".claude/settings.json", #"{"disableAllHooks": true}"#)
        #expect(!harness(try viaClaude.scan(), .copilot).wired)
        #expect(harness(try copilotRepo(copilotHooks(), settings: #"{"disableAllHooks": false}"#).scan(), .copilot).wired)
    }

    @Test func ikkeTomDisabledHooksErMykRegelMedFunn() throws {
        let r = try copilotRepo(copilotHooks(), settings: #"{"disabledHooks": ["abc123"]}"#).scan()
        let copilot = harness(r, .copilot)
        #expect(!copilot.wired && copilot.findings.map(\.code) == [.hookDisabled])
        #expect(copilot.findings.first?.message.contains("udokumentert") == true)
        #expect(copilot.evidence.map(\.enforcement) == [.mykRegel])
        #expect(!copilot.layers.contains { $0.enforcement == .hardPort })
        #expect(harness(try copilotRepo(copilotHooks(), settings: #"{"disabledHooks": []}"#).scan(), .copilot).wired)
    }

    @Test func hooksISettingsJSONOgDirekteFateGuard() throws {
        let settings = #"{"hooks": {"preToolUse": [{"type": "command", "bash": "fate guard --harness copilot", "matcher": ".*"}]}}"#
        let copilot = harness(try copilotRepo(nil, script: false, settings: settings).scan(), .copilot)
        #expect(copilot.wired && copilot.evidence.first?.detail.contains("direkte `fate guard --harness copilot`") == true)
        let wrongHarness = #"{"hooks": {"preToolUse": [{"type": "command", "bash": "fate guard --harness agy", "matcher": ".*"}]}}"#
        #expect(!harness(try copilotRepo(nil, script: false, settings: wrongHarness).scan(), .copilot).wired)
    }

    @Test func ugyldigHookfilErFunn() throws {
        let r = try copilotRepo("{ ikke json", script: false).scan()
        #expect(!r.ok && harness(r, .copilot).findings.map(\.code) == [.settingsInvalid])
    }
}
