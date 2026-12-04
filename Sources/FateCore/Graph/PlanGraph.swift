/// En kant i Hasse-diagrammet: `from` er en direkte avhengighet av `to`, og kanten følger ikke
/// transitivt av andre kanter.
public struct HasseEdge: Sendable, Hashable, Comparable, Codable {
    public let from: NodeID
    public let to: NodeID

    public init(from: NodeID, to: NodeID) {
        self.from = from
        self.to = to
    }

    public static func < (a: HasseEdge, b: HasseEdge) -> Bool {
        a.from != b.from ? a.from < b.from : a.to < b.to
    }
}

/// Grafregelbrudd (G1–G5). Grafen bygges bare når listen er tom.
public struct GraphViolations: Error, Sendable, Hashable {
    public let diagnostics: [Diagnostic]
}

/// En validert plan-graf: id-er er unike (G1), alle avhengigheter finnes (G2), grafen er asyklisk
/// (G3), status stemmer med avhengighetene (G4), og filnavn stemmer med id (G5).
/// Bare denne typen gir Hasse-kanter, front og witnesses.
public struct PlanGraph: Sendable, Hashable {
    /// Nodene i topologisk rekkefølge (avhengigheter først, likeverdige sortert på id).
    public let order: [NodeID]
    public let hasseEdges: [HasseEdge]
    /// Eligible(n): `n.status ≠ done ∧ ∀ d ∈ n.depends_on: d.status == done`.
    public let eligible: [NodeID]
    /// Executable(n): `Eligible(n) ∧ n.approved ∧ n.status ≠ paused`.
    public let executable: [NodeID]

    private let nodes: [NodeID: PlanNode]
    private let paths: [NodeID: String]

    public func node(_ id: NodeID) -> PlanNode? { nodes[id] }
    public func path(_ id: NodeID) -> String? { paths[id] }

    /// Bevis for at noden er Eligible, til `Transition.resume`.
    public func eligibleWitness(for id: NodeID) -> EligibleWitness? {
        eligible.contains(id) ? EligibleWitness(node: id) : nil
    }

    /// Bevis for at noden er Executable, til `Transition.start`.
    public func executableWitness(for id: NodeID) -> ExecutableWitness? {
        executable.contains(id) ? ExecutableWitness(node: id) : nil
    }

    // MARK: - Bygging

