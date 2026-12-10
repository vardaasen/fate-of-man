import Foundation
import Testing
@testable import FateCore

// MARK: - Hjelpere

/// En personlig hjemmekatalog-sti, satt sammen så testkilden selv ikke inneholder en.
let machinePath = "/" + "Us" + "ers" + "/someone/project"

/// Plan-fil der `title` inneholder «false» før `approved`-linjen (for første- og alle-forekomster).
let falseTitlePlan = """
---
id: A-1
title: "false"
level: tactical
status: backlog
approved: false
depends_on: []
tools: ["read"]
---
"""

/// Et repo med `.git` og én node. `executable: true` gjør noden Executable.
func guardRepo(executable: Bool, gitInit: Bool = false) throws -> TempRepo {
    let repo = try TempRepo()
    if gitInit {
        try run("/usr/bin/env", ["git", "init", "-q", repo.path])
    } else {
        try repo.write(".git/HEAD", "ref: refs/heads/main\n")
    }
    try repo.write("plan/01-a.md", planFile("A-1", approved: executable))
    return repo
}

@discardableResult
func run(_ exe: String, _ args: [String], stdin: Data = Data(), env: [String: String]? = nil) throws -> (Int32, String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: exe)
    p.arguments = args
    p.environment = env ?? isolatedTestEnvironment()
    let inPipe = Pipe(), errPipe = Pipe()
    p.standardInput = inPipe
    p.standardOutput = FileHandle.nullDevice
    p.standardError = errPipe
    try p.run()
    inPipe.fileHandleForWriting.write(stdin)
    try inPipe.fileHandleForWriting.close()
    let err = String(decoding: errPipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    p.waitUntilExit()
    return (p.terminationStatus, err)
}

func claudePayload(_ tool: String, _ input: [String: Any], cwd: String) -> Data {
    try! JSONSerialization.data(withJSONObject: ["tool_name": tool, "tool_input": input, "cwd": cwd])
}

func claude(_ repo: TempRepo, _ tool: String, _ input: [String: Any], cwd: String? = nil) -> HarnessOutput {
    Guard.run(ClaudeCodeAdapter(), stdin: claudePayload(tool, input, cwd: cwd ?? repo.path),
              environment: ["CLAUDE_PROJECT_DIR": repo.path])
}

func write(_ path: String, _ content: String) -> (String, [String: Any]) {
    ("Write", ["file_path": path, "content": content])
}

func edit(_ path: String, _ old: String, _ new: String, all: Bool = false) -> (String, [String: Any]) {
    ("Edit", ["file_path": path, "old_string": old, "new_string": new, "replace_all": all])
}

extension HarnessOutput {
    var allowed: Bool { exitCode == 0 }
    var blockedBy: String? {
        guard exitCode == 2, let stderr, let open = stderr.firstIndex(of: "("), let close = stderr.firstIndex(of: ")") else { return nil }
        return String(stderr[stderr.index(after: open)..<close])
    }
}

// MARK: - Regler

@Suite("fate guard: regler på GuardRequest (Claude Code)")
struct GuardRuleTests {
    func check(_ repo: TempRepo, _ call: (String, [String: Any]), cwd: String? = nil) -> HarnessOutput {
        claude(repo, call.0, call.1, cwd: cwd)
    }

    @Test func utenforRepoetSlippesGjennom() throws {
        let repo = try guardRepo(executable: false)
        let other = try TempRepo()
        let out = check(repo, write(other.path + "/notat.md", "tekst med \(machinePath)"))
        #expect(out.allowed, "\(out)")
    }

    @Test func kodeKreverExecutableNode() throws {
        let blocked = try guardRepo(executable: false)
        #expect(check(blocked, write(blocked.path + "/src/a.swift", "x")).blockedBy == "fate guard/executable-node")
        let open = try guardRepo(executable: true)
        #expect(check(open, write(open.path + "/src/a.swift", "x")).allowed)
    }

    @Test func planUtenExecutableErTillattMenUnderkatalogIkke() throws {
        let repo = try guardRepo(executable: false)
        #expect(check(repo, write(repo.path + "/plan/02-b.md", planFile("A-2"))).allowed)
        #expect(check(repo, write(repo.path + "/plan/x/02-b.md", planFile("A-2"))).blockedBy == "fate guard/executable-node")
    }

