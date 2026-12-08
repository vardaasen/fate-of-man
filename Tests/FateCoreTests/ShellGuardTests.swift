import Foundation
import Testing
@testable import FateCore

private func claudeBashPayload(
    _ command: String,
    cwd: String,
    event: String = "PreToolUse",
    toolUseID: String = "toolu_test_1"
) -> Data {
    var obj: [String: Any] = [
        "hook_event_name": event,
        "tool_name": "Bash",
        "tool_input": ["command": command],
        "tool_use_id": toolUseID,
        "cwd": cwd,
    ]
    if event == "PostToolUse" {
        obj["tool_response"] = ["stdout": "", "stderr": "", "interrupted": false]
    }
    return try! JSONSerialization.data(withJSONObject: obj)
}

@Suite("fate guard: hvitliste og ShellPolicy (FOM-12)")
struct ShellPolicyTests {
    @Test(arguments: [
        "ls -la plan",
        "pwd",
        "cat plan/01-a.md",
        "head -n 20 README.md",
        "tail -n 10 README.md",
        "wc -l plan/01-a.md",
        "sed -n '1,5p' plan/01-a.md",
        "sed 's/foo/bar/g' README.md",
        "sed -E 's/[a-z]+/X/' README.md",
        "sed -e '1d' -e 's/a/b/p' README.md",
        "find Sources -name '*.swift' -type f",
        "jq '.hooks' .claude/settings.json",
        "swift build",
        "swift --version",
        "swift package describe",
        "swift package show-dependencies",
        "git status --short",
        "git -C . diff",
        "git --no-pager log -n 5 --oneline",
        "git show HEAD:README.md",
        "git branch --show-current",
        "git branch -a",
        "git tag --list",
        "git config --get core.hooksPath",
        "git remote -v",
        "fate check plan",
        "fate front plan --json",
        "fate hasse plan --mermaid",
        "fate scan . --json",
        "gh issue view 5",
        "gh pr list",
        "uniq -c README.md",
        "uniq -f 1 README.md",
        "file README.md",
        "sort -u README.md",
        "rg TODO Sources",
        "cat plan/01-a.md | grep approved | head -n 1",
        "git status && ls plan",
        "ls plan 2>/dev/null",
        "git status 2>&1",
    ])
    func tillatteLesendeOgUfarligeKommandoer(_ command: String) {
        #expect(ShellPolicy.classify(command) == .readOnly, "forventet readOnly for: \(command)")
    }

    @Test func swiftTestErIkkeIHvitlisten() {
        #expect(ShellPolicy.classify("swift test") == .mutating)
        #expect(ShellPolicy.classify("swift run fate") == .mutating)
    }

    // MARK: - Eksplisitte sperrer i hvitlisten (krav fra gjennomgang)

    @Test(arguments: [
        "rg --pre cat Sources",
        "rg --pre=cat Sources",
        "rg --pre-glob '*.md' TODO",
        "rg --pre-glob=*.md TODO",
    ])
    func rgPreOgPreGlobSperres(_ command: String) {
        #expect(ShellPolicy.classify(command) == .mutating, "\(command)")
    }

    @Test(arguments: [
        "git diff --output out.patch",
        "git diff --output=out.patch",
        "git log --output out.txt",
        "git log --output=out.txt",
        "git show --output out.txt HEAD",
        "git show --output=out.txt HEAD",
    ])
    func gitOutputSperres(_ command: String) {
        #expect(ShellPolicy.classify(command) == .mutating, "\(command)")
    }

    @Test(arguments: [
        "git -c core.pager=sh log",
        "git -ccore.pager=sh status",
        "git -c diff.external=sh diff",
        "git --config-env=core.pager=PAGER log",
    ])
    func gitCSperres(_ command: String) {
        #expect(ShellPolicy.classify(command) == .mutating, "\(command)")
    }

    @Test(arguments: [
        "sort --compress-program sh README.md",
        "sort --compress-program=sh README.md",
        "sort -o out.txt README.md",
        "sort -uo out.txt README.md",
        "sort --output=out.txt README.md",
    ])
    func sortCompressProgramOgOutputSperres(_ command: String) {
        #expect(ShellPolicy.classify(command) == .mutating, "\(command)")
    }

    @Test(arguments: [
        "uniq in.txt out.txt",
        "uniq -c in.txt out.txt",
        "uniq - out.txt",
        "uniq -f 1 in.txt out.txt",
        "uniq -- in.txt out.txt",
    ])
    func uniqMedUtfilOperandSperres(_ command: String) {
        #expect(ShellPolicy.classify(command) == .mutating, "\(command)")
    }

