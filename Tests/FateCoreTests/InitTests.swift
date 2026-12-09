import Foundation
import Testing
@testable import FateCore

private let poolPath = repoRoot.appending(path: "pool").path(percentEncoded: false)
private let realPool = RootedReader(root: poolPath, base: FileSystemReader())
private let agentsTemplate = readText(repoRoot.appending(path: "pool/templates/AGENTS.md.tmpl"))

@Suite("fate init: profilfiltrering av maler")
struct TemplateRendererTests {
    func render(_ profile: String) throws -> String {
        try TemplateRenderer.render(agentsTemplate, profile: profile, variables: ["PROSJEKT": "Demo"])
    }

    @Test(arguments: ["lett", "solo-ux", "fler-agent"])
    func markørerOgBannerFjernes(profile: String) throws {
        let out = try render(profile)
        #expect(!out.contains("fom:profil"))
        #expect(!out.contains("fate-of-man-mal"))
        #expect(out.hasPrefix("# AGENTS.md — Demo\n"))
        #expect(!out.contains("{{PROSJEKT}}"))
        #expect(out.contains("Stopp-port"))
    }

    @Test func lettFårIkkePlan() throws {
        let out = try render("lett")
        #expect(!out.contains("plan/"))
        #expect(!out.contains("Flere agenter"))
    }

    @Test func soloUxFårPlanMenIkkeFlereAgenter() throws {
        let out = try render("solo-ux")
        #expect(out.contains("Én node av gangen"))
        #expect(out.contains("[`plan/`](./plan/) — Noder"))
        #expect(!out.contains("Flere agenter"))
    }

    @Test func flerAgentFårBegge() throws {
        let out = try render("fler-agent")
        #expect(out.contains("Én node av gangen"))
        #expect(out.contains("## 4. Flere agenter"))
    }

    @Test func andreFeltStårIgjen() throws {
        let fields = TemplateRenderer.unfilled(try render("solo-ux"))
        #expect(fields.contains("{{Prosjektets egne invarianter.}}"))
        #expect(!fields.contains("{{PROSJEKT}}"))
    }

    @Test func blokkUtenTreffFjernesHelt() throws {
        let text = "a\n<!-- fom:profil x -->\nb\n<!-- /fom:profil -->\nc\n"
        #expect(try TemplateRenderer.render(text, profile: "y") == "a\nc\n")
        #expect(try TemplateRenderer.render(text, profile: "x") == "a\nb\nc\n")
    }

    @Test func markørfeil() {
        #expect(throws: RenderError.unclosedBlock(line: 1)) { try TemplateRenderer.render("<!-- fom:profil a -->\nx", profile: "a") }
        #expect(throws: RenderError.nestedBlock(line: 2)) {
            try TemplateRenderer.render("<!-- fom:profil a -->\n<!-- fom:profil b -->\n<!-- /fom:profil -->", profile: "a")
        }
        #expect(throws: RenderError.unexpectedClose(line: 2)) { try TemplateRenderer.render("x\n<!-- /fom:profil -->", profile: "a") }
        #expect(throws: RenderError.emptyProfileList(line: 1)) { try TemplateRenderer.render("<!-- fom:profil -->\n<!-- /fom:profil -->", profile: "a") }
    }
}

@Suite("fate init: plan fra kopieringstabellen")
struct InitPlannerTests {
    /// En liten syntetisk pool med én profil.
    let pool = InMemoryReader(files: [
        "profiles/p/PROFILE.md": """
        | Kilde (`pool/`) | Mål (i repoet) |
        | :--- | :--- |
        | `templates/A.md.tmpl` | `A.md` |
        | `skills/s/` | `.claude/skills/s/` |
        | `hooks/h.sh` | `.claude/hooks/h.sh` |
        """,
        "templates/A.md.tmpl": "# {{PROSJEKT}}\n<!-- fom:profil q -->\nbare q\n<!-- /fom:profil -->\n{{Fyll ut}}\n",
        "skills/s/SKILL.md": "skill\n",
        "skills/s/ref/x.md": "ref\n",
        "hooks/h.sh": "#!/bin/sh\n",
    ], executables: ["hooks/h.sh"])
    let vars = ["PROSJEKT": "Demo"]

    func plan(_ repo: [String: String], executables: Set<String> = [], force: Bool = false) throws -> InitPlan {
        try InitPlanner.plan(pool: pool, repo: InMemoryReader(files: repo, executables: executables),
                             profile: "p", variables: vars, force: force)
    }