    @Test func manglendeEllerUgyldigPlanBlokkerer() throws {
        let repo = try guardRepo(executable: true)
        try repo.write("plan/02-b.md", "ikke frontmatter")
        let out = check(repo, write(repo.path + "/src/a.swift", "x"))
        #expect(out.blockedBy == "fate guard/executable-node")
        #expect(out.stderr?.contains("regelbrudd") == true)
        try repo.remove("plan")
        #expect(check(repo, write(repo.path + "/src/a.swift", "x")).stderr?.contains("plan/ mangler") == true)
    }

    @Test func nyNodeMåHaApprovedFalse() throws {
        let repo = try guardRepo(executable: false)
        let out = check(repo, write(repo.path + "/plan/02-b.md", planFile("A-2", approved: true)))
        #expect(out.blockedBy == "fate guard/protect-approved")
        let quoted = planFile("A-2").replacingOccurrences(of: "approved: false", with: "approved: \"false\"")
        #expect(check(repo, write(repo.path + "/plan/02-b.md", quoted)).blockedBy == "fate guard/protect-approved")
    }

    @Test func approvedKanIkkeEndres() throws {
        let repo = try guardRepo(executable: false)
        let p = repo.path + "/plan/01-a.md"
        #expect(check(repo, edit(p, "approved: false", "approved: true")).blockedBy == "fate guard/protect-approved")
        #expect(check(repo, edit(p, "approved: false\n", "")).blockedBy == "fate guard/protect-approved")
        #expect(check(repo, write(p, planFile("A-1", approved: true))).blockedBy == "fate guard/protect-approved")
        // Godkjent node: approved kan heller ikke trekkes tilbake av agenten.
        let approved = try guardRepo(executable: true)
        let q = approved.path + "/plan/01-a.md"
        #expect(check(approved, edit(q, "approved: true", "approved: false")).blockedBy == "fate guard/protect-approved")
    }

    @Test func førsteForekomstMotAlleForekomster() throws {
        let repo = try guardRepo(executable: false)
        try repo.write("plan/01-a.md", falseTitlePlan)
        let p = repo.path + "/plan/01-a.md"
        // Bare første forekomst: tittelen endres, approved står.
        #expect(check(repo, edit(p, "false", "true")).allowed)
        // Alle forekomster: approved endres også.
        #expect(check(repo, edit(p, "false", "true", all: true)).blockedBy == "fate guard/protect-approved")
    }

    @Test func multiEditVurderesSamlet() throws {
        let repo = try guardRepo(executable: false)
        let p = repo.path + "/plan/01-a.md"
        let edits: [[String: Any]] = [
            ["old_string": "title: \"A-1\"", "new_string": "title: \"Ny\""],
            ["old_string": "approved: false", "new_string": "approved: true"],
        ]
        #expect(check(repo, ("MultiEdit", ["file_path": p, "edits": edits])).blockedBy == "fate guard/protect-approved")
        #expect(check(repo, ("MultiEdit", ["file_path": p, "edits": Array(edits.prefix(1))])).allowed)
    }

    @Test func i1() throws {
        let unapproved = try guardRepo(executable: false)
        let out = check(unapproved, edit(unapproved.path + "/plan/01-a.md", "status: backlog", "status: active"))
        #expect(out.blockedBy == "fate guard/protect-approved")
        #expect(out.stderr?.contains("I1") == true)
        let approved = try guardRepo(executable: true)
        #expect(check(approved, edit(approved.path + "/plan/01-a.md", "status: backlog", "status: active")).allowed)
    }

    @Test func frontmatterSomIkkeKanToklesBlokkeres() throws {
        let repo = try guardRepo(executable: true)
        let out = check(repo, write(repo.path + "/plan/01-a.md", "bare tekst"))
        #expect(out.blockedBy == "fate guard/protect-approved")
        #expect(out.stderr?.contains("kan ikke tolkes") == true)
    }

    @Test func tomGammelTekstOgNotebookPåPlanBlokkeres() throws {
        let repo = try guardRepo(executable: true)
        let p = repo.path + "/plan/01-a.md"
        #expect(check(repo, edit(p, "", "x")).blockedBy == "fate guard/protect-approved")
        #expect(check(repo, ("NotebookEdit", ["notebook_path": p, "new_source": "x"])).blockedBy == "fate guard/protect-approved")
        #expect(check(repo, ("NotebookEdit", ["notebook_path": repo.path + "/nb.ipynb", "new_source": "x"])).allowed)
    }