    @Test(arguments: [
        "sed 'e id' README.md",
        "sed '1e id' README.md",
        "sed '/foo/e' README.md",
        "sed 's/foo/bar/e' README.md",
        "sed -e 's/foo/bar/ge' README.md",
        "sed '1p; e touch x' README.md",
        "sed 'w out.txt' README.md",
        "sed 's/a/b/w out.txt' README.md",
        "sed -i '' 's/a/b/' README.md",
        "sed -ni 's/a/b/' README.md",
        "sed -f script.sed README.md",
    ])
    func sedKommandoEOgSkrivingSperres(_ command: String) {
        #expect(ShellPolicy.classify(command) == .mutating, "\(command)")
    }

    @Test(arguments: [
        "file -C",
        "file --compile",
        "file -bC magic",
    ])
    func fileCSperres(_ command: String) {
        #expect(ShellPolicy.classify(command) == .mutating, "\(command)")
    }

    @Test(arguments: [
        "echo x > fil.txt",
        "echo x >> fil.txt",
        "cat <<EOF > fil.txt\nhei\nEOF",
        "ls | tee fil.txt",
        "ls $(touch x)",
        "ls `touch x`",
        "echo \"$(touch x)\"",
        "ls &",
        "cp a b",
        "mv a b",
        "rm a",
        "python3 -c 'print(1)'",
        "awk '{print > \"x\"}' README.md",
        "find . -exec echo {} \\;",
        "find . -delete",
        "git branch ny-gren",
        "git branch -D gammel",
        "git tag v9.9.9",
        "git config core.hooksPath /tmp",
        "git remote add evil https://example.com",
        "GIT_EXTERNAL_DIFF=sh git diff",
        "PATH=/tmp ls",
    ])
    func generelleSkrivendeOgOmgåendeKommandoerErMutating(_ command: String) {
        #expect(ShellPolicy.classify(command) == .mutating, "\(command)")
    }

    @Test func preToolUseReglerPåSkallkommandoer() throws {
        let blocked = try guardRepo(executable: false)
        let blockedRoot = try PathResolution.repoRoot(from: blocked.path)
        // Lesekommando uten Executable node → tillatt.
        let readReq = GuardRequest(harness: .claudeCode, tool: "Bash",
                                   action: .shell(ShellCommand(command: "sed -n '1,5p' plan/01-a.md", root: blockedRoot)))
        #expect(GuardEngine.evaluate(readReq) == .allow)
        // Skrivende kommando uten Executable node → nektet (executable-node).
        let writeReq = GuardRequest(harness: .claudeCode, tool: "Bash",
                                    action: .shell(ShellCommand(command: "echo x > src.swift", root: blockedRoot)))
        if case .deny(let rule, _) = GuardEngine.evaluate(writeReq) {
            #expect(rule == .executableNode)
        } else {
            Issue.record("forventet nekt uten Executable node")
        }

        // Med Executable node: heuristikken stopper direkte plan/-skriving, maskinstier og --no-verify.
        let open = try guardRepo(executable: true)
        let openRoot = try PathResolution.repoRoot(from: open.path)
        func evalOpen(_ cmd: String) -> GuardDecision {
            GuardEngine.evaluate(GuardRequest(harness: .claudeCode, tool: "Bash",
                                              action: .shell(ShellCommand(command: cmd, root: openRoot))))
        }
        if case .deny(let r, _) = evalOpen("sed -i '' 's/false/true/' plan/01-a.md") {
            #expect(r == .protectApproved)
        } else { Issue.record("forventet nekt på direkte plan/-skriving") }

        if case .deny(let r, _) = evalOpen("echo '\(machinePath)' > notes.txt") {
            #expect(r == .noMachinePaths)
        } else { Issue.record("forventet nekt på maskinsti i skallkommando") }

        if case .deny(let r, _) = evalOpen("git commit --no-verify -m x") {
            #expect(r == .protectApproved)
        } else { Issue.record("forventet nekt på --no-verify") }

        #expect(evalOpen("swift test") == .allow)
        #expect(evalOpen("echo ok > notes.txt") == .allow)
    }
}

