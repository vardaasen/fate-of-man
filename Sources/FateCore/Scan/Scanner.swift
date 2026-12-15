/// Valg for `fate scan`.
public struct ScanOptions: Sendable, Hashable {
    /// Pool-katalog (med `profiles/`). `nil`: bruk repoets egen `pool/` hvis den finnes.
    public var pool: String?
    /// Profilnavn. Når det er gitt, er manglende profilfiler funn.
    public var profile: String?

    public init(pool: String? = nil, profile: String? = nil) {
        self.pool = pool
        self.profile = profile
    }
}

public enum ScanError: Error, Sendable, Hashable {
    case notADirectory(String)
    case unknownProfile(String, available: [String])
    case noPool(profile: String)

    /// Melding til mennesket, uten prefiks (CLI-en setter `fate: ` foran).
    public var message: String {
        switch self {
        case .notADirectory(let path): "`\(path)` er ikke en katalog"
        case .unknownProfile(let name, let available): "ukjent profil `\(name)`; finnes: \(available.joined(separator: ", "))"
        case .noPool(let name): "--profile \(name) krever en pool (--pool eller FATE_POOL)"
        }
    }
}

/// Bevisene og funnene per kontroll-lag, i rekkefølgen de legges til.
private struct LayerCollection {
    private(set) var evidence: [ControlLayer: [Evidence]] = [:]
    private(set) var findings: [ControlLayer: [Finding]] = [:]

    mutating func add(_ layer: ControlLayer, _ evidence: Evidence) {
        self.evidence[layer, default: []].append(evidence)
    }

    /// Et bevis som gjelder alle aktører.
    mutating func add(_ layer: ControlLayer, _ enforcement: Enforcement, _ path: String, _ detail: String) {
        add(layer, Evidence(enforcement: enforcement, path: path, detail: detail))
    }

    mutating func fail(_ layer: ControlLayer, _ code: FindingCode, _ path: String?, _ message: String) {
        findings[layer, default: []].append(Finding(code: code, path: path, message: message))
    }

    mutating func merge(_ wiring: WiringResult) {
        for (layer, evidence) in wiring.evidence { add(layer, evidence) }
        for (layer, finding) in wiring.findings { findings[layer, default: []].append(finding) }
    }

    func reports() -> [LayerReport] {
        ControlLayer.allCases.map { layer in
            let ev = evidence[layer] ?? []
            return LayerReport(layer: layer, enforcement: Scanner.layerEnforcement(ev),
                               evidence: ev, findings: findings[layer] ?? [])
        }
    }
}

/// Hva en harness-rad faller tilbake til på et lag der harnessen ikke har eget bevis.
private struct HarnessFallback {
    let stopPort: Bool
    let planValid: Bool

    func enforcement(_ layer: ControlLayer, _ harness: HarnessID) -> Enforcement {
        // Git-gulvet har ingen myk regel å falle tilbake på: uten hook skjer ingenting ved commit/merge.
        if harness == .git { return .mangler }
        switch layer {
        case .l2: return stopPort ? .mykRegel : .mangler
        case .l3: return planValid ? .mykRegel : .mangler
        default: return .mangler
        }
    }
}

/// Skrivebeskyttet skanner for de fem kontroll-lagene. Den leser bare gjennom `RepoReader`, som ikke
/// har noen skriveoperasjoner.
public enum Scanner {
    /// Lagene sjekkes i rekkefølge: L1, L2 (Stopp-port), L3, så harnessene (Claude Code, agy, Copilot,
    /// git-gulvet), skills og L5. Bevisene i et lag og notatene står i den rekkefølgen.
    public static func scan(root: String, options: ScanOptions = ScanOptions(),
                            reader: some RepoReader = FileSystemReader()) throws(ScanError) -> ScanReport {
        guard reader.kind(of: root) == .directory else { throw ScanError.notADirectory(root) }
        let repo = RootedReader(root: root, base: reader)
        let agents = repo.text("AGENTS.md")
        let stopPort = agents?.localizedCaseInsensitiveContains("stopp-port") ?? false
        let avoidTable = repo.text(AvoidTerms.begreperPath).flatMap(AvoidTerms.parseTable)

        var layers = LayerCollection()
        checkIntent(agents, avoidTable: avoidTable, repo: repo, into: &layers)
        if agents != nil { checkStopPort(stopPort, into: &layers) }
        let plan = checkPlan(repo, into: &layers)

        let claude = ClaudeWiring.scan(repo)
        let agy = AgyWiring.scan(repo)
        let (copilot, copilotNotes) = CopilotWiring.scan(repo)
        let (git, gitNotes) = GitFloor.scan(repo)
        for wiring in [claude, agy, copilot, git] { layers.merge(wiring) }
        checkSkills(Harness.skills(repo), into: &layers)
        checkVerification(repo, into: &layers)

        let drift = ContractDriftCheck.check(repo)
        let avoid = avoidTerms(repo, table: avoidTable)
        let profile = try profileCheck(repo, options: options, reader: reader)

        let fallback = HarnessFallback(stopPort: stopPort, planValid: plan.valid)
        let wirings: [(HarnessID, WiringResult)] = [(.claudeCode, claude), (.agy, agy), (.copilot, copilot), (.git, git)]
        let harnesses = wirings.map { id, wiring in
            harnessReport(id, layers: layers, findings: wiring.findings.map(\.1), fallback: fallback)
        }
        let notes = copilotNotes + gitNotes + [avoid.note, profile.note].compactMap { $0 }
        return ScanReport(layers: layers.reports(), harnesses: harnesses, contractDrift: drift, avoidTerms: avoid.hits,
                          avoidUnchecked: avoid.unchecked, profile: profile.report, planDiagnostics: plan.diagnostics,
                          notes: notes)
    }

