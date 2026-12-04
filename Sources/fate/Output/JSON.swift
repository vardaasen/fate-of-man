import FateCore
import Foundation

/// Felles JSON-konvolutt for alle kommandoer (`fate/v1`). Stabil og Nushell-vennlig:
/// `fate check --json | from json | get diagnostics`.
struct Envelope<Data: Encodable>: Encodable {
    let schema = "fate/v1"
    let command: String
    let ok: Bool
    let diagnostics: [Diagnostic]
    let data: Data

    private enum CodingKeys: String, CodingKey { case schema, command, ok, diagnostics, data }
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

    private enum CodingKeys: String, CodingKey {
        case files
        case rulesChecked = "rules_checked"
    }

    init(_ report: CheckReport) {
        files = report.files.map {
            File(path: $0.path, id: $0.node?.id, status: $0.node?.state.status, approved: $0.node?.state.approved, ok: $0.ok)
        }
        rulesChecked = report.rulesChecked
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