    @Test func maskinstierBlokkeresIRepoet() throws {
        let repo = try guardRepo(executable: true)
        let out = check(repo, write(repo.path + "/docs/a.md", "se \(machinePath)"))
        #expect(out.blockedBy == "fate guard/no-machine-paths")
        let windows = "C:\\" + "Us" + "ers" + "\\someone"
        #expect(check(repo, edit(repo.path + "/plan/01-a.md", "# ", "# \(windows) ")).blockedBy == "fate guard/no-machine-paths")
        #expect(check(repo, write(repo.path + "/docs/a.md", "se ~/project eller /Users/<navn>")).allowed)
    }

    @Test func relativeStierLøsesMotCwd() throws {
        let repo = try guardRepo(executable: false)
        try repo.write("src/.keep", "")
        let out = check(repo, write("a.swift", "x"), cwd: repo.path + "/src")
        #expect(out.stderr?.contains("src/a.swift") == true)
    }

    @Test func punktumIStienSomIkkeFinnes() throws {
        let repo = try guardRepo(executable: true)
        try repo.write("src/.keep", "")
        let out = check(repo, write(repo.path + "/ny/../src/a.swift", "x"))
        #expect(out.blockedBy == "fate guard/sti")
        // `..` gjennom en katalog som finnes, løses normalt.
        #expect(check(repo, write(repo.path + "/plan/../src/a.swift", "x")).allowed)
        let blocked = try guardRepo(executable: false)
        #expect(check(blocked, write(blocked.path + "/plan/../src/a.swift", "x")).blockedBy == "fate guard/executable-node")
    }

    @Test func symlenkeInnIRepoetRegnesSomInne() throws {
        let repo = try guardRepo(executable: false)
        let links = try TempRepo()
        let link = links.path + "/lenke"
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: repo.path)
        #expect(check(repo, write(link + "/src/a.swift", "x")).blockedBy == "fate guard/executable-node")
        // Symlenke uten mål: kan ikke vurderes sikkert.
        try FileManager.default.createSymbolicLink(atPath: repo.path + "/død", withDestinationPath: links.path + "/finnes-ikke")
        #expect(check(repo, write(repo.path + "/død/a.swift", "x")).blockedBy == "fate guard/sti")
    }

    @Test func inndatafeilFeilerLukket() throws {
        let repo = try guardRepo(executable: true)
        let env = ["CLAUDE_PROJECT_DIR": repo.path]
        let bad = Guard.run(ClaudeCodeAdapter(), stdin: Data("ikke json".utf8), environment: env)
        #expect(bad.exitCode == 2 && bad.stderr?.contains("ugyldig JSON") == true)
        let unknown = Guard.run(ClaudeCodeAdapter(), stdin: claudePayload("WebFetch", ["url": "https://example.com"], cwd: repo.path), environment: env)
        #expect(unknown.exitCode == 2)
        let noPath = Guard.run(ClaudeCodeAdapter(), stdin: claudePayload("Write", ["content": "x"], cwd: repo.path), environment: env)
        #expect(noPath.exitCode == 2 && noPath.stderr?.contains("file_path") == true)
        let noRepo = try TempRepo()
        let out = Guard.run(ClaudeCodeAdapter(), stdin: claudePayload("Write", ["file_path": noRepo.path + "/a", "content": "x"], cwd: noRepo.path),
                            environment: ["CLAUDE_PROJECT_DIR": noRepo.path])
        #expect(out.exitCode == 2 && out.stderr?.contains("fant ikke git-repo") == true)
    }

    @Test func repoOverrideGårForan() throws {
        let repo = try guardRepo(executable: false)
        let other = try guardRepo(executable: true)
        let data = claudePayload("Write", ["file_path": repo.path + "/src/a.swift", "content": "x"], cwd: repo.path)
        // Med --repo til et annet repo ligger filen utenfor det, og slippes gjennom.
        #expect(Guard.run(ClaudeCodeAdapter(), stdin: data, environment: [:], repoOverride: other.path).allowed)
        #expect(Guard.run(ClaudeCodeAdapter(), stdin: data, environment: [:], repoOverride: repo.path).exitCode == 2)
    }

    @Test func gitGulvetKjørerBareReglerForAlle() throws {
        #expect(GuardEngine.rules(for: .everyone) == [.noMachinePaths])
        let repo = try guardRepo(executable: false)
        let root = try PathResolution.repoRoot(from: repo.path)
        // Mennesket setter approved: true og committer: ingen regel for alle stopper det.
        let human = GuardRequest(harness: .git, tool: "commit", target: .inside(root: root, rel: "plan/01-a.md"),
                                 operation: .write(content: planFile("A-1", approved: true), append: false))
        #expect(GuardEngine.evaluate(human, rules: GuardEngine.rules(for: .everyone)) == .allow)
        #expect(GuardEngine.evaluate(human) != .allow)
    }

    @Test func appendBrukerInnholdetFør() throws {
        let repo = try guardRepo(executable: false)
        let root = try PathResolution.repoRoot(from: repo.path)
        let append = GuardRequest(harness: .claudeCode, tool: "t", target: .inside(root: root, rel: "plan/01-a.md"),
                                  operation: .write(content: "\n# Notat\n", append: true))
        #expect(GuardEngine.evaluate(append) == .allow)
        let replace = GuardRequest(harness: .claudeCode, tool: "t", target: .inside(root: root, rel: "plan/01-a.md"),
                                   operation: .write(content: "\n# Notat\n", append: false))
        #expect(GuardEngine.evaluate(replace) != .allow)
    }
}

