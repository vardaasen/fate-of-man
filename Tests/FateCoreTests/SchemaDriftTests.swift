import Foundation
import Testing
@testable import FateCore

/// Swift-typene og `plan-node.schema.json` skal aldri gli fra hverandre.
@Suite("Drift: Swift-typer ↔ plan-node.schema.json")
struct SchemaDriftTests {
    let schema: [String: Any]

    init() throws {
        let data = try Data(contentsOf: repoRoot.appending(path: "docs/schema/plan-node.schema.json"))
        schema = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    func property(_ key: String) -> [String: Any]? {
        (schema["properties"] as? [String: Any])?[key] as? [String: Any]
    }

    @Test func påkrevdeFeltOgIngenAndre() {
        let required = Set(schema["required"] as? [String] ?? [])
        let properties = Set((schema["properties"] as? [String: Any])?.keys.map { $0 } ?? [])
        let swift = Set(FrontmatterKey.allCases.map(\.rawValue))
        #expect(required == swift)
        #expect(properties == swift)
        #expect(schema["additionalProperties"] as? Bool == false)
    }

    @Test func enumVerdier() {
        #expect(property("level")?["enum"] as? [String] == PlanLevel.allCases.map(\.rawValue))
        #expect(property("status")?["enum"] as? [String] == NodeStatus.allCases.map(\.rawValue))
        let tools = property("tools")?["items"] as? [String: Any]
        #expect(tools?["enum"] as? [String] == Tool.allCases.map(\.rawValue))
        #expect(property("tools")?["minItems"] as? Int == 1)
        #expect(property("tools")?["uniqueItems"] as? Bool == true)
        #expect(property("depends_on")?["uniqueItems"] as? Bool == true)
    }

    @Test func idMønster() {
        let defs = schema["$defs"] as? [String: Any]
        let nodeId = defs?["nodeId"] as? [String: Any]
        #expect(nodeId?["pattern"] as? String == NodeID.pattern)
    }

    @Test func i1Betingelse() {
        let ifStatus = ((schema["if"] as? [String: Any])?["properties"] as? [String: Any])?["status"] as? [String: Any]
        let fromSchema = Set(ifStatus?["enum"] as? [String] ?? [])
        let fromSwift = Set(NodeStatus.allCases.filter(\.requiresApproval).map(\.rawValue))
        #expect(fromSchema == fromSwift)
        // Og typestate: ingen tilstand med de statusene kan være uten godkjenning.
        for state in NodeState.allCases where state.status.requiresApproval {
            #expect(state.approved)
        }
        for status in NodeStatus.allCases where status.requiresApproval {
            #expect(NodeState(status: status, approved: false) == nil)
        }
    }
}
