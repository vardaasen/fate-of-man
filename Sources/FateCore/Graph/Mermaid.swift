/// Mermaid-diagram (`graph BT`, nedenfra og opp) av Hasse-kantene: avhengigheten står nederst
/// og det som bygger på den, over. Hver node får én klasse: `done`, `executable`, `eligible`
/// eller `venter` (ikke Eligible ennå).
public enum Mermaid {
    public static func render(_ graph: PlanGraph) -> String {
        var lines = ["graph BT"]
        for id in graph.order {
            let title = graph.node(id)!.title.rawValue
            lines.append("  \(key(id))[\"\(escape("\(id) · \(title)"))\"]")
        }
        for edge in graph.hasseEdges {
            lines.append("  \(key(edge.from)) --> \(key(edge.to))")
        }
        for id in graph.order {
            lines.append("  class \(key(id)) \(nodeClass(id, in: graph))")
        }
        lines += [
            "  classDef done fill:#e8e8e8,stroke:#888,color:#555",
            "  classDef executable fill:#d4f4dd,stroke:#2e7d32,stroke-width:2px",
            "  classDef eligible fill:#fff4ce,stroke:#b58900",
            "  classDef venter fill:#ffffff,stroke:#bbb,stroke-dasharray:4 3",
        ]
        return lines.joined(separator: "\n")
    }

    static func nodeClass(_ id: NodeID, in graph: PlanGraph) -> String {
        if graph.node(id)!.state == .done { return "done" }
        if graph.executable.contains(id) { return "executable" }
        if graph.eligible.contains(id) { return "eligible" }
        return "venter"
    }

    /// Mermaid-id: bare bokstaver, tall og `_`.
    static func key(_ id: NodeID) -> String {
        id.rawValue.replacingOccurrences(of: "-", with: "_")
    }

    /// Kontrolltegn renses først, så et linjeskift i en tittel ikke kan bryte ut av nodelinja.
    static func escape(_ s: String) -> String {
        TextCell.sanitize(s, ascii: true)
            .replacingOccurrences(of: "\"", with: "#quot;")
            .replacingOccurrences(of: "<", with: "#lt;")
            .replacingOccurrences(of: ">", with: "#gt;")
    }
}