// MARK: - Differensialtest mot pool/hooks/*.sh

let jqAvailable = (try? run("/usr/bin/env", ["sh", "-c", "command -v jq"]).0) == 0

@Suite("fate guard ≡ pool/hooks/*.sh (Claude Code)", .enabled(if: jqAvailable, "jq mangler"))
struct GuardDifferentialTests {
    static let hooks = ["require-executable-node.sh", "protect-approved.sh", "no-machine-paths.sh"]

    /// Samlet avgjørelse fra de tre `.sh`-hookene: tillat bare hvis alle gir exit 0.
    func shellAllows(_ repo: TempRepo, _ payload: Data) throws -> Bool {
        var env = ProcessInfo.processInfo.environment
        env["CLAUDE_PROJECT_DIR"] = repo.path
        for hook in Self.hooks {
            let script = repoRoot.appending(path: "pool/hooks/\(hook)").path(percentEncoded: false)
            let (code, _) = try run("/bin/bash", [script], stdin: payload, env: env)
            if code != 0 { return false }
        }
        return true
    }

    typealias Case = (name: String, executable: Bool, setup: String?, call: @Sendable (TempRepo) -> (String, [String: Any]))
    static let cases: [Case] = [
        ("kode uten Executable", false, nil, { write($0.path + "/src/a.swift", "x") }),
        ("kode med Executable", true, nil, { write($0.path + "/src/a.swift", "x") }),
        ("ny plan approved false", false, nil, { write($0.path + "/plan/02-b.md", planFile("A-2")) }),
        ("ny plan approved true", false, nil, { write($0.path + "/plan/02-b.md", planFile("A-2", approved: true)) }),
        ("approved snus", false, nil, { edit($0.path + "/plan/01-a.md", "approved: false", "approved: true") }),
        ("approved fjernes", true, nil, { edit($0.path + "/plan/01-a.md", "approved: true\n", "") }),
        ("første forekomst", false, falseTitlePlan, { edit($0.path + "/plan/01-a.md", "false", "true") }),
        ("alle forekomster", false, falseTitlePlan, { edit($0.path + "/plan/01-a.md", "false", "true", all: true) }),
        ("I1 brudd", false, nil, { edit($0.path + "/plan/01-a.md", "status: backlog", "status: done") }),
        ("I1 ok", true, nil, { edit($0.path + "/plan/01-a.md", "status: backlog", "status: active") }),
        ("maskinsti", true, nil, { write($0.path + "/docs/a.md", machinePath) }),
        ("utenfor repoet", false, nil, { _ in write(FileManager.default.temporaryDirectory.path(percentEncoded: false) + "fate-utenfor-\(UUID().uuidString).md", machinePath) }),
        ("plan i underkatalog", false, nil, { write($0.path + "/plan/x/a.md", "x") }),
        ("ukjent fil", false, nil, { _ in ("Write", ["content": "x"]) }),
    ]

    @Test(arguments: cases.indices)
    func sammeAvgjørelse(_ i: Int) throws {
        let c = Self.cases[i]
        let repo = try guardRepo(executable: c.executable, gitInit: true)
        if let setup = c.setup { try repo.write("plan/01-a.md", setup) }
        let (tool, input) = c.call(repo)
        let payload = claudePayload(tool, input, cwd: repo.path)
        let shell = try shellAllows(repo, payload)
        let fate = Guard.run(ClaudeCodeAdapter(), stdin: payload, environment: ["CLAUDE_PROJECT_DIR": repo.path]).allowed
        #expect(shell == fate, "\(c.name): .sh \(shell ? "tillater" : "blokkerer"), fate guard \(fate ? "tillater" : "blokkerer")")
    }
}

