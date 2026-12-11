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

/// Skrivebeskyttet skanner for de fem kontroll-lagene. Den leser bare gjennom `RepoReader`, som ikke
/// har noen skriveoperasjoner.
public enum Scanner {
    public static func scan(root: String, options: ScanOptions = ScanOptions(),
                            reader: some RepoReader = FileSystemReader()) throws(ScanError) -> ScanReport {
        guard reader.kind(of: root) == .directory else { throw ScanError.notADirectory(root) }
        let repo = RootedReader(root: root, base: reader)
        var notes: [String] = []

        let agents = repo.text("AGENTS.md")
        let (hooks, postHooks, settingsFindings) = Harness.hooks(repo)
        let skills = Harness.skills(repo)

        var evidence: [ControlLayer: [Evidence]] = [:]
        var findings: [ControlLayer: [Finding]] = [:]
        func add(_ layer: ControlLayer, _ e: Enforcement, _ path: String, _ detail: String, _ coverage: EvidenceCoverage = .allActors) {
            evidence[layer, default: []].append(Evidence(enforcement: e, path: path, detail: detail, coverage: coverage))
        }
        func fail(_ layer: ControlLayer, _ code: FindingCode, _ path: String?, _ message: String) {
            findings[layer, default: []].append(Finding(code: code, path: path, message: message))
        }

        // L1 — intensjon og invarianter.
        if let agents {
            add(.l1, .mykRegel, "AGENTS.md", "prosjektkontrakt")
            if hasHeading(agents, containing: "invariant") {
                add(.l1, .mykRegel, "AGENTS.md", "seksjon med invarianter")
            } else {
                fail(.l1, .invariantsMissing, "AGENTS.md", "ingen overskrift med «invariant»")
            }
        } else {
            fail(.l1, .agentsMissing, "AGENTS.md", "AGENTS.md mangler")
        }
        let avoidTable = repo.text(AvoidTerms.begreperPath).flatMap(AvoidTerms.parseTable)
        if repo.kind(of: AvoidTerms.begreperPath) == .file {
            let count = avoidTable.map { $0.rules.count + $0.unchecked.count } ?? 0
            add(.l1, .mykRegel, AvoidTerms.begreperPath, "domenespråk med \(count) _Avoid_-term(er)")
        } else {
            fail(.l1, .begreperMissing, AvoidTerms.begreperPath, "domenespråket mangler")
        }

        // L2 — fase- og godkjenningsport.
        if let agents {
            if agents.localizedCaseInsensitiveContains("stopp-port") {
                add(.l2, .mykRegel, "AGENTS.md", "Stopp-port")
            } else {
                fail(.l2, .stopPortMissing, "AGENTS.md", "AGENTS.md har ingen Stopp-port")
            }
        }

        // L3 — noder og avhengigheter.
        var planDiagnostics: [Diagnostic] = []
        var planValid = false
        if repo.kind(of: "plan") == .directory {
            do throws(ReadError) {
                let report = try PlanChecker.check(at: "plan", reader: repo)
                planDiagnostics = report.diagnostics
                if let graph = report.graph {
                    planValid = true
                    let exec = graph.executable.map(\.rawValue).joined(separator: ", ")
                    add(.l3, .mykRegel, "plan", "\(graph.order.count) noder, gyldig graf; Executable: \(exec.isEmpty ? "ingen" : exec)")
                } else {
                    fail(.l3, .planInvalid, "plan", "\(report.diagnostics.count) regelbrudd (se diagnostics eller `fate check`)")
                }
            } catch {
                fail(.l3, .planInvalid, "plan", "plan/ kan ikke leses: \(error.message)")
            }
        }

        // Hooks: L2/L3/L4. En hook som mangler eller ikke er kjørbar, er ingen port: Claude Code
        // tolker exit 127/126 som ikke-blokkerende. En kobling som ikke dekker skallet (Bash) og
        // PostToolUse-etterkontroll, gir ikke hard_port.
        for finding in settingsFindings { findings[.l4, default: []].append(finding) }
        var claudeFindings = settingsFindings

        // Verifiser PostToolUse-hooks for Bash (etterkontroll av skallendringer).
        var validPostBash = false
        for post in postHooks {
            let directPost = AgyWiring.isDirectGuard(post.command, harness: "claude")
            if let script = post.scriptPath {
                guard repo.kind(of: script) == .file else {
                    fail(post.layers[0], .hookMissing, script, "PostToolUse-hook \(post.name) er koblet i \(post.settingsFile), men finnes ikke")
                    claudeFindings.append(Finding(code: .hookMissing, path: script, message: "PostToolUse-hook \(post.name) er koblet i \(post.settingsFile), men finnes ikke"))
                    continue
                }
                guard repo.isExecutable(script) else {
                    fail(post.layers[0], .hookNotExecutable, script, "PostToolUse-hook \(post.name) er ikke kjørbar (chmod +x)")
                    claudeFindings.append(Finding(code: .hookNotExecutable, path: script, message: "PostToolUse-hook \(post.name) er ikke kjørbar (chmod +x)"))
                    continue
                }
            }
            let isGuardPost = directPost || post.name == "fate-guard-claude.sh"
            if isGuardPost && AgyWiring.matches(post.matcher, "Bash") {
                validPostBash = true
            }
        }

        for hook in hooks {
            if let script = hook.scriptPath {
                guard repo.kind(of: script) == .file else {
                    fail(hook.layers[0], .hookMissing, script, "\(hook.name) er koblet i \(hook.settingsFile), men finnes ikke")
                    claudeFindings.append(Finding(code: .hookMissing, path: script, message: "\(hook.name) er koblet i \(hook.settingsFile), men finnes ikke"))
                    continue
                }
                guard repo.isExecutable(script) else {
                    fail(hook.layers[0], .hookNotExecutable, script, "\(hook.name) er ikke kjørbar (chmod +x)")
                    claudeFindings.append(Finding(code: .hookNotExecutable, path: script, message: "\(hook.name) er ikke kjørbar (chmod +x)"))
                    continue
                }
            }
            let missingTools = Harness.requiredPreTools.filter { !AgyWiring.matches(hook.matcher, $0) }
            let isFateGuard = hook.name == "fate-guard-claude.sh" || AgyWiring.isDirectGuard(hook.command, harness: "claude")
            let missingPost = isFateGuard && !validPostBash
            if !missingTools.isEmpty || missingPost {
                var gaps: [String] = []
                if !missingTools.isEmpty { gaps.append("matcher \"\(hook.matcher)\" dekker ikke \(missingTools.joined(separator: ", "))") }
                if missingPost { gaps.append("PostToolUse for Bash mangler") }
                let msg = "Claude Code-hook \(hook.name): \(gaps.joined(separator: "; "))"
                fail(hook.layers[0], .matcherIncomplete, hook.settingsFile, msg)
                claudeFindings.append(Finding(code: .matcherIncomplete, path: hook.settingsFile, message: msg))
                let detail = "PreToolUse-hook \(hook.name) (\(gaps.joined(separator: "; ")))"
                for layer in hook.layers { add(layer, .mykRegel, hook.settingsFile, detail, .harness(.claudeCode, .fileTools)) }
                continue
            }
            let detail = isFateGuard
                ? "PreToolUse- og PostToolUse-hook \(hook.name) (matcher \(hook.matcher))"
                : "PreToolUse-hook \(hook.name) (matcher \(hook.matcher))"
            for layer in hook.layers { add(layer, .hardPort, hook.settingsFile, detail, .harness(.claudeCode, .fileTools)) }
        }

        // agy-hooks (.agents/hooks.json), Copilot-hooks (.github/hooks/) og git-gulvet (pre-commit).
        let agy = AgyWiring.scan(repo)
        let (copilot, copilotNotes) = CopilotWiring.scan(repo)
        let (git, gitNotes) = GitFloor.scan(repo)
        notes += copilotNotes + gitNotes
        for (layer, e) in agy.evidence + copilot.evidence + git.evidence { evidence[layer, default: []].append(e) }
        for (layer, f) in agy.findings + copilot.findings + git.findings { findings[layer, default: []].append(f) }

        // Skills.
        for skill in skills {
            let layer = skill.layer ?? (skill.humanOnly ? .l2 : nil)
            guard let layer else { continue }
            if skill.humanOnly && skill.claudeCode {
                add(layer, .hardPort, skill.path, "skill \(skill.name): bare mennesket kan starte den (Claude Code)", .harness(.claudeCode, .skillInvocation))
            } else {
                add(layer, .mykRegel, skill.path, "skill \(skill.name)")
            }
        }

        // L5 — uavhengig verifikasjon.
        let workflows = repo.walk(".github/workflows").filter { $0.hasSuffix(".yml") || $0.hasSuffix(".yaml") }
        for wf in workflows {
            add(.l5, .hardPort, wf, "CI-workflow (blokkerer bare sammenslåing hvis branch-beskyttelse krever den)")
        }
        // Navnene sammenlignes nøyaktig, fordi filsystemet på macOS ikke skiller store og små bokstaver.
        func exactDirectory(_ parent: String, _ name: String) -> Bool {
            ((try? repo.list(parent)) ?? []).contains(name) && repo.kind(of: parent.isEmpty ? name : "\(parent)/\(name)") == .directory
        }
        let testDirs = ["Tests", "tests", "test"].filter { exactDirectory("", $0) } + (exactDirectory("src", "test") ? ["src/test"] : [])
        for dir in testDirs {
            add(.l5, .mykRegel, dir, "tester finnes, men kjøres bare når noen kjører dem")
        }

        // Kontraktsdrift og _Avoid_-termer.
        let drift = ContractDriftCheck.check(repo)
        var avoidHits: [AvoidHit] = []
        var unchecked: [String] = []
        if let avoidTable {
            avoidHits = AvoidTerms.scan(repo, table: avoidTable)
            unchecked = avoidTable.unchecked
        } else if repo.kind(of: AvoidTerms.begreperPath) == .file {
            notes.append("docs/begreper.md har ingen _Avoid_-tabell; termene er ikke sjekket")
        }

        // Profil.
        var profile: ProfileReport?
        let poolRoot = options.pool ?? (repo.kind(of: "pool/profiles") == .directory ? repo.full("pool") : nil)
        if let poolRoot {
            let profiles = ProfileCheck.profiles(pool: RootedReader(root: poolRoot, base: reader))
            if let name = options.profile {
                guard let p = profiles.first(where: { $0.name == name }) else {
                    throw ScanError.unknownProfile(name, available: profiles.map(\.name))
                }
                profile = ProfileCheck.report(p, repo: repo, detected: false)
            } else {
                profile = ProfileCheck.detect(profiles, repo: repo)
                if profile == nil { notes.append("ingen profil fra poolen er gjenkjent i repoet") }
            }
        } else if let name = options.profile {
            throw ScanError.noPool(profile: name)
        } else {
            notes.append("profilsjekk hoppet over: ingen pool (bruk --pool eller FATE_POOL)")
        }

        let layers = ControlLayer.allCases.map { layer in
            let ev = evidence[layer] ?? []
            return LayerReport(layer: layer, enforcement: Self.layerEnforcement(ev),
                               evidence: ev, findings: findings[layer] ?? [])
        }
        // Per harness: egen kobling viser sitt reelle nivå; uten eget bevis faller raden tilbake.
        let stopPort = agents?.localizedCaseInsensitiveContains("stopp-port") ?? false
        func fallback(_ layer: ControlLayer, _ harness: HarnessID) -> Enforcement {
            // Git-gulvet har ingen myk regel å falle tilbake på: uten hook skjer ingenting ved commit/merge.
            if harness == .git { return .mangler }
            switch layer {
            case .l2: return stopPort ? .mykRegel : .mangler
            case .l3: return planValid ? .mykRegel : .mangler
            default: return .mangler
            }
        }
        let harnessFindings: [HarnessID: [Finding]] = [
            .claudeCode: claudeFindings,
            .agy: agy.findings.map(\.1),
            .copilot: copilot.findings.map(\.1),
            .git: git.findings.map(\.1),
        ]
        let harnesses = [(HarnessID.claudeCode, [ControlLayer.l2, .l3, .l4]), (.agy, [.l2, .l3, .l4]), (.copilot, [.l2, .l3, .l4]), (.git, [.l2, .l3, .l4])].map { id, covered in
            let own = ControlLayer.allCases.flatMap { evidence[$0] ?? [] }.filter { $0.harness == id }
            let layers = covered.map { layer in
                let ownOnLayer = (evidence[layer] ?? []).filter { $0.harness == id }
                let enforcement = ownOnLayer.map(\.enforcement).max() ?? fallback(layer, id)
                return HarnessLayer(layer: layer, enforcement: enforcement)
            }
            let wired = id == .git ? !own.isEmpty : own.contains { $0.enforcement == .hardPort }
            var seen = Set<Evidence>()
            return HarnessReport(harness: id, wired: wired, layers: layers,
                                 evidence: own.filter { seen.insert($0).inserted }, findings: harnessFindings[id] ?? [])
        }

        return ScanReport(layers: layers, harnesses: harnesses, contractDrift: drift, avoidTerms: avoidHits, avoidUnchecked: unchecked,
                          profile: profile, planDiagnostics: planDiagnostics, notes: notes)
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
