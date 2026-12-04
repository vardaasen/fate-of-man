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
                for d in file.diagnostics {
                    let at = d.line.map { " (linje \($0))" } ?? ""
                    lines.append("      [\(d.rule.rawValue)] \(d.message)\(at)")
                }
            }
        }
        let rules = report.rulesChecked.map(\.rawValue).joined(separator: ", ")
        lines.append("\(report.files.count) filer, \(report.diagnostics.count) brudd (regler: \(rules))")
        return lines.joined(separator: "\n")
    }
}