// MARK: - agy

/// Payload med samme form som agy 1.5.14 sender (fanget empirisk, se `## Notat` i FOM-08).
func agyPayload(_ repo: TempRepo, _ tool: String, _ args: [String: Any], event: String = "PreToolUse",
                workspaces: [String]? = nil) -> Data {
    try! JSONSerialization.data(withJSONObject: [
        "hookEventName": event, "cwd": repo.path, "workspacePaths": workspaces ?? [repo.path],
        "conversationId": "c", "stepIdx": 1,
        "toolCall": ["id": "call_1", "name": tool, "args": args],
    ] as [String: Any])
}

func agy(_ data: Data) -> (decision: String?, reason: String?, exit: Int32) {
    let out = Guard.run(AgyAdapter(), stdin: data, environment: [:])
    let json = out.stdout.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: String] }
    return (json?["decision"], json?["reason"], out.exitCode)
}

@Suite("fate guard: agy-adapter")
struct AgyAdapterTests {
    @Test func tillatErAskAldriAllow() throws {
        let repo = try guardRepo(executable: true)
        let r = agy(agyPayload(repo, "write_file", ["Path": repo.path + "/src/a.swift", "Content": "x"]))
        #expect(r.decision == "ask" && r.exit == 0)
    }

    @Test func nektErDenyMedExit0() throws {
        let repo = try guardRepo(executable: false)
        let r = agy(agyPayload(repo, "write_file", ["Path": repo.path + "/src/a.swift", "Content": "x"]))
        #expect(r.decision == "deny" && r.exit == 0)
        #expect(r.reason?.contains("fate guard/executable-node") == true)
    }

    @Test func editFileErstatterAlleForekomster() throws {
        let repo = try guardRepo(executable: false)
        try repo.write("plan/01-a.md", falseTitlePlan)
        // Claude Code uten replace_all ville bare endret tittelen; agy endrer også approved.
        let r = agy(agyPayload(repo, "edit_file", ["Path": repo.path + "/plan/01-a.md", "Target": "false", "Replacement": "true"]))
        #expect(r.decision == "deny" && r.reason?.contains("protect-approved") == true)
        let ok = agy(agyPayload(repo, "edit_file", ["Path": repo.path + "/plan/01-a.md", "Target": "title: \"false\"", "Replacement": "title: \"Ny\""]))
        #expect(ok.decision == "ask")
    }

    @Test func appendLeggesTilEtterEksisterendeInnhold() throws {
        let repo = try guardRepo(executable: false)
        let p = repo.path + "/plan/01-a.md"
        #expect(agy(agyPayload(repo, "write_file", ["Path": p, "Content": "\n# Notat\n", "Append": true])).decision == "ask")
        #expect(agy(agyPayload(repo, "write_file", ["Path": p, "Content": "\n# Notat\n"])).decision == "deny")
        #expect(agy(agyPayload(repo, "write_file", ["Path": p, "Content": "\napproved: true\n", "Append": true])).decision == "ask",
                "en linje etter frontmatter endrer ikke approved")
        // Uten linjeskift havner teksten på slutten av `---`-linjen, og frontmatter kan ikke tolkes.
        #expect(agy(agyPayload(repo, "write_file", ["Path": p, "Content": "approved: true\n", "Append": true])).decision == "deny")
    }

    @Test func utenforArbeidsområdetSlippesGjennom() throws {
        let repo = try guardRepo(executable: false)
        let artifacts = try TempRepo()
        let r = agy(agyPayload(repo, "write_file", ["Path": artifacts.path + "/plan.md", "Content": machinePath]))
        #expect(r.decision == "ask")
    }

    @Test func riktigArbeidsområdeVelges() throws {
        let open = try guardRepo(executable: true)
        let blocked = try guardRepo(executable: false)
        let data = agyPayload(open, "write_file", ["Path": blocked.path + "/src/a.swift", "Content": "x"],
                              workspaces: [open.path, blocked.path])
        #expect(agy(data).decision == "deny")
    }

    @Test func inndatafeilGirDenyMedExit0() throws {
        let repo = try guardRepo(executable: true)
        for data in [
            Data("ikke json".utf8),
            agyPayload(repo, "run_command", ["CommandLine": "ls"]),
            agyPayload(repo, "write_file", ["Content": "x"]),
            agyPayload(repo, "write_file", ["Path": repo.path + "/a"], event: "PostToolUse"),
            agyPayload(repo, "edit_file", ["Path": repo.path + "/plan/01-a.md", "Target": "", "Replacement": "x"]),
        ] {
            let r = agy(data)
            #expect(r.exit == 0)
            #expect(r.decision == "deny", "\(String(decoding: data, as: UTF8.self))")
        }
        let noGit = try TempRepo()
        let r = agy(agyPayload(noGit, "write_file", ["Path": noGit.path + "/a", "Content": "x"]))
        #expect(r.decision == "deny" && r.reason?.contains("git-repo") == true)
    }
}

