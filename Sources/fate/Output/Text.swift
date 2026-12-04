import FateCore

/// Lesbar terminalvisning.
enum TextOutput {
    static func check(_ report: CheckReport) -> String {
        var lines: [String] = []
        for file in report.files {
            if let node = file.node {
                let approval = node.state.approved ? "approved" : "ikke approved"
                lines.append("ok    \(file.path)  \(node.id)  \(node.state.status.rawValue), \(approval)")
            } else {
                lines.append("FEIL  \(file.path)")
                lines += file.diagnostics.map(diagnosticLine)
            }
        }
        if !report.graphDiagnostics.isEmpty {
            lines.append("FEIL  grafregler")
            lines += report.graphDiagnostics.map(diagnosticLine)
        }
        let rules = report.rulesChecked.map(\.rawValue).joined(separator: ", ")
        var summary = "\(report.files.count) filer, \(report.diagnostics.count) brudd (regler: \(rules))"
        if !report.rulesSkipped.isEmpty {
            let skipped = report.rulesSkipped.map(\.rawValue).joined(separator: ", ")
            summary += "; ikke sjekket: \(skipped)"
        }
        lines.append(summary)
        return lines.joined(separator: "\n")
    }

    /// Brukes av front/hasse når katalogen ikke består reglene.
    static func invalid(_ report: CheckReport) -> String {
        (["Plan-katalogen bryter reglene; kjør `fate check` for detaljer:"] + report.diagnostics.map(diagnosticLine))
            .joined(separator: "\n")
    }

    static func front(_ graph: PlanGraph) -> String {
        func row(_ id: NodeID) -> String {
            let node = graph.node(id)!
            return "  \(id)  \(node.state.status.rawValue)  \(node.title)"
        }
        let waiting = graph.eligible.filter { !graph.executable.contains($0) }
        var lines = ["Executable (agent kan arbeide):"]
        lines += graph.executable.isEmpty ? ["  –"] : graph.executable.map(row)
        lines.append("Eligible, men ikke Executable (venter på menneske-godkjenning eller er paused):")
        lines += waiting.isEmpty ? ["  –"] : waiting.map(row)
        return lines.joined(separator: "\n")
    }

    static func hasse(_ graph: PlanGraph) -> String {
        var lines = ["Topologisk rekkefølge:"]
        lines += graph.order.map { "  \($0)  \(graph.node($0)!.title)" }
        lines.append("Hasse-kanter (avhengighet → avhengig):")
        lines += graph.hasseEdges.isEmpty ? ["  –"] : graph.hasseEdges.map { "  \($0.from) → \($0.to)" }
        return lines.joined(separator: "\n")
    }

    private static func diagnosticLine(_ d: Diagnostic) -> String {
        let at = d.line.map { " (linje \($0))" } ?? ""
        let file = d.file.map { "\($0): " } ?? ""
        return "      [\(d.rule.rawValue)] \(file)\(d.message)\(at)"
    }
}
