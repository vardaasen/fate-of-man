import Foundation

/// Evaluerer reglene på en harness-nøytral `GuardRequest`. Første regel som nekter, avgjør.
public enum GuardEngine {
    /// Rekkefølgen følger de koblede hookene i `pool/hooks/settings.example.json`.
    public static let order: [GuardRule] = [.executableNode, .protectApproved, .noMachinePaths]

    public static func evaluate(_ request: GuardRequest, rules: [GuardRule] = order,
                                reader: some RepoReader = FileSystemReader()) -> GuardDecision {
        switch request.action {
        case .file(let target, let operation):
            return evaluateFile(target: target, operation: operation, rules: rules, reader: reader)
        case .shell(let shell):
            return evaluateShell(shell, rules: rules, reader: reader)
        }
    }

    private static func evaluateFile(target: GuardTarget, operation: FileOperation, rules: [GuardRule],
                                     reader: some RepoReader) -> GuardDecision {
        switch target {
        case .outside:
            return .allow
        case .unresolvable(let why):
            return .deny(rule: nil, reason: why)
        case .inside(let root, let rel):
            let repo = RootedReader(root: root, base: reader)
            for rule in order where rules.contains(rule) {
                if let reason = check(rule, rel: rel, operation: operation, repo: repo) {
                    return .deny(rule: rule, reason: reason)
                }
            }
            return .allow
        }
    }

    /// Evaluerer en skallkommando før kjøring (`PreToolUse`).
    /// Hvitlistede lesekommandoer tillates alltid. Alt annet krever Executable node og sjekkes
    /// også mot den raske forhåndssjekken (heuristikk); det deterministiske vernet er `ShellAudit` i `PostToolUse`.
    private static func evaluateShell(_ shell: ShellCommand, rules: [GuardRule], reader: some RepoReader) -> GuardDecision {
        guard ShellPolicy.classify(shell.command) == .mutating else {
            return .allow
        }
        let repo = RootedReader(root: shell.root, base: reader)
        if rules.contains(.executableNode), let reason = executableNode("skallkommando", repo) {
            return .deny(rule: .executableNode, reason: reason)
        }
        if let hit = ShellPolicy.heuristicPreCheck(shell.command), rules.contains(hit.rule) {
            return .deny(rule: hit.rule, reason: hit.reason)
        }
        return .allow
    }

    /// Regler som gjelder `scope` (git-gulvet bruker bare `.everyone`).
    public static func rules(for scope: RuleScope) -> [GuardRule] {
        order.filter { $0.scope == scope }
    }

    /// En plan-node direkte under `plan/` (ikke i underkataloger).
    static func isPlanFile(_ rel: String) -> Bool {
        rel.hasPrefix("plan/") && rel.hasSuffix(".md") && !rel.dropFirst(5).contains("/")
    }

    /// `nil` betyr at regelen tillater; ellers grunnen til nekt.
    static func check(_ rule: GuardRule, rel: String, operation: FileOperation, repo: some RepoReader) -> String? {
        switch rule {
        case .executableNode: executableNode(rel, repo)
        case .protectApproved: protectApproved(rel, operation, repo)
        case .noMachinePaths: noMachinePaths(rel, operation)
        }
    }

    // MARK: executable-node

    static func executableNode(_ rel: String, _ repo: some RepoReader) -> String? {
        // Plan-filer slipper alltid gjennom her; skrivingen vernes av protect-approved.
        if isPlanFile(rel) { return nil }
        guard repo.kind(of: "plan") == .directory else {
            return "plan/ mangler i repoet – ingen node kan være Executable"
        }
        let report: CheckReport
        do throws(ReadError) {
            report = try PlanChecker.check(at: "plan", reader: repo)
        } catch {
            return "kunne ikke lese plan/ (\(error.path): \(error.message)) – feiler lukket"
        }
        guard let graph = report.graph else {
            return "plan/ har \(report.diagnostics.count) regelbrudd, så ingen node kan være Executable (kjør `fate check`)"
        }
        guard !graph.executable.isEmpty else {
            return "ingen Executable node i plan/. Skriv en plan i plan/ og be mennesket sette approved: true før du endrer \(rel.isEmpty ? "repoet" : rel)."
        }
        return nil
    }

    // MARK: protect-approved

    static func protectApproved(_ rel: String, _ operation: FileOperation, _ repo: some RepoReader) -> String? {
        guard isPlanFile(rel) else { return nil }
        let before: String?
        switch repo.kind(of: rel) {
        case .file:
            guard let text = repo.text(rel) else { return "\(rel): kan ikke lese filen – feiler lukket" }
            before = text
        case .missing:
            before = nil
        case .directory:
            return "\(rel) er en katalog – feiler lukket"
        }
        let after: String
        do throws(GuardFailure) {
            after = try operation.apply(to: before)
        } catch {
            return "\(rel): \(error.message) – feiler lukket"
        }

        let beforeApproved = before.flatMap { try? FrontmatterParser.parse($0) }?["approved"]?.value
        let afterFront: RawFrontmatter
        do throws(FrontmatterError) {
            afterFront = try FrontmatterParser.parse(after)
        } catch {
            return "\(rel): frontmatter etter endringen kan ikke tolkes (linje \(error.line): \(error.message)), så approved kan ikke verifiseres – feiler lukket"
        }
        let afterApproved = afterFront["approved"]?.value
        let afterStatus = afterFront["status"]?.value

        if before != nil, let beforeApproved, afterApproved != beforeApproved {
            return "\(rel): approved kan bare endres av mennesket (\(show(beforeApproved)) → \(show(afterApproved)))."
        }
        if beforeApproved == nil, afterApproved != .bool(false) {
            return "\(rel): en ny node må opprettes med approved: false (fikk \(show(afterApproved))). Mennesket godkjenner."
        }
        if case .string(let s)? = afterStatus, let status = NodeStatus(rawValue: s), status.requiresApproval,
           afterApproved != .bool(true) {
            return "\(rel): status \(s) krever approved: true (I1)."
        }
        return nil
    }

    private static func show(_ value: YAMLValue?) -> String {
        switch value {
        case nil: "<mangler>"
        case .null?: "null"
        case .bool(let b)?: b ? "true" : "false"
        case .int(let i)?: String(i)
        case .float(let d)?: String(d)
        case .string(let s)?: "\"\(s)\""
        case .sequence?: "<liste>"
        }
    }

    // MARK: no-machine-paths

    /// Personlige hjemmekatalog-stier. Satt sammen av deler, så kildekoden selv ikke treffer.
    static func machinePathPattern() -> NSRegularExpression {
        let u = "Us" + "ers", h = "ho" + "me", seg = "[A-Za-z0-9._-]+"
        let pattern = "/\(u)/\(seg)|/\(h)/\(seg)|[A-Za-z]:\\\\\(u)\\\\\(seg)"
        return try! NSRegularExpression(pattern: pattern)
    }

    /// Første maskinsti i `text`, eller `nil`.
    public static func firstMachinePath(in text: String) -> String? {
        let range = NSRange(text.startIndex..., in: text)
        guard let m = machinePathPattern().firstMatch(in: text, range: range), let r = Range(m.range, in: text) else { return nil }
        return String(text[r])
    }

    static func noMachinePaths(_ rel: String, _ operation: FileOperation) -> String? {
        guard let hit = firstMachinePath(in: operation.newText) else { return nil }
        return "\(rel): inneholder maskinsti (\(hit)). Bruk en plassholder i stedet."
    }
}