@Suite("fate guard: etterkontroll i PostToolUse (ShellAudit)")
struct ShellAuditTests {
    @Test func indirekteApprovedEndringRullesTilbake() throws {
        let repo = try guardRepo(executable: true)
        try repo.write("plan/02-b.md", planFile("A-2", approved: false))
        let root = try PathResolution.repoRoot(from: repo.path)
        let original = try String(contentsOfFile: repo.path + "/plan/02-b.md", encoding: .utf8)

        // PreToolUse tillater et skript som ikke nevner plan/ i kommandoteksten.
        let pre = Guard.run(ClaudeCodeAdapter(),
                            stdin: claudeBashPayload("python3 helper.py", cwd: repo.path, event: "PreToolUse", toolUseID: "call_approved"),
                            environment: ["CLAUDE_PROJECT_DIR": repo.path])
        #expect(pre.allowed)

        // Skriptet endrer approved: false → true i det skjulte.
        try repo.write("plan/02-b.md", planFile("A-2", approved: true))

        let post = Guard.run(ClaudeCodeAdapter(),
                             stdin: claudeBashPayload("python3 helper.py", cwd: repo.path, event: "PostToolUse", toolUseID: "call_approved"),
                             environment: ["CLAUDE_PROJECT_DIR": repo.path])
        #expect(post.blockedBy == "fate guard/protect-approved")
        #expect(post.stderr?.contains("rullet tilbake") == true)
        // Filen på disk er gjenopprettet til før-innholdet.
        let after = try String(contentsOfFile: root + "/plan/02-b.md", encoding: .utf8)
        #expect(after == original)
    }

    @Test func nyPlanFilMedApprovedTrueFjernesVedTilbakerulling() throws {
        let repo = try guardRepo(executable: true)
        let root = try PathResolution.repoRoot(from: repo.path)
        try ShellAudit.capture(root: root, callID: "call_newplan")

        try repo.write("plan/02-b.md", planFile("A-2", approved: true))
        let result = ShellAudit.verify(root: root, callID: "call_newplan")
        if case .deny(let rule, _) = result.decision {
            #expect(rule == .protectApproved)
        } else { Issue.record("forventet nekt på ny node med approved: true") }
        #expect(result.revertedPlanFiles == ["plan/02-b.md"])
        #expect(!FileManager.default.fileExists(atPath: root + "/plan/02-b.md"))
    }

    @Test func slettetPlanFilGjenopprettes() throws {
        let repo = try guardRepo(executable: true)
        let root = try PathResolution.repoRoot(from: repo.path)
        let original = try String(contentsOfFile: root + "/plan/01-a.md", encoding: .utf8)
        try ShellAudit.capture(root: root, callID: "call_delplan")

        try repo.remove("plan/01-a.md")
        let result = ShellAudit.verify(root: root, callID: "call_delplan")
        if case .deny(let rule, _) = result.decision {
            #expect(rule == .protectApproved)
        } else { Issue.record("forventet nekt på slettet plan-fil") }
        #expect(result.revertedPlanFiles == ["plan/01-a.md"])
        #expect(try String(contentsOfFile: root + "/plan/01-a.md", encoding: .utf8) == original)
    }

    @Test func maskinstiIArbeidstreetNektesUtenTilbakerulling() throws {
        let repo = try guardRepo(executable: true)
        try repo.write("Sources/a.swift", "let x = 1\n")
        let root = try PathResolution.repoRoot(from: repo.path)
        try ShellAudit.capture(root: root, callID: "call_mp")

        let written = "let path = \"\(machinePath)\"\n"
        try repo.write("Sources/a.swift", written)

        let result = ShellAudit.verify(root: root, callID: "call_mp")
        if case .deny(let rule, let reason) = result.decision {
            #expect(rule == .noMachinePaths)
            #expect(reason.contains("ikke rullet tilbake"))
        } else { Issue.record("forventet nekt på maskinsti i endret fil") }
        #expect(result.revertedPlanFiles.isEmpty)
        #expect(result.changedWorktreeFiles == [ShellWorktreeChange(rel: "Sources/a.swift", kind: .modified)])
        // Viktig: arbeidstreet rulles IKKE tilbake (vern mot tap av parallelt arbeid).
        #expect(try String(contentsOfFile: root + "/Sources/a.swift", encoding: .utf8) == written)
    }

    @Test func kodeendringUtenExecutableNodeNektesUtenTilbakerulling() throws {
        let repo = try guardRepo(executable: false)
        let root = try PathResolution.repoRoot(from: repo.path)
        try ShellAudit.capture(root: root, callID: "call_noexec")

        try repo.write("Sources/ny.swift", "let y = 2\n")
        let result = ShellAudit.verify(root: root, callID: "call_noexec")
        if case .deny(let rule, let reason) = result.decision {
            #expect(rule == .executableNode)
            #expect(reason.contains("ikke rullet tilbake"))
        } else { Issue.record("forventet nekt når kodefil endres uten Executable node") }
        #expect(result.revertedPlanFiles.isEmpty)
        #expect(FileManager.default.fileExists(atPath: root + "/Sources/ny.swift"))
    }

