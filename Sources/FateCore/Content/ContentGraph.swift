/// CG1–CG3 for innholdsfilene som består CF.
enum ContentGraphCheck {
    struct Result {
        var diagnostics: [ContentDiagnostic] = []
        /// Alle kanter med et mål som finnes, sortert og uten duplikater.
        var edges: [ContentEdge] = []
        /// Den første filen med hver id, blant filene som består CF.
        var byId: [String: ParsedContentFile] = [:]
    }

    static func check(_ files: [ParsedContentFile]) -> Result {
        var result = Result()
        let ok = files.filter(\.ok)
        // CG1
        for file in ok {
            guard let id = file.id else { continue }
            if result.byId[id] != nil {
                result.diagnostics.append(ContentDiagnostic(rule: .cg1, file: file.path, id: id,
                                                            message: "id-en `\(id)` brukes også av \(result.byId[id]!.path)"))
            } else {
                result.byId[id] = file
            }
        }
        // CG2, og kantene for CG3
        var edges: Set<ContentEdge> = []
        /// Én graf per feltnavn, på tvers av typene: feltnavn → fra → til.
        var acyclic: [String: [String: Set<String>]] = [:]
        for file in ok {
            guard let id = file.id else { continue }
            for (field, targets) in file.edges {
                guard case .edge(let targetTypes, let isAcyclic)? = file.type.fields[field] else { continue }
                for target in targets {
                    guard let found = result.byId[target], targetTypes.contains(found.type.name) else {
                        result.diagnostics.append(ContentDiagnostic(
                            rule: .cg2, file: file.path, id: id,
                            message: "`\(field)` peker på `\(target)`, som ikke er en innholdsfil av typen \(targetTypes.joined(separator: " eller "))"))
                        continue
                    }
                    edges.insert(ContentEdge(from: target, to: id))
                    if isAcyclic { acyclic[field, default: [:]][target, default: []].insert(id) }
                }
            }
        }
        result.edges = edges.sorted()
        // CG3
        for (field, graph) in acyclic.sorted(by: { $0.key < $1.key }) {
            for (from, tos) in graph.sorted(by: { $0.key < $1.key }) where tos.contains(from) {
                result.diagnostics.append(ContentDiagnostic(rule: .cg3, id: from, message: "`\(from)` peker på seg selv i `\(field)`"))
            }
            if let cycle = firstCycle(graph) {
                result.diagnostics.append(ContentDiagnostic(rule: .cg3, id: cycle.first,
                                                            message: "sykel i `\(field)`: \(cycle.joined(separator: " → "))"))
            }
        }
        return result
    }

    /// Den første sykelen med minst to noder, i en fast rekkefølge.
    static func firstCycle(_ adjacency: [String: Set<String>]) -> [String]? {
        var state: [String: Int] = [:]   // 1 = på stakken, 2 = ferdig
        var stack: [String] = []
        func visit(_ node: String) -> [String]? {
            state[node] = 1
            stack.append(node)
            for next in (adjacency[node] ?? []).sorted() where next != node {
                if state[next] == 1, let start = stack.firstIndex(of: next) { return Array(stack[start...]) + [next] }
                if state[next] == nil, let cycle = visit(next) { return cycle }
            }
            stack.removeLast()
            state[node] = 2
            return nil
        }
        for node in adjacency.keys.sorted() where state[node] == nil {
            if let cycle = visit(node) { return cycle }
        }
        return nil
    }
}
