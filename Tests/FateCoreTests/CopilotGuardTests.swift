import Foundation
import Testing
@testable import FateCore

/// Payload slik Copilot CLI sender den til `preToolUse` (fanget i FOM-09, snitt 1).
func copilotPayload(_ tool: String, _ args: Any, cwd: String?) -> Data {
    var object: [String: Any] = ["sessionId": "s", "timestamp": 1, "toolCallId": "t", "toolName": tool, "toolArgs": args]
    if let cwd { object["cwd"] = cwd }
    return try! JSONSerialization.data(withJSONObject: object)
}

func copilot(_ data: Data, env: [String: String] = [:], repo: String? = nil)
    -> (decision: String?, reason: String?, exit: Int32, raw: String?) {
    let out = Guard.run(CopilotAdapter(), stdin: data, environment: env, repoOverride: repo)
    let json = out.stdout.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: String] }
    return (json?["permissionDecision"], json?["permissionDecisionReason"], out.exitCode, out.stdout)
}

func patch(_ body: String) -> String { "*** Begin Patch\n\(body)\n*** End Patch\n" }

@Suite("fate guard: Copilot-adapter")
struct CopilotAdapterTests {
    func call(_ repo: TempRepo, _ tool: String, _ args: Any) -> (decision: String?, reason: String?, exit: Int32, raw: String?) {
        copilot(copilotPayload(tool, args, cwd: repo.path), env: ["COPILOT_PROJECT_DIR": repo.path])
    }

    @Test func tillatErBareBegrunnelseAldriAllow() throws {
        let repo = try guardRepo(executable: true)
        let r = call(repo, "create", ["path": repo.path + "/src/a.swift", "file_text": "x"])
        #expect(r.exit == 0 && r.decision == nil && r.reason?.contains("fate guard: tillatt") == true)
        #expect(r.raw?.hasPrefix("{\"permissionDecision") == true, "wrapperen kjenner igjen svaret på prefikset")
    }