    @Test func tomtRepoGirBareCreate() throws {
        let p = try plan([:])
        #expect(p.actions.map(\.path) == ["A.md", ".claude/skills/s/SKILL.md", ".claude/skills/s/ref/x.md", ".claude/hooks/h.sh"])
        #expect(p.writes.count == 4)
        #expect(p.skipped.isEmpty)
        let a = try #require(p.writes.first { $0.path == "A.md" })
        #expect(a.content == "# Demo\n{{Fyll ut}}\n")
        #expect(p.writes.first { $0.path == ".claude/hooks/h.sh" }?.executable == true)
        #expect(p.writes.first { $0.path == ".claude/skills/s/SKILL.md" }?.executable == false)
        #expect(p.unfilled == [UnfilledFields(path: "A.md", fields: ["{{Fyll ut}}"])])
    }

    @Test func likFilErUnchangedUlikErSkip() throws {
        let p = try plan(["A.md": "# Demo\n{{Fyll ut}}\n", ".claude/skills/s/SKILL.md": "min egen\n"])
        #expect(p.actions.first { $0.path == "A.md" } == .unchanged(path: "A.md"))
        guard case .skip(let f, .differs)? = p.actions.first(where: { $0.path == ".claude/skills/s/SKILL.md" }) else {
            Issue.record("forventet skip"); return
        }
        #expect(f.content == "skill\n")
        #expect(p.skipped.count == 1)
        #expect(!p.writes.contains { $0.path == ".claude/skills/s/SKILL.md" })
    }

    @Test func forceOverskriverUlikFil() throws {
        let p = try plan([".claude/skills/s/SKILL.md": "min egen\n"], force: true)
        guard case .overwrite(_, .differs)? = p.actions.first(where: { $0.path == ".claude/skills/s/SKILL.md" }) else {
            Issue.record("forventet overwrite"); return
        }
        #expect(p.skipped.isEmpty)
    }

    @Test func likHookSomIkkeErKjørbarErSkip() throws {
        let p = try plan([".claude/hooks/h.sh": "#!/bin/sh\n"])
        #expect(p.actions.contains { if case .skip(_, .notExecutable) = $0 { true } else { false } })
        let ok = try plan([".claude/hooks/h.sh": "#!/bin/sh\n"], executables: [".claude/hooks/h.sh"])
        #expect(ok.actions.contains(.unchanged(path: ".claude/hooks/h.sh")))
    }

    @Test func katalogEllerFilForelderOverskrivesAldri() throws {
        let p = try plan(["A.md/x": "", ".claude": "fil"], force: true)
        #expect(p.actions.contains { if case .skip(let f, .isDirectory) = $0 { f.path == "A.md" } else { false } })
        #expect(p.actions.contains { if case .skip(let f, .parentNotDirectory) = $0 { f.path == ".claude/hooks/h.sh" } else { false } })
        #expect(p.writes.isEmpty)
    }

    @Test func skippetMalGirIkkeUnfilled() throws {
        #expect(try plan(["A.md": "annet"]).unfilled.isEmpty)
    }

    @Test func ukjentProfil() {
        #expect(throws: InitError.unknownProfile("nei", available: ["p"])) {
            try InitPlanner.plan(pool: pool, repo: InMemoryReader(files: [:]), profile: "nei", variables: vars)
        }
    }

    @Test func manglendeKildeOgUtryggMål() {
        func pool(_ row: String) -> InMemoryReader {
            InMemoryReader(files: ["profiles/p/PROFILE.md": "| `\(row.split(separator: " ")[0])` | `\(row.split(separator: " ")[1])` |\n", "x": "x"])
        }
        let empty = InMemoryReader(files: [:])
        #expect(throws: InitError.sourceMissing("y")) { try InitPlanner.plan(pool: pool("y a"), repo: empty, profile: "p", variables: [:]) }
        #expect(throws: InitError.unsafeTarget("../a")) { try InitPlanner.plan(pool: pool("x ../a"), repo: empty, profile: "p", variables: [:]) }
        #expect(throws: InitError.unsafeTarget("/a")) { try InitPlanner.plan(pool: pool("x /a"), repo: empty, profile: "p", variables: [:]) }
    }

    @Test func dobbeltMål() {
        let pool = InMemoryReader(files: ["profiles/p/PROFILE.md": "| `x` | `a` |\n| `x` | `a` |\n", "x": "x"])
        #expect(throws: InitError.duplicateTarget("a")) {
            try InitPlanner.plan(pool: pool, repo: InMemoryReader(files: [:]), profile: "p", variables: [:])
        }
    }

    @Test func renderfeilGirInitError() {
        let pool = InMemoryReader(files: ["profiles/p/PROFILE.md": "| `templates/t` | `t` |\n", "templates/t": "<!-- fom:profil a -->\n"])
        #expect(throws: InitError.render(path: "templates/t", .unclosedBlock(line: 1))) {
            try InitPlanner.plan(pool: pool, repo: InMemoryReader(files: [:]), profile: "p", variables: [:])
        }
    }
}

