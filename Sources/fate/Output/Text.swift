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

    /// `fate content check`: én linje per innholdsfil med bruddene under, så bruddene uten fil
    /// (deklarasjonen, logger uten fil og sykler) og til slutt en oppsummering. Tekst fra
    /// prosjektet renses for kontrolltegn.
    static func contentCheck(_ report: ContentReport) -> String {
        var lines: [String] = []
        var shown = Set<Int>()
        let diagnostics = Array(report.diagnostics.enumerated())
        func line(_ d: ContentDiagnostic) -> String {
            let at = d.line.map { " (linje \($0))" } ?? ""
            let file = d.file.map { "\($0): " } ?? ""
            return TextCell.sanitize("      [\(d.rule.rawValue)] \(file)\(d.message)\(at)")
        }
        for file in report.files {
            let mine = diagnostics.filter { _, d in d.file == file.path || (file.id != nil && d.id == file.id) }
            shown.formUnion(mine.map(\.offset))
            var head = "\(file.ok ? "ok  " : "FEIL")  \(file.path)  \(file.id ?? "–")"
            if let state = file.state {
                head += "  \(state)"
                if let effective = file.effectiveState, effective != state { head += ", effektivt \(effective)" }
            }
            if let time = file.readingTime { head += "  lesetid \(time)" }
            if !file.stale.isEmpty { head += "  stale: \(file.stale.joined(separator: ", "))" }
            lines.append(TextCell.sanitize(head))
            lines += mine.map { line($0.element) }
        }
        let rest = diagnostics.filter { !shown.contains($0.offset) }
        for (file, group) in Dictionary(grouping: rest, by: { $0.element.file ?? "" }).sorted(by: { $0.key < $1.key }) {
            lines.append(TextCell.sanitize("FEIL  \(file.isEmpty ? "grafregler" : file)"))
            lines += group.map { line($0.element) }
        }
        let rules = report.rulesChecked.map(\.rawValue).joined(separator: ", ")
        var summary = "\(report.files.count) filer, \(report.diagnostics.count) brudd (regler: \(rules))"
        if !report.rulesSkipped.isEmpty {
            summary += "; ikke sjekket: \(report.rulesSkipped.map(\.rawValue).joined(separator: ", "))"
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

    /// «OK» når repoet er sunt; ellers kontroll-lagene og alle funn.
    static func scan(_ r: ScanReport) -> String {
        if r.ok { return "OK" }
        var lines: [String] = []
        for layer in r.layers {
            lines.append("\(layer.layer.rawValue)  \(layer.enforcement.rawValue)")
            lines += layer.evidence.map { "      \($0.enforcement.rawValue): \($0.path) – \($0.detail)" }
            lines += layer.findings.map { "  FUNN [\($0.code.rawValue)] \($0.path ?? "-"): \($0.message)" }
        }
        lines.append("Harnesser:")
        for h in r.harnesses {
            let cells = h.layers.map { "\($0.layer.rawValue) \($0.enforcement.rawValue)" }.joined(separator: "  ")
            lines.append("  \(h.harness.rawValue.padding(toLength: 12, withPad: " ", startingAt: 0)) \(cells)")
            lines += h.findings.map { "    FUNN [\($0.code.rawValue)] \($0.path ?? "-"): \($0.message)" }
        }
        if !r.contractDrift.isEmpty {
            lines.append("Kontraktsdrift:")
            lines += r.contractDrift.map { "  [\($0.kind.rawValue)] \($0.file): \($0.detail)" }
        }
        if !r.avoidTerms.isEmpty {
            lines.append("_Avoid_-termer:")
            lines += r.avoidTerms.map { "  \($0.file):\($0.line)  «\($0.term)» → \($0.useInstead)" }
        }
        if let p = r.profile {
            let kind = p.detected ? "gjenkjent" : "valgt"
            lines.append("Profil (\(kind)): \(p.name), \(p.present)/\(p.total) filer")
            if !p.detected { lines += p.missing.map { "  mangler: \($0)" } }
        }
        lines += r.notes.map { "Merk: \($0)" }
        return lines.joined(separator: "\n")
    }

    static func gate(_ report: GateReport) -> String {
        let range = "\(report.baseOID.short)..\(report.headOID.short)"
        if report.passed {
            return "OK  \(range) (main: \(report.mainOID.short), \(report.commitsChecked) commits, \(report.filesChanged) filer)"
        }
        var lines = ["AVVIST  \(range) (main: \(report.mainOID.short), \(report.violations.count) brudd)"]
        for v in report.violations {
            let commitPart = v.commit.map { " (\($0.short))" } ?? ""
            lines.append("  [\(v.rule.rawValue)]\(commitPart) \(v.message)")
        }
        return lines.joined(separator: "\n")
    }

    static func merge(_ outcome: MergeOutcome) -> String {
        switch outcome {
        case .merged(let branch, let from, let to, let commits, let files):
            return "MERGED  \(branch): \(from.short) → \(to.short) (\(commits) commits, \(files) filer)"
        case .rejected(let branch, let report):
            var lines = ["AVVIST  \(branch) urørt (\(report.baseOID.short)..\(report.headOID.short), \(report.violations.count) brudd)"]
            for v in report.violations {
                let commitPart = v.commit.map { " (\($0.short))" } ?? ""
                lines.append("  [\(v.rule.rawValue)]\(commitPart) \(v.message)")
            }
            return lines.joined(separator: "\n")
        case .blocked(let reason, let message):
            return "BLOKKERT [\(reason.rawValue)] \(message)"
        }
    }

    private static func diagnosticLine(_ d: Diagnostic) -> String {
        let at = d.line.map { " (linje \($0))" } ?? ""
        let file = d.file.map { "\($0): " } ?? ""
        return "      [\(d.rule.rawValue)] \(file)\(d.message)\(at)"
    }
}
