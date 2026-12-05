/// Lagdelt plassering av Hasse-diagrammet, uten geometri. Flatene (FateMonitor, senere TUI)
/// gjør rang og rad om til koordinater selv.
///
/// - **Rang:** lengste sti fra et minimalt element langs `hasseEdges`. Minimale elementer
///   (noder uten avhengigheter) har rang 0, og hver kant går fra lavere til høyere rang.
/// - **Rad:** plassen innen rangen, i grafens topologiske `order`.
public struct HasseLayout: Sendable, Hashable {
    public struct Position: Sendable, Hashable {
        public let rank: Int
        public let row: Int

        public init(rank: Int, row: Int) {
            self.rank = rank
            self.row = row
        }
    }

    public let positions: [NodeID: Position]
    /// Nodene per rang, i radrekkefølge.
    public let ranks: [[NodeID]]

    /// Det største antallet noder i én rang.
    public var width: Int { ranks.map(\.count).max() ?? 0 }

    public init(_ graph: PlanGraph) {
        var predecessors: [NodeID: [NodeID]] = [:]
        for edge in graph.hasseEdges { predecessors[edge.to, default: []].append(edge.from) }

        // `order` er topologisk, så alle forgjengere har fått rang før noden selv.
        var rank: [NodeID: Int] = [:]
        var ranks: [[NodeID]] = []
        var positions: [NodeID: Position] = [:]
        for id in graph.order {
            let r = predecessors[id, default: []].map { rank[$0]! + 1 }.max() ?? 0
            rank[id] = r
            if ranks.count <= r { ranks.append(contentsOf: Array(repeating: [], count: r + 1 - ranks.count)) }
            positions[id] = Position(rank: r, row: ranks[r].count)
            ranks[r].append(id)
        }
        self.positions = positions
        self.ranks = ranks
    }
}
