// Datamodellen for `fate scan`: en skrivebeskyttet rapport over de fem kontroll-lagene
// (docs/kontrollflyt-5-lag.md), kontraktsdrift, _Avoid_-termer og profil.

/// Ett av de fem kontroll-lagene.
public enum ControlLayer: String, CaseIterable, Sendable, Hashable, Codable, Comparable {
    case l1 = "L1", l2 = "L2", l3 = "L3", l4 = "L4", l5 = "L5"

    public static func < (a: ControlLayer, b: ControlLayer) -> Bool { a.rawValue < b.rawValue }
}

/// Hvordan en kontroll håndheves. Det finnes ingen mellomting (se _Avoid_ i begreper.md).
public enum Enforcement: String, Sendable, Hashable, Codable, Comparable {
    case mangler
    case mykRegel = "myk_regel"
    case hardPort = "hard_port"

    private var rank: Int { self == .mangler ? 0 : self == .mykRegel ? 1 : 2 }
    public static func < (a: Enforcement, b: Enforcement) -> Bool { a.rank < b.rank }
}

/// Hvilke verktøy eller mekanismer en harness-kobling dekker.
public enum HarnessScope: String, Sendable, Hashable, Codable {
    case fileTools = "file_tools"
    case skillInvocation = "skill_invocation"
}

/// Hvilken git-hendelse en git-hook dekker.
public enum GitHookScope: String, Sendable, Hashable, Codable {
    case commit
    case mergeCommit = "merge_commit"
}

/// Hvilke aktører og skriveveier et bevis dekker. Et kontroll-lag blir `hard_port` bare når
/// dekningen gjelder `allActors` med `hard_port`.
public enum EvidenceCoverage: Sendable, Hashable, Codable {
    case allActors
    case harness(HarnessID, HarnessScope)
    case gitHook(GitHookScope)

    public var harnessID: HarnessID? {
        switch self {
        case .allActors: nil
        case .harness(let id, _): id
        case .gitHook: .git
        }
    }

    private enum CodingKeys: String, CodingKey { case kind, harness, scope }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .allActors:
            try c.encode("all_actors", forKey: .kind)
        case .harness(let id, let scope):
            try c.encode("harness", forKey: .kind)
            try c.encode(id, forKey: .harness)
            try c.encode(scope, forKey: .scope)
        case .gitHook(let scope):
            try c.encode("git_hook", forKey: .kind)
            try c.encode(scope, forKey: .scope)
        }
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(String.self, forKey: .kind)
        switch kind {
        case "all_actors":
            self = .allActors
        case "harness":
            let id = try c.decode(HarnessID.self, forKey: .harness)
            let scope = try c.decode(HarnessScope.self, forKey: .scope)
            self = .harness(id, scope)
        case "git_hook":
            let scope = try c.decode(GitHookScope.self, forKey: .scope)
            self = .gitHook(scope)
        default:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "ukjent coverage kind: \(kind)")
        }
    }
}

/// Bevis for at et kontroll-lag håndheves, med stien og dekningen som beviser det.
public struct Evidence: Sendable, Hashable, Codable {
    public let enforcement: Enforcement
    public let path: String
    public let detail: String
    public let coverage: EvidenceCoverage

    /// Avledet fra `coverage`: harnessen beviset gjelder, eller `nil` når det gjelder alle aktører.
    public var harness: HarnessID? { coverage.harnessID }

    init(enforcement: Enforcement, path: String, detail: String, coverage: EvidenceCoverage = .allActors) {
        self.enforcement = enforcement
        self.path = path
        self.detail = detail
        self.coverage = coverage
    }

    private enum CodingKeys: String, CodingKey { case enforcement, path, detail, coverage, harness }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(enforcement, forKey: .enforcement)
        try c.encode(path, forKey: .path)
        try c.encode(detail, forKey: .detail)
        try c.encode(coverage, forKey: .coverage)
        try c.encode(harness, forKey: .harness) // avledet felt: null når beviset gjelder alle aktører
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enforcement = try c.decode(Enforcement.self, forKey: .enforcement)
        path = try c.decode(String.self, forKey: .path)
        detail = try c.decode(String.self, forKey: .detail)
        coverage = try c.decode(EvidenceCoverage.self, forKey: .coverage)
    }
}