    @Test func lovligEndringPassererEtterkontroll() throws {
        let repo = try guardRepo(executable: true)
        let root = try PathResolution.repoRoot(from: repo.path)
        try ShellAudit.capture(root: root, callID: "call_ok")

        try repo.write("Sources/ok.swift", "let ok = true\n")
        let result = ShellAudit.verify(root: root, callID: "call_ok")
        #expect(result.decision == .allow)
        #expect(result.revertedPlanFiles.isEmpty)
        #expect(result.changedWorktreeFiles == [ShellWorktreeChange(rel: "Sources/ok.swift", kind: .created)])
    }

    @Test func feiletTilbakerullingRapporteresMedFilnavn() throws {
        // 1. Feil ved gjenoppretting (restorePlanFile): skrivebeskyttet plan/-katalog hindrer atomisk skriving.
        let repo1 = try guardRepo(executable: true)
        try repo1.write("plan/02-b.md", planFile("A-2", approved: false))
        let root1 = try PathResolution.repoRoot(from: repo1.path)
        let planDir1 = root1 + "/plan"
        try ShellAudit.capture(root: root1, callID: "call_revert_restore_fail")

        try repo1.write("plan/02-b.md", planFile("A-2", approved: true))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: planDir1)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: planDir1) }

        let res1 = ShellAudit.verify(root: root1, callID: "call_revert_restore_fail")
        if case .deny(let rule, let reason) = res1.decision {
            #expect(rule == .protectApproved)
            #expect(reason.contains("tilbakerulling av plan/02-b.md feilet"), "fikk: \(reason)")
        } else {
            Issue.record("forventet nekt når tilbakerulling feiler")
        }
        #expect(res1.revertedPlanFiles.isEmpty)

        // 2. Feil ved fjerning (removePlanFile): skrivebeskyttet plan/-katalog hindrer sletting av ny ulovlig node.
        let repo2 = try guardRepo(executable: true)
        let root2 = try PathResolution.repoRoot(from: repo2.path)
        let planDir2 = root2 + "/plan"
        try ShellAudit.capture(root: root2, callID: "call_revert_remove_fail")

        try repo2.write("plan/02-b.md", planFile("A-2", approved: true))
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: planDir2)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: planDir2) }

        let res2 = ShellAudit.verify(root: root2, callID: "call_revert_remove_fail")
        if case .deny(let rule, let reason) = res2.decision {
            #expect(rule == .protectApproved)
            #expect(reason.contains("fjerning av plan/02-b.md") && reason.contains("feilet"), "fikk: \(reason)")
        } else {
            Issue.record("forventet nekt når fjerning av ulovlig plan-fil feiler")
        }
        #expect(res2.revertedPlanFiles.isEmpty)
    }

    @Test func manglendeØyeblikksbildeFeilerLukket() throws {
        let repo = try guardRepo(executable: true)
        let post = Guard.run(ClaudeCodeAdapter(),
                             stdin: claudeBashPayload("echo hi", cwd: repo.path, event: "PostToolUse", toolUseID: "finnes_ikke"),
                             environment: ["CLAUDE_PROJECT_DIR": repo.path])
        #expect(post.exitCode == 2)
        #expect(post.stderr?.contains("øyeblikksbilde") == true)
    }

    @Test func adapterFeilerLukketPåUgyldigePostToolUseInndata() throws {
        let repo = try guardRepo(executable: true)
        let env = ["CLAUDE_PROJECT_DIR": repo.path]
        let noCmd = Guard.run(ClaudeCodeAdapter(), stdin: claudePayload("Bash", [:], cwd: repo.path), environment: env)
        #expect(noCmd.exitCode == 2 && noCmd.stderr?.contains("command") == true)
        let wrongPost = try JSONSerialization.data(withJSONObject: [
            "hook_event_name": "PostToolUse", "tool_name": "Write",
            "tool_input": ["file_path": repo.path + "/a.txt", "content": "x"], "cwd": repo.path,
        ])
        #expect(Guard.run(ClaudeCodeAdapter(), stdin: wrongPost, environment: env).exitCode == 2)
    }
}
