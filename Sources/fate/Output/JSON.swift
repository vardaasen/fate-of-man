import FateCore
import Foundation

/// Felles JSON-konvolutt for alle kommandoer (`fate/v1`). Stabil og Nushell-vennlig:
/// `fate front --json | from json | get data.executable`.
struct Envelope<Diag: Encodable, Data: Encodable>: Encodable {
    let schema = "fate/v1"
    let command: String
    let ok: Bool
    let diagnostics: [Diag]
    let data: Data

    private enum CodingKeys: String, CodingKey { case schema, command, ok, diagnostics, data }
}

extension Envelope where Diag == Diagnostic {
    /// For kommandoer med plan-diagnoser, eller ingen (`diagnostics: []`).
    init(command: String, ok: Bool, diagnostics: [Diagnostic], data: Data) {
        self.command = command
        self.ok = ok
        self.diagnostics = diagnostics
        self.data = data
    }
}

/// Én node som rad i en tabell. Alle felt finnes i hver rad.
struct NodeSummary: Encodable {
    let id: NodeID
    let title: String
    let level: PlanLevel
    let status: NodeStatus
    let approved: Bool
    let dependsOn: [NodeID]
    let tools: [Tool]
    let file: String

    private enum CodingKeys: String, CodingKey {
        case id, title, level, status, approved, tools, file
        case dependsOn = "depends_on"
    }

    init(_ id: NodeID, in graph: PlanGraph) {
        let node = graph.node(id)!
        self.id = id
        title = node.title.rawValue
        level = node.level
        status = node.state.status
        approved = node.state.approved
        dependsOn = node.dependsOn.ids
        tools = node.tools.tools
        file = graph.path(id)!
    }
}

/// `fate content check --json`: filene, kantene og de enkeltstående id-ene. Alle felt finnes i
/// hver rad; tomme felt er `null`.
struct ContentCheckData: Encodable {
    struct File: Encodable {
        let r: ContentFileResult

        private enum CodingKeys: String, CodingKey {
            case path, id, type, state, stale, ok
            case effectiveState = "effective_state"
            case readingTime = "reading_time"
        }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(r.path, forKey: .path)
            try c.encode(r.id, forKey: .id)
            try c.encode(r.type, forKey: .type)
            try c.encode(r.state, forKey: .state)
            try c.encode(r.effectiveState, forKey: .effectiveState)
            try c.encode(r.readingTime, forKey: .readingTime)
            try c.encode(r.stale, forKey: .stale)
            try c.encode(r.ok, forKey: .ok)
        }
    }

    struct Edge: Encodable {
        let from: String
        let to: String
    }

    let files: [File]
    let edges: [Edge]
    let standalone: [String]
    let rulesChecked: [ContentRule]
    let rulesSkipped: [ContentRule]

    private enum CodingKeys: String, CodingKey {
        case files, edges, standalone
        case rulesChecked = "rules_checked"
        case rulesSkipped = "rules_skipped"
    }

    init(_ report: ContentReport) {
        files = report.files.map(File.init)
        edges = report.edges.map { Edge(from: $0.from, to: $0.to) }
        standalone = report.standalone
        rulesChecked = report.rulesChecked
        rulesSkipped = report.rulesSkipped
    }
}

struct CheckData: Encodable {
    struct File: Encodable {
        let path: String
        let id: NodeID?
        let status: NodeStatus?
        let approved: Bool?
        let ok: Bool

        private enum CodingKeys: String, CodingKey { case path, id, status, approved, ok }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(path, forKey: .path)
            try c.encode(id, forKey: .id)
            try c.encode(status, forKey: .status)
            try c.encode(approved, forKey: .approved)
            try c.encode(ok, forKey: .ok)
        }
    }

    let files: [File]
    let rulesChecked: [Rule]
    let rulesSkipped: [Rule]

    private enum CodingKeys: String, CodingKey {
        case files
        case rulesChecked = "rules_checked"
        case rulesSkipped = "rules_skipped"
    }

    init(_ report: CheckReport) {
        files = report.files.map {
            File(path: $0.path, id: $0.node?.id, status: $0.node?.state.status, approved: $0.node?.state.approved, ok: $0.ok)
        }
        rulesChecked = report.rulesChecked
        rulesSkipped = report.rulesSkipped
    }
}

