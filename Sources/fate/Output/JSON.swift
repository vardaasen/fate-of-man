import FateCore
import Foundation

/// Felles JSON-konvolutt for alle kommandoer (`fate/v1`). Stabil og Nushell-vennlig:
/// `fate front --json | from json | get data.executable`.
struct Envelope<Data: Encodable>: Encodable {
    let schema = "fate/v1"
    let command: String
    let ok: Bool
    let diagnostics: [Diagnostic]
    let data: Data

    private enum CodingKeys: String, CodingKey { case schema, command, ok, diagnostics, data }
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

enum JSONOutput {
    static func render(_ value: some Encodable) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Kan bare feile for ugyldige flyttall, som modellen ikke inneholder.
        let data = try! encoder.encode(value)
        return String(decoding: data, as: UTF8.self)
    }
}