    /// L1 — intensjon og invarianter: kontrakten og domenespråket.
    private static func checkIntent(_ agents: String?, avoidTable: AvoidTerms.Table?, repo: some RepoReader,
                                    into layers: inout LayerCollection) {
        if let agents {
            layers.add(.l1, .mykRegel, "AGENTS.md", "prosjektkontrakt")
            if hasHeading(agents, containing: "invariant") {
                layers.add(.l1, .mykRegel, "AGENTS.md", "seksjon med invarianter")
            } else {
                layers.fail(.l1, .invariantsMissing, "AGENTS.md", "ingen overskrift med «invariant»")
            }
        } else {
            layers.fail(.l1, .agentsMissing, "AGENTS.md", "AGENTS.md mangler")
        }
        if repo.kind(of: AvoidTerms.begreperPath) == .file {
            let count = avoidTable.map { $0.rules.count + $0.unchecked.count } ?? 0
            layers.add(.l1, .mykRegel, AvoidTerms.begreperPath, "domenespråk med \(count) _Avoid_-term(er)")
        } else {
            layers.fail(.l1, .begreperMissing, AvoidTerms.begreperPath, "domenespråket mangler")
        }
    }

    /// L2 — fase- og godkjenningsport: Stopp-port i AGENTS.md.
    private static func checkStopPort(_ stopPort: Bool, into layers: inout LayerCollection) {
        if stopPort {
            layers.add(.l2, .mykRegel, "AGENTS.md", "Stopp-port")
        } else {
            layers.fail(.l2, .stopPortMissing, "AGENTS.md", "AGENTS.md har ingen Stopp-port")
        }
    }

    /// L3 — noder og avhengigheter: planen i `plan/`, når katalogen finnes.
    private static func checkPlan(_ repo: some RepoReader,
                                  into layers: inout LayerCollection) -> (diagnostics: [Diagnostic], valid: Bool) {
        guard repo.kind(of: "plan") == .directory else { return ([], false) }
        do throws(ReadError) {
            let report = try PlanChecker.check(at: "plan", reader: repo)
            guard let graph = report.graph else {
                layers.fail(.l3, .planInvalid, "plan", "\(report.diagnostics.count) regelbrudd (se diagnostics eller `fate check`)")
                return (report.diagnostics, false)
            }
            let exec = graph.executable.map(\.rawValue).joined(separator: ", ")
            layers.add(.l3, .mykRegel, "plan", "\(graph.order.count) noder, gyldig graf; Executable: \(exec.isEmpty ? "ingen" : exec)")
            return (report.diagnostics, true)
        } catch {
            layers.fail(.l3, .planInvalid, "plan", "plan/ kan ikke leses: \(error.message)")
            return ([], false)
        }
    }

    /// Skills på laget de oppgir, eller L2 når bare mennesket kan starte dem.
    private static func checkSkills(_ skills: [InstalledSkill], into layers: inout LayerCollection) {
        for skill in skills {
            guard let layer = skill.layer ?? (skill.humanOnly ? .l2 : nil) else { continue }
            if skill.humanOnly && skill.claudeCode {
                layers.add(layer, Evidence(enforcement: .hardPort, path: skill.path,
                                           detail: "skill \(skill.name): bare mennesket kan starte den (Claude Code)",
                                           coverage: .harness(.claudeCode, .skillInvocation)))
            } else {
                layers.add(layer, .mykRegel, skill.path, "skill \(skill.name)")
            }
        }
    }