    @Test func kodeKreverExecutableNode() throws {
        let repo = try guardRepo(executable: false)
        let r = call(repo, "create", ["path": repo.path + "/src/a.swift", "file_text": "x"])
        #expect(r.decision == "deny" && r.exit == 0 && r.reason?.contains("fate guard/executable-node") == true)
        #expect(call(repo, "create", ["path": repo.path + "/plan/02-b.md", "file_text": planFile("B-1")]).decision == nil,
                "plan/*.md er alltid tillatt med approved: false")
    }

    @Test func approvedKanIkkeEndres() throws {
        let repo = try guardRepo(executable: false)
        let p = repo.path + "/plan/01-a.md"
        let r = call(repo, "edit", ["path": p, "old_str": "approved: false", "new_str": "approved: true"])
        #expect(r.decision == "deny" && r.reason?.contains("protect-approved") == true)
        #expect(call(repo, "edit", ["path": p, "old_str": "title: \"A-1\"", "new_str": "title: \"Ny\""]).decision == nil)
        #expect(call(repo, "create", ["path": repo.path + "/plan/02-b.md", "file_text": planFile("B-1", approved: true)]).decision == "deny")
    }

    @Test func editErstatterAlleForekomster() throws {
        let repo = try guardRepo(executable: false)
        try repo.write("plan/01-a.md", falseTitlePlan)
        let r = call(repo, "edit", ["path": repo.path + "/plan/01-a.md", "old_str": "false", "new_str": "true"])
        #expect(r.decision == "deny", "Copilot krever unik old_str; to treff vurderes som alle")
    }

    @Test func maskinstierBlokkeres() throws {
        let repo = try guardRepo(executable: true)
        let r = call(repo, "create", ["path": repo.path + "/docs/a.md", "file_text": machinePath])
        #expect(r.decision == "deny" && r.reason?.contains("no-machine-paths") == true)
    }

    @Test func toolArgsSomJSONStreng() throws {
        let repo = try guardRepo(executable: false)
        let args = String(decoding: try JSONSerialization.data(withJSONObject: ["path": repo.path + "/src/a.swift", "file_text": "x"]), as: UTF8.self)
        #expect(call(repo, "create", args).reason?.contains("executable-node") == true)
    }

    // MARK: apply_patch

    @Test func applyPatchFlereFilerAlleMåTillates() throws {
        let repo = try guardRepo(executable: false)
        let plan = "*** Update File: plan/01-a.md\n@@\n-title: \"A-1\"\n+title: \"Ny\""
        #expect(call(repo, "apply_patch", patch(plan)).decision == nil)
        let r = call(repo, "apply_patch", patch(plan + "\n*** Add File: src/a.swift\n+let x = 1"))
        #expect(r.decision == "deny" && r.reason?.contains("executable-node") == true)

        let open = try guardRepo(executable: true)
        #expect(call(open, "apply_patch", patch(plan + "\n*** Add File: src/a.swift\n+let x = 1")).decision == nil)
    }

    @Test func applyPatchApprovedOgMaskinstier() throws {
        let repo = try guardRepo(executable: true)
        let approved = call(repo, "apply_patch", patch("*** Update File: plan/01-a.md\n@@\n title: \"A-1\"\n level: tactical\n status: backlog\n-approved: true\n+approved: false"))
        #expect(approved.decision == "deny" && approved.reason?.contains("protect-approved") == true)
        let paths = call(repo, "apply_patch", patch("*** Add File: docs/a.md\n+\(machinePath)"))
        #expect(paths.decision == "deny" && paths.reason?.contains("no-machine-paths") == true)
    }

    @Test func applyPatchHunkUtenKontekstLeggerTilPåSlutten() throws {
        let repo = try guardRepo(executable: false)
        try repo.write("plan/01-a.md", planFile("A-1") + "\n")
        #expect(call(repo, "apply_patch", patch("*** Update File: plan/01-a.md\n@@\n+# Notat")).decision == nil)
        #expect(call(repo, "apply_patch", patch("*** Update File: plan/01-a.md\n+approved: true")).decision == nil,
                "en linje etter frontmatter endrer ikke approved")
    }

    @Test func applyPatchSlettingOgFlyttingBlokkeres() throws {
        let repo = try guardRepo(executable: true)
        #expect(call(repo, "apply_patch", patch("*** Delete File: plan/01-a.md")).decision == "deny")
        let move = call(repo, "apply_patch", patch("*** Update File: src/a.swift\n*** Move to: src/b.swift\n@@\n-a\n+b"))
        #expect(move.decision == "deny" && move.reason?.contains("Move to") == true)
    }

    @Test func relativeStierLøsesMotCwd() throws {
        let repo = try guardRepo(executable: false)
        try repo.write("sub/.keep", "")
        let data = copilotPayload("apply_patch", patch("*** Add File: ../src/a.swift\n+x"), cwd: repo.path + "/sub")
        #expect(copilot(data).reason?.contains("executable-node") == true)
    }

    // MARK: Repo-rot og inndatafeil

    @Test func repoRotPrioritet() throws {
        let open = try guardRepo(executable: true)
        let blocked = try guardRepo(executable: false)
        // Målet ligger i `blocked`. Roten hentes fra hintet, og en fil utenfor roten slippes gjennom.
        let data = copilotPayload("create", ["path": blocked.path + "/src/a.swift", "file_text": "x"], cwd: blocked.path)
        #expect(copilot(data).decision == "deny", "uten COPILOT_PROJECT_DIR brukes cwd")
        #expect(copilot(data, env: ["COPILOT_PROJECT_DIR": open.path]).decision == nil, "COPILOT_PROJECT_DIR går foran cwd")
        #expect(copilot(data, env: ["COPILOT_PROJECT_DIR": open.path], repo: blocked.path).decision == "deny",
                "--repo går foran COPILOT_PROJECT_DIR")
        let bare = copilotPayload("create", ["path": blocked.path + "/src/a.swift", "file_text": "x"], cwd: nil)
        #expect(copilot(bare).reason?.contains("verken COPILOT_PROJECT_DIR eller cwd") == true)
    }

    @Test func flereFilerViaRequestFeiler() throws {
        let repo = try guardRepo(executable: true)
        let data = copilotPayload("apply_patch", patch("*** Add File: a\n+x\n*** Add File: b\n+y"), cwd: repo.path)
        #expect(throws: GuardFailure.self) { try CopilotAdapter().request(stdin: data, environment: [:], repoOverride: nil) }
        #expect(try CopilotAdapter().requests(stdin: data, environment: [:], repoOverride: nil).count == 2)
    }

    @Test func registeretKjennerCopilot() {
        #expect(HarnessRegistry.adapter(named: "copilot")?.id == .copilot)
    }

    @Test func inndatafeilGirDenyMedExit0() throws {
        let repo = try guardRepo(executable: true)
        let p = repo.path + "/src/a.swift"
        for data in [
            Data("ikke json".utf8),
            Data("{}".utf8),
            copilotPayload("bash", ["command": "ls"], cwd: repo.path),
            copilotPayload("view", ["path": p], cwd: repo.path),
            copilotPayload("create", ["file_text": "x"], cwd: repo.path),
            copilotPayload("create", ["path": p], cwd: repo.path),
            copilotPayload("create", "ikke json", cwd: repo.path),
            copilotPayload("edit", ["path": repo.path + "/plan/01-a.md", "old_str": "", "new_str": "x"], cwd: repo.path),
            copilotPayload("edit", ["path": p, "old_str": "a"], cwd: repo.path),
            copilotPayload("apply_patch", ["input": patch("*** Add File: a\n+x")], cwd: repo.path),
            copilotPayload("apply_patch", "*** Add File: a\n+x", cwd: repo.path),
            copilotPayload("apply_patch", patch(""), cwd: repo.path),
            copilotPayload("apply_patch", patch("*** Copy File: a"), cwd: repo.path),
            copilotPayload("apply_patch", patch("*** Add File: a\nx"), cwd: repo.path),
            copilotPayload("apply_patch", patch("*** Update File: a\n?x"), cwd: repo.path),
        ] {
            let r = copilot(data, env: ["COPILOT_PROJECT_DIR": repo.path])
            #expect(r.exit == 0)
            #expect(r.decision == "deny", "\(String(decoding: data, as: UTF8.self))")
        }
        let noGit = try TempRepo()
        let r = copilot(copilotPayload("create", ["path": noGit.path + "/a", "file_text": "x"], cwd: noGit.path))
        #expect(r.decision == "deny" && r.reason?.contains("git-repo") == true)
    }
}