/// Feiltyper skanneren kan finne. Alle gjør rapporten ikke-OK.
public enum FindingCode: String, Sendable, Hashable, Codable {
    case agentsMissing = "agents_missing"
    case invariantsMissing = "invariants_missing"
    case begreperMissing = "begreper_missing"
    case stopPortMissing = "stop_port_missing"
    case planInvalid = "plan_invalid"
    case settingsInvalid = "settings_invalid"
    case hookMissing = "hook_missing"
    case hookNotExecutable = "hook_not_executable"
    case hookDisabled = "hook_disabled"
    case matcherIncomplete = "matcher_incomplete"
    /// Claude Code-koblingen er fra før FOM-18 (`Bash` i matcheren eller `PostToolUse` til `fate-guard-claude.sh` eller `fate guard --harness claude`).
    case legacyWiring = "legacy_wiring"
}

public struct Finding: Sendable, Hashable, Codable {
    public let code: FindingCode
    public let path: String?
    public let message: String

    private enum CodingKeys: String, CodingKey { case code, path, message }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(code, forKey: .code)
        try c.encode(path, forKey: .path)
        try c.encode(message, forKey: .message)
    }
}

/// Status for ett kontroll-lag. `enforcement` er den sterkeste håndhevingen som finnes. Hvert
/// bevis oppgir sin egen håndheving, siden et kontroll-lag med en hard port ofte også har deler
/// som bare er myk regel.
public struct LayerReport: Sendable, Hashable, Codable {
    public let layer: ControlLayer
    public let enforcement: Enforcement
    public let evidence: [Evidence]
    public let findings: [Finding]
}

public enum DriftKind: String, Sendable, Hashable, Codable {
    case agentsMissing = "agents_missing"
    case missingPointer = "missing_pointer"
    case missingAgentsLink = "missing_agents_link"
    case hasSections = "has_sections"
    case hasList = "has_list"
    case tooLong = "too_long"
    case duplicatesAgents = "duplicates_agents"
}

/// Kontraktsdrift i en pekerfil.
public struct ContractDrift: Sendable, Hashable, Codable {
    public let file: String
    public let kind: DriftKind
    public let detail: String
}

/// Bruk av en _Avoid_-term.
public struct AvoidHit: Sendable, Hashable, Codable {
    public let file: String
    public let line: Int
    public let term: String
    public let useInstead: String

    private enum CodingKeys: String, CodingKey {
        case file, line, term
        case useInstead = "use_instead"
    }
}

/// Profilsjekk mot `pool/profiles/*/PROFILE.md`.
public struct ProfileReport: Sendable, Hashable, Codable {
    public let name: String
    /// `false` når profilen er gitt med `--profile`. Da er manglende filer funn.
    public let detected: Bool
    public let present: Int
    public let total: Int
    public let missing: [String]
}

/// Håndheving av ett kontroll-lag for én harness.
public struct HarnessLayer: Sendable, Hashable, Codable {
    public let layer: ControlLayer
    public let enforcement: Enforcement
}

/// Hva som er hard port og myk regel for én harness. `wired` er sann når harnessen har minst én
/// gyldig koblet port.
public struct HarnessReport: Sendable, Hashable, Codable {
    public let harness: HarnessID
    public let wired: Bool
    public let layers: [HarnessLayer]
    public let evidence: [Evidence]
    public let findings: [Finding]
}

public struct ScanReport: Sendable, Hashable {
    public let layers: [LayerReport]
    /// Håndheving per harness (Claude Code, agy, Copilot CLI og git-gulvet).
    public let harnesses: [HarnessReport]
    public let contractDrift: [ContractDrift]
    public let avoidTerms: [AvoidHit]
    /// Kontekstkvalifiserte _Avoid_-termer som ikke kan sjekkes leksikalsk.
    public let avoidUnchecked: [String]
    /// `nil` når ingen pool er funnet. Grunnen står i `notes`.
    public let profile: ProfileReport?
    /// Diagnostikk fra `plan/` (samme som `fate check`).
    public let planDiagnostics: [Diagnostic]
    /// Opplysninger om hva som ikke ble sjekket, og hvorfor.
    public let notes: [String]

    public var findings: [Finding] { layers.flatMap(\.findings) }

    /// Manglende profilfiler teller bare når profilen er gitt eksplisitt.
    public var ok: Bool {
        findings.isEmpty && contractDrift.isEmpty && avoidTerms.isEmpty
            && (profile.map { $0.detected || $0.missing.isEmpty } ?? true)
    }
}