/// `eligible` ⊇ `executable`, som i definisjonene i plan-node.md. Tomme lister når grafen er ugyldig.
struct FrontData: Encodable {
    let eligible: [NodeSummary]
    let executable: [NodeSummary]

    init(_ graph: PlanGraph?) {
        eligible = graph.map { g in g.eligible.map { NodeSummary($0, in: g) } } ?? []
        executable = graph.map { g in g.executable.map { NodeSummary($0, in: g) } } ?? []
    }
}

/// Kanter går fra avhengighet til avhengig node.
struct HasseData: Encodable {
    let edges: [HasseEdge]
    let order: [NodeID]

    init(_ graph: PlanGraph?) {
        edges = graph?.hasseEdges ?? []
        order = graph?.order ?? []
    }
}

struct ScanData: Encodable {
    let layers: [LayerReport]
    let harnesses: [HarnessReport]
    let contractDrift: [ContractDrift]
    let avoidTerms: [AvoidHit]
    let avoidUnchecked: [String]
    let profile: ProfileReport?
    let notes: [String]

    private enum CodingKeys: String, CodingKey {
        case layers, harnesses, profile, notes
        case contractDrift = "contract_drift"
        case avoidTerms = "avoid_terms"
        case avoidUnchecked = "avoid_unchecked"
    }

    init(_ r: ScanReport) {
        layers = r.layers
        harnesses = r.harnesses
        contractDrift = r.contractDrift
        avoidTerms = r.avoidTerms
        avoidUnchecked = r.avoidUnchecked
        profile = r.profile
        notes = r.notes
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(layers, forKey: .layers)
        try c.encode(harnesses, forKey: .harnesses)
        try c.encode(contractDrift, forKey: .contractDrift)
        try c.encode(avoidTerms, forKey: .avoidTerms)
        try c.encode(avoidUnchecked, forKey: .avoidUnchecked)
        try c.encode(profile, forKey: .profile) // null når ingen pool
        try c.encode(notes, forKey: .notes)
    }
}

struct GateData: Encodable {
    let baseOID: CommitOID
    let headOID: CommitOID
    let mainOID: CommitOID
    let commitsChecked: Int
    let filesChanged: Int
    let violations: [GateViolation]

    private enum CodingKeys: String, CodingKey {
        case baseOID = "base_oid"
        case headOID = "head_oid"
        case mainOID = "main_oid"
        case commitsChecked = "commits_checked"
        case filesChanged = "files_changed"
        case violations
    }

    init(_ r: GateReport) {
        baseOID = r.baseOID
        headOID = r.headOID
        mainOID = r.mainOID
        commitsChecked = r.commitsChecked
        filesChanged = r.filesChanged
        violations = r.violations
    }
}

struct MergeData: Encodable {
    let status: String
    let mainBranch: String?
    let fromOID: CommitOID?
    let toOID: CommitOID?
    let commitsMerged: Int?
    let filesChanged: Int?
    let blockReason: MergeBlockReason?
    let message: String?
    let violations: [GateViolation]

    private enum CodingKeys: String, CodingKey {
        case status, message, violations
        case mainBranch = "main_branch"
        case fromOID = "from_oid"
        case toOID = "to_oid"
        case commitsMerged = "commits_merged"
        case filesChanged = "files_changed"
        case blockReason = "block_reason"
    }

    init(_ outcome: MergeOutcome) {
        switch outcome {
        case .merged(let branch, let from, let to, let commits, let files):
            status = "merged"
            mainBranch = branch
            fromOID = from
            toOID = to
            commitsMerged = commits
            filesChanged = files
            blockReason = nil
            message = nil
            violations = []
        case .rejected(let branch, let report):
            status = "rejected"
            mainBranch = branch
            fromOID = report.baseOID
            toOID = report.headOID
            commitsMerged = nil
            filesChanged = report.filesChanged
            blockReason = nil
            message = nil
            violations = report.violations
        case .blocked(let reason, let msg):
            status = "blocked"
            mainBranch = nil
            fromOID = nil
            toOID = nil
            commitsMerged = nil
            filesChanged = nil
            blockReason = reason
            message = msg
            violations = []
        }
    }
}

enum JSONOutput {
    static func render(_ value: some Encodable) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Kan bare feile for ugyldige flyttall, som modellen ikke inneholder.
        let data = try! encoder.encode(value)
        return String(decoding: data, as: UTF8.self)
    }
}