@Suite("pool/hooks: fail-closed wrappere")
struct WrapperTests {
    func wrapper(_ name: String, fate: String, stdin: Data) throws -> (Int32, String) {
        let p = Process(), out = Pipe(), inPipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [repoRoot.appending(path: "pool/hooks/\(name)").path(percentEncoded: false)]
        var env = ProcessInfo.processInfo.environment
        env["FATE_BIN"] = fate
        p.environment = env
        p.standardInput = inPipe
        p.standardOutput = out
        p.standardError = out
        try p.run()
        inPipe.fileHandleForWriting.write(stdin)
        try inPipe.fileHandleForWriting.close()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        return (p.terminationStatus, text)
    }

    @Test(arguments: ["missing", "exit1", "empty"])
    func agyFeilBlirDeny(_ kind: String) throws {
        let dir = try TempRepo()
        let fake = dir.path + "/fate"
        switch kind {
        case "exit1": try dir.write("fate", "#!/bin/sh\necho '{\"decision\":\"ask\"}'\nexit 1\n", executable: true)
        case "empty": try dir.write("fate", "#!/bin/sh\nexit 0\n", executable: true)
        default: break
        }
        let (code, out) = try wrapper("fate-guard-agy.sh", fate: fake, stdin: Data("{}".utf8))
        #expect(code == 0)
        let json = try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: String]
        #expect(json?["decision"] == "deny", "\(kind): \(out)")
    }

    /// Copilot slipper gjennom `{}`, tom stdout og ugyldig JSON, så alt annet enn et `fate guard`-svar blir deny.
    @Test(arguments: ["missing", "exit1", "empty", "emptyObject", "garbage"])
    func copilotFeilBlirDeny(_ kind: String) throws {
        let dir = try TempRepo()
        let fake = dir.path + "/fate"
        switch kind {
        case "exit1": try dir.write("fate", "#!/bin/sh\necho '{\"permissionDecisionReason\":\"ok\"}'\nexit 1\n", executable: true)
        case "empty": try dir.write("fate", "#!/bin/sh\nexit 0\n", executable: true)
        case "emptyObject": try dir.write("fate", "#!/bin/sh\necho '{}'\n", executable: true)
        case "garbage": try dir.write("fate", "#!/bin/sh\necho 'ikke json'\n", executable: true)
        default: break
        }
        let (code, out) = try wrapper("fate-guard-copilot.sh", fate: fake, stdin: Data("{}".utf8))
        #expect(code == 0)
        let json = try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: String]
        #expect(json?["permissionDecision"] == "deny", "\(kind): \(out)")
    }

    @Test func copilotSvarFraFateSendesVidere() throws {
        let dir = try TempRepo()
        try dir.write("fate", "#!/bin/sh\necho '{\"permissionDecisionReason\":\"fate guard: tillatt\"}'\n", executable: true)
        let (code, out) = try wrapper("fate-guard-copilot.sh", fate: dir.path + "/fate", stdin: Data("{}".utf8))
        #expect(code == 0 && out == "{\"permissionDecisionReason\":\"fate guard: tillatt\"}\n")
    }

    @Test(arguments: ["missing", "exit1"])
    func claudeFeilBlirExit2(_ kind: String) throws {
        let dir = try TempRepo()
        if kind == "exit1" { try dir.write("fate", "#!/bin/sh\nexit 1\n", executable: true) }
        let (code, out) = try wrapper("fate-guard-claude.sh", fate: dir.path + "/fate", stdin: Data("{}".utf8))
        #expect(code == 2 && out.contains("feiler lukket"))
    }
}