    /// L5 — uavhengig verifikasjon: CI-workflows og testkataloger.
    private static func checkVerification(_ repo: some RepoReader, into layers: inout LayerCollection) {
        let workflows = repo.walk(".github/workflows").filter { $0.hasSuffix(".yml") || $0.hasSuffix(".yaml") }
        for wf in workflows {
            layers.add(.l5, .hardPort, wf, "CI-workflow (blokkerer bare sammenslåing hvis branch-beskyttelse krever den)")
        }
        let testDirs = ["Tests", "tests", "test"].filter { exactDirectory(repo, "", $0) }
            + (exactDirectory(repo, "src", "test") ? ["src/test"] : [])
        for dir in testDirs {
            layers.add(.l5, .mykRegel, dir, "tester finnes, men kjøres bare når noen kjører dem")
        }
    }

    /// Navnene sammenlignes nøyaktig, fordi filsystemet på macOS ikke skiller store og små bokstaver.
    private static func exactDirectory(_ repo: some RepoReader, _ parent: String, _ name: String) -> Bool {
        ((try? repo.list(parent)) ?? []).contains(name) && repo.kind(of: parent.isEmpty ? name : "\(parent)/\(name)") == .directory
    }

    /// _Avoid_-termene, eller et notat når domenespråket finnes uten tabell.
    private static func avoidTerms(_ repo: some RepoReader,
                                   table: AvoidTerms.Table?) -> (hits: [AvoidHit], unchecked: [String], note: String?) {
        if let table {
            return (AvoidTerms.scan(repo, table: table), table.unchecked, nil)
        }
        let note = repo.kind(of: AvoidTerms.begreperPath) == .file
            ? "docs/begreper.md har ingen _Avoid_-tabell; termene er ikke sjekket" : nil
        return ([], [], note)
    }

    /// Profilen fra poolen: den som er valgt, eller den som gjenkjennes i repoet.
    private static func profileCheck<Base: RepoReader>(_ repo: RootedReader<Base>, options: ScanOptions,
                                                       reader: Base) throws(ScanError) -> (report: ProfileReport?, note: String?) {
        let poolRoot = options.pool ?? (repo.kind(of: "pool/profiles") == .directory ? repo.full("pool") : nil)
        guard let poolRoot else {
            if let name = options.profile { throw ScanError.noPool(profile: name) }
            return (nil, "profilsjekk hoppet over: ingen pool (bruk --pool eller FATE_POOL)")
        }
        let profiles = ProfileCheck.profiles(pool: RootedReader(root: poolRoot, base: reader))
        guard let name = options.profile else {
            let detected = ProfileCheck.detect(profiles, repo: repo)
            return (detected, detected == nil ? "ingen profil fra poolen er gjenkjent i repoet" : nil)
        }
        guard let profile = profiles.first(where: { $0.name == name }) else {
            throw ScanError.unknownProfile(name, available: profiles.map(\.name))
        }
        return (ProfileCheck.report(profile, repo: repo, detected: false), nil)
    }

    /// Per harness: eget bevis viser sitt reelle nivå på L2–L4; uten eget bevis faller raden tilbake.
    private static func harnessReport(_ id: HarnessID, layers: LayerCollection, findings: [Finding],
                                      fallback: HarnessFallback) -> HarnessReport {
        let own = ControlLayer.allCases.flatMap { layers.evidence[$0] ?? [] }.filter { $0.harness == id }
        let rows = [ControlLayer.l2, .l3, .l4].map { layer in
            let ownOnLayer = (layers.evidence[layer] ?? []).filter { $0.harness == id }
            return HarnessLayer(layer: layer, enforcement: ownOnLayer.map(\.enforcement).max() ?? fallback.enforcement(layer, id))
        }
        // Git-gulvet er koblet med ett bevis; de andre harnessene bare med `hard_port`.
        let wired = id == .git ? !own.isEmpty : own.contains { $0.enforcement == .hardPort }
        var seen = Set<Evidence>()
        return HarnessReport(harness: id, wired: wired, layers: rows,
                             evidence: own.filter { seen.insert($0).inserted }, findings: findings)
    }

    /// Samlet håndheving for ett kontroll-lag: `hard_port` bare når et bevis med `hard_port` dekker
    /// alle aktører (`.allActors`). Bevis bundet til én harness eller git-hooks alene gir `myk_regel`.
    static func layerEnforcement(_ evidence: [Evidence]) -> Enforcement {
        guard !evidence.isEmpty else { return .mangler }
        if evidence.contains(where: { $0.enforcement == .hardPort && $0.coverage == .allActors }) {
            return .hardPort
        }
        return .mykRegel
    }

    private static func hasHeading(_ text: String, containing word: String) -> Bool {
        text.split(separator: "\n").contains { $0.hasPrefix("#") && $0.localizedCaseInsensitiveContains(word) }
    }
}