    public init(_ catalog: PlanCatalog) throws(GraphViolations) {
        var diags: [Diagnostic] = []

        // G1: unike id-er. Videre sjekker bruker første forekomst.
        var byID: [NodeID: PlanCatalog.Entry] = [:]
        for entry in catalog.entries {
            let id = entry.node.id
            if let first = byID[id] {
                diags.append(Diagnostic(rule: .g1, file: entry.path, node: id,
                                        message: "G1: id `\(id)` er også brukt i \(first.path)"))
            } else {
                byID[id] = entry
            }
        }
        let nodes = byID.mapValues(\.node)
        let ids = nodes.keys.sorted()

        // G5: filnavnet begynner med `<tall>-`, der tallet er lik tallet i id.
        for entry in catalog.entries {
            let name = entry.fileName
            let digits = name.prefix(while: { $0.isASCII && $0.isNumber })
            let rest = name.dropFirst(digits.count)
            let trimmed = digits.drop(while: { $0 == "0" })
            let number = digits.isEmpty ? nil : (trimmed.isEmpty ? "0" : trimmed)
            if rest.first != "-" || number != entry.node.id.normalizedNumber {
                diags.append(Diagnostic(rule: .g5, file: entry.path, node: entry.node.id,
                                        message: "G5: filnavnet må begynne med `\(entry.node.id.normalizedNumber)-` for id `\(entry.node.id)`"))
            }
        }

        // G2: avhengighetene finnes. G3: ingen selvløkker.
        var edges: [NodeID: [NodeID]] = [:] // node → eksisterende direkte avhengigheter
        for id in ids {
            let node = nodes[id]!
            for dep in node.dependsOn {
                if dep == id {
                    diags.append(Diagnostic(rule: .g3, file: byID[id]!.path, node: id,
                                            message: "G3: `\(id)` avhenger av seg selv"))
                } else if nodes[dep] == nil {
                    diags.append(Diagnostic(rule: .g2, file: byID[id]!.path, node: id,
                                            message: "G2: avhengigheten `\(dep)` finnes ikke"))
                } else {
                    edges[id, default: []].append(dep)
                }
            }
        }

        // G3: sykler (sterkt sammenhengende komponenter med mer enn én node).
        for component in Self.cycles(ids: ids, edges: edges) {
            let first = component[0]
            let ring = (component + [first]).map(\.rawValue).joined(separator: " → ")
            diags.append(Diagnostic(rule: .g3, file: byID[first]!.path, node: first,
                                    message: "G3: sykel \(ring)"))
        }

        // G4: active/paused/done krever at alle avhengigheter er done.
        for id in ids {
            let node = nodes[id]!
            guard node.state.status != .backlog else { continue }
            for dep in edges[id, default: []] where nodes[dep]!.state != .done {
                diags.append(Diagnostic(rule: .g4, file: byID[id]!.path, node: id,
                                        message: "G4: status `\(node.state.status.rawValue)` krever at `\(dep)` er done (er `\(nodes[dep]!.state.status.rawValue)`)"))
            }
        }

        guard diags.isEmpty else {
            throw GraphViolations(diagnostics: diags.sorted {
                ($0.rule.sortKey, $0.file ?? "", $0.message) < ($1.rule.sortKey, $1.file ?? "", $1.message)
            })
        }

        // Topologisk rekkefølge (Kahn), minste id først blant likeverdige.
        var remaining = Dictionary(uniqueKeysWithValues: ids.map { ($0, Set(edges[$0, default: []])) })
        var order: [NodeID] = []
        while let next = remaining.filter({ $0.value.isEmpty }).keys.min() {
            order.append(next)
            remaining[next] = nil
            for key in remaining.keys { remaining[key]!.remove(next) }
        }

        // Transitive avhengigheter, så transitiv reduksjon: kanten u → v beholdes bare når
        // u ikke kan nås via en annen direkte avhengighet av v.
        var ancestors: [NodeID: Set<NodeID>] = [:]
        for id in order {
            ancestors[id] = edges[id, default: []].reduce(into: Set()) { $0.insert($1); $0.formUnion(ancestors[$1]!) }
        }
        var hasse: [HasseEdge] = []
        for id in order {
            let deps = edges[id, default: []]
            for u in deps where !deps.contains(where: { $0 != u && ancestors[$0]!.contains(u) }) {
                hasse.append(HasseEdge(from: u, to: id))
            }
        }

        let eligible = ids.filter { id in
            nodes[id]!.state != .done && edges[id, default: []].allSatisfy { nodes[$0]!.state == .done }
        }
        let executable = eligible.filter { id in
            let state = nodes[id]!.state
            return state.approved && state.status != .paused
        }

        self.order = order
        self.hasseEdges = hasse.sorted()
        self.eligible = eligible
        self.executable = executable
        self.nodes = nodes
        self.paths = byID.mapValues(\.path)
    }

    /// Tarjans algoritme. Gir komponenter med mer enn én node, hver sortert og rotert slik at
    /// minste id står først og ringen følger avhengighetene.
    private static func cycles(ids: [NodeID], edges: [NodeID: [NodeID]]) -> [[NodeID]] {
        var index: [NodeID: Int] = [:]
        var low: [NodeID: Int] = [:]
        var stack: [NodeID] = []
        var onStack: Set<NodeID> = []
        var counter = 0
        var result: [[NodeID]] = []

        func visit(_ v: NodeID) {
            index[v] = counter; low[v] = counter; counter += 1
            stack.append(v); onStack.insert(v)
            for w in edges[v, default: []].sorted() {
                if index[w] == nil {
                    visit(w)
                    low[v] = min(low[v]!, low[w]!)
                } else if onStack.contains(w) {
                    low[v] = min(low[v]!, index[w]!)
                }
            }
            if low[v] == index[v] {
                var component: [NodeID] = []
                while let w = stack.popLast() {
                    onStack.remove(w)
                    component.append(w)
                    if w == v { break }
                }
                if component.count > 1 { result.append(component) }
            }
        }

        for v in ids where index[v] == nil { visit(v) }

        return result.map { component in
            // Følg avhengighetene fra minste id rundt ringen (der det finnes en enkel ring).
            let members = Set(component)
            let start = component.min()!
            var ring = [start]
            var current = start
            while let next = edges[current, default: []].sorted().first(where: { members.contains($0) && !ring.contains($0) }) {
                ring.append(next)
                current = next
            }
            return ring.count == members.count ? ring : component.sorted()
        }.sorted { $0[0] < $1[0] }
    }
}

extension Rule {
    var sortKey: Int { Rule.allCases.firstIndex(of: self)! }
}