@Suite("fate init: den ekte poolen")
struct InitRealPoolTests {
    @Test func copyRowsOgCopyTargetsStemmer() {
        let text = readText(repoRoot.appending(path: "pool/profiles/solo-ux/PROFILE.md"))
        let rows = ProfileCheck.copyRows(text)
        #expect(rows.map(\.target) == ProfileCheck.copyTargets(text))
        #expect(rows.first == CopyRow(source: "templates/AGENTS.md.tmpl", target: "AGENTS.md"))
    }

    @Test(arguments: ["lett", "solo-ux", "fler-agent"])
    func helProfilPåTomtRepo(profile: String) throws {
        let p = try InitPlanner.plan(pool: realPool, repo: InMemoryReader(files: [:]), profile: profile, variables: ["PROSJEKT": "Demo"])
        #expect(p.skipped.isEmpty)
        #expect(p.writes.count == p.actions.count)
        // Hver mål i tabellen er dekket: filer direkte, kataloger med minst én fil.
        let targets = ProfileCheck.profiles(pool: realPool).first { $0.name == profile }!.targets
        for t in targets {
            #expect(p.writes.contains { t.hasSuffix("/") ? $0.path.hasPrefix(t) : $0.path == t }, "\(t)")
        }
        let agents = try #require(p.writes.first { $0.path == "AGENTS.md" })
        #expect(!agents.content.contains("fom:"))
        // Kjørbar-biten følger kilden (`hooks/lib/common.sh` blir sourcet og er ikke kjørbar).
        for w in p.writes {
            #expect(w.executable == realPool.isExecutable(w.source), "\(w.path)")
        }
        #expect(p.writes.contains { $0.path.hasPrefix(".claude/hooks/") && $0.executable })
        #expect(p.gitHooksDirectory == (profile == "lett" ? nil : ".githooks"))
    }

    @Test(arguments: ["solo-ux", "fler-agent"])
    func hardPortTrioenInstalleres(profile: String) throws {
        let p = try InitPlanner.plan(pool: realPool, repo: InMemoryReader(files: [:]), profile: profile, variables: [:])
        let executables = Set(p.writes.filter(\.executable).map(\.path))
        #expect(executables.isSuperset(of: [".claude/hooks/fate-guard-claude.sh", ".agents/hooks/fate-guard-agy.sh",
                                            ".github/hooks/fate-guard-copilot.sh", ".githooks/pre-commit",
                                            ".githooks/pre-merge-commit"]))
        let paths = Set(p.writes.map(\.path))
        #expect(paths.isSuperset(of: [".claude/settings.json", ".agents/hooks.json", ".github/hooks/fate-guard.json"]))
        #expect(!paths.contains { $0.hasSuffix("require-executable-node.sh") || $0.contains("/lib/") })
    }
}

@Suite("fate init: lokal core.hooksPath")
struct HooksPathTests {
    let pool = InMemoryReader(files: [
        "profiles/p/PROFILE.md": "| `git-hooks/pre-commit` | `.githooks/pre-commit` |\n",
        "git-hooks/pre-commit": "#!/bin/sh\n",
    ], executables: ["git-hooks/pre-commit"])

    func plan(_ repo: [String: String] = [:]) throws -> InitPlan {
        try InitPlanner.plan(pool: pool, repo: InMemoryReader(files: repo), profile: "p", variables: [:])
    }

    @Test func settesBareNårDenIkkeErSatt() throws {
        let p = try plan()
        #expect(HooksPathStep.decide(plan: p, current: nil) == .set(".githooks"))
        #expect(HooksPathStep.decide(plan: p, current: "") == .set(".githooks"))
        #expect(HooksPathStep.decide(plan: p, current: "./.githooks/") == .unchanged(".githooks"))
        #expect(HooksPathStep.decide(plan: p, current: "hooks") == .conflict(current: "hooks", wanted: ".githooks"))
        #expect(HooksPathStep.decide(plan: p, current: "hooks").isConflict)
    }

    @Test func hoppetOverPreCommitAktiveresIkke() throws {
        let p = try plan([".githooks/pre-commit": "min egen\n"])
        #expect(HooksPathStep.decide(plan: p, current: nil) == .hookSkipped(wanted: ".githooks"))
    }

    @Test func profilUtenGitGulvRørerIkkeHooksPath() throws {
        let lett = try InitPlanner.plan(pool: realPool, repo: InMemoryReader(files: [:]), profile: "lett", variables: [:])
        #expect(HooksPathStep.decide(plan: lett, current: nil) == .notNeeded)
    }
}
