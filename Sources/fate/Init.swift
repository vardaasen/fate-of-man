import FateCore
import Foundation

/// `fate init`: utfører planen fra `InitPlanner` (FateCore leser bare). Planen bygges helt før noe
/// skrives, så bruks-, lese- og renderfeil (exit 2) etterlater repoet urørt. Git kalles bare med
/// `--local`; globale innstillinger røres aldri.
enum InitCommand {
    static func run(_ options: InitOptions) -> Int32 {
        guard let poolPath = options.pool ?? ProcessInfo.processInfo.environment["FATE_POOL"] else {
            printError("fate init: krever en pool (--pool <katalog> eller FATE_POOL)")
            return 2
        }
        guard FileSystemReader().kind(of: poolPath + "/profiles") == .directory else {
            printError("fate init: `\(poolPath)` er ingen pool (mangler profiles/)")
            return 2
        }
        guard let root = repoRoot(options.repo) else { return 2 }

        let name = options.name ?? URL(fileURLWithPath: root).lastPathComponent
        let plan: InitPlan
        do throws(InitError) {
            plan = try InitPlanner.plan(pool: RootedReader(root: poolPath, base: FileSystemReader()),
                                        repo: RootedReader(root: root, base: FileSystemReader()),
                                        profile: options.profile, variables: ["PROSJEKT": name], force: options.force)
        } catch {
            printError("fate init: \(error.message)")
            return 2
        }
        let runner = GitRunner(repo: root, environment: .isolated)
        let current: String?
        do throws(GitError) {
            current = try runner.localConfig("core.hooksPath")
        } catch {
            printError("fate init: kunne ikke lese lokal core.hooksPath (\(error.message))")
            return 2
        }
        let hooksPath = HooksPathStep.decide(plan: plan, current: current)

        if !options.dryRun {
            for file in plan.writes {
                do {
                    try write(file, root: root)
                } catch {
                    printError("fate init: kunne ikke skrive \(file.path): \(error.localizedDescription)")
                    return 2
                }
            }
            if case .set(let dir) = hooksPath,
               (try? runner.run(["config", "--local", "core.hooksPath", dir])) == nil {
                printError("fate init: kunne ikke sette lokal core.hooksPath til \(dir)")
                return 2
            }
        }

        let report = InitReport(plan: plan, hooksPath: hooksPath, options: options, root: root, pool: poolPath, name: name)
        if options.format == .json {
            print(JSONOutput.render(Envelope(command: "init", ok: report.ok, diagnostics: [], data: report)))
        } else {
            print(report.text)
        }
        return report.ok ? 0 : 1
    }

    /// Fysisk rot i git-repoet. `--repo` må være selve roten, ikke en underkatalog.
    private static func repoRoot(_ repo: String) -> String? {
        let absolute = repo.hasPrefix("/") ? repo : FileManager.default.currentDirectoryPath + "/" + repo
        guard FileSystemReader().kind(of: absolute) == .directory, let physical = try? PathResolution.physical(absolute) else {
            printError("fate init: `\(repo)` er ikke en katalog")
            return nil
        }
        // Bare «ikke et git-repo» får hintet om `git init`. Git sin egen melding vises alltid, så en
        // ødelagt config ikke ser ut som et manglende repo, og mangler git, sies det rett ut.
        let top: String
        do throws(GitError) {
            top = try GitRunner.repoRoot(from: physical, environment: .isolated)
        } catch .notAGitRepo(_, let stderr) {
            printError("fate init: `\(repo)` er ikke et git-repo (kjør `git init` først)" + (stderr.isEmpty ? "" : "; git: \(stderr)"))
            return nil
        } catch {
            printError("fate init: \(error.message)")
            return nil
        }
        guard top == physical else {
            printError("fate init: `\(repo)` er en underkatalog i et git-repo; bruk roten")
            return nil
        }
        return physical
    }

    private static func write(_ file: InitFile, root: String) throws {
        let url = URL(fileURLWithPath: root).appending(path: file.path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(file.content.utf8).write(to: url, options: .atomic)
        if file.executable {
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path(percentEncoded: false))
        }
    }
}

/// Rapporten for `fate init` (JSON under `data`, eller tekst).
struct InitReport: Encodable {
    /// Hva `fate init` gjør med én fil. Rå-verdiene er JSON-verdiene i `actions[].action`.
    enum ActionKind: String, Encodable, CaseIterable {
        case create, overwrite, unchanged, skip
    }
    struct Action: Encodable {
        let path: String
        let action: ActionKind
        let reason: SkipReason?
        let source: String?
    }
    /// Rå-verdiene er JSON-verdiene i `hooks_path.action`.
    enum HooksPathAction: String, Encodable {
        case notNeeded = "not_needed"
        case set, unchanged, conflict
        case hookSkipped = "hook_skipped"
    }
    struct HooksPath: Encodable {
        let action: HooksPathAction
        let value: String?
        let current: String?
    }
    struct Unfilled: Encodable {
        let path: String
        let fields: [String]
    }

    let profile: String
    let repo: String
    let pool: String
    let name: String
    let dryRun: Bool
    let actions: [Action]
    let hooksPath: HooksPath
    let unfilled: [Unfilled]
    let nextSteps: [String]
    let ok: Bool

    private enum CodingKeys: String, CodingKey {
        case profile, repo, pool, name, actions, unfilled
        case dryRun = "dry_run"
        case hooksPath = "hooks_path"
        case nextSteps = "next_steps"
    }

    init(plan: InitPlan, hooksPath step: HooksPathStep, options: InitOptions, root: String, pool: String, name: String) {
        profile = plan.profile
        repo = root
        self.pool = pool
        self.name = name
        dryRun = options.dryRun
        actions = plan.actions.map { a in
            switch a {
            case .create(let f): Action(path: f.path, action: .create, reason: nil, source: f.source)
            case .unchanged(let p): Action(path: p, action: .unchanged, reason: nil, source: nil)
            case .skip(let f, let r): Action(path: f.path, action: .skip, reason: r, source: f.source)
            case .overwrite(let f, let r): Action(path: f.path, action: .overwrite, reason: r, source: f.source)
            }
        }
        hooksPath = switch step {
        case .notNeeded: HooksPath(action: .notNeeded, value: nil, current: nil)
        case .set(let d): HooksPath(action: .set, value: d, current: nil)
        case .unchanged(let d): HooksPath(action: .unchanged, value: d, current: d)
        case .conflict(let c, let w): HooksPath(action: .conflict, value: w, current: c)
        case .hookSkipped(let w): HooksPath(action: .hookSkipped, value: w, current: nil)
        }
        unfilled = plan.unfilled.map { Unfilled(path: $0.path, fields: $0.fields) }
        ok = plan.skipped.isEmpty && !step.isConflict

        var steps: [String] = []
        let skipped = plan.skipped
        if !skipped.isEmpty {
            steps.append("\(skipped.count) fil(er) finnes allerede og ble ikke rørt: flett inn innholdet fra poolen for hånd, eller kjør på nytt med --force")
        }
        if skipped.contains(where: { $0.path == ".claude/settings.json" }) {
            steps.append("Flett PreToolUse-oppsettet fra pool/hooks/settings.fate-guard.example.json inn i .claude/settings.json")
        }
        switch step {
        case .conflict(let c, let w):
            steps.append("Lokal core.hooksPath er `\(c)` og er ikke endret: kopier \(w)/pre-commit dit, eller kjør `git config --local core.hooksPath \(w)`")
        case .hookSkipped(let w):
            steps.append("\(w)/pre-commit finnes og er ulik git-gulvet, så core.hooksPath er ikke satt")
        case .notNeeded, .set, .unchanged:
            break
        }
        if !unfilled.isEmpty {
            steps.append("Fyll ut {{…}}-feltene som står igjen (se unfilled)")
        }
        if plan.actions.contains(where: { $0.path.hasPrefix("plan/") }) {
            steps.append("Bare mennesket setter approved: true på en node i plan/. Inntil en node er Executable, blokkerer fate-guard agentskriving utenfor plan/")
        }
        if plan.actions.contains(where: { $0.path.hasSuffix("fate-guard-claude.sh") || $0.path.hasSuffix("pre-commit") }) {
            steps.append("Hookene krever `fate` i PATH (eller FATE_BIN). Copilot kjører repo-hooks bare i en klarert mappe")
        }
        steps.append("Verifiser med `fate scan --profile \(plan.profile) --pool <pool>`")
        nextSteps = steps
    }

    var text: String {
        var lines = ["fate init --profile \(profile)\(dryRun ? " (tørrkjøring: ingenting er skrevet)" : "")"]
        for a in actions {
            let detail = [a.reason?.rawValue, a.source.map { "kilde \($0)" }].compactMap { $0 }.joined(separator: "; ")
            let label = a.action.rawValue.padding(toLength: 10, withPad: " ", startingAt: 0)
            let showsDetail = a.action == .skip || a.action == .overwrite
            lines.append("  \(label) \(a.path)\(showsDetail ? " (\(detail))" : "")")
        }
        switch hooksPath.action {
        case .set: lines.append("git: lokal core.hooksPath → \(hooksPath.value ?? "")")
        case .unchanged: lines.append("git: lokal core.hooksPath er allerede \(hooksPath.value ?? "")")
        case .conflict: lines.append("git: lokal core.hooksPath er \(hooksPath.current ?? "") (ikke endret; ønsket \(hooksPath.value ?? ""))")
        case .hookSkipped: lines.append("git: core.hooksPath ikke satt (pre-commit ble hoppet over)")
        case .notNeeded: break
        }
        if !unfilled.isEmpty {
            lines.append("Felt å fylle ut:")
            lines += unfilled.map { "  \($0.path): \($0.fields.joined(separator: ", "))" }
        }
        let counts = Dictionary(grouping: actions, by: \.action).mapValues(\.count)
        lines.append("Oppsummert: " + ActionKind.allCases.map { "\(counts[$0] ?? 0) \($0.rawValue)" }.joined(separator: ", "))
        lines.append("Neste steg:")
        lines += nextSteps.map { "  - \($0)" }
        return lines.joined(separator: "\n")
    }
}
