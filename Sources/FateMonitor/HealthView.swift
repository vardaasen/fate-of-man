import FateCore
import SwiftUI

/// Helse-fanen: de fem kontroll-lagene med norske navn og funn, agentenes porter (L2–L4) og
/// git-gulvet. Alt står i klartekst; ingenting avhenger av tooltips i panelet.
struct HealthView: View {
    let snapshot: Snapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EnforcementLegend()
            switch snapshot.scan {
            case .success(let scan):
                LayerList(layers: scan.layers)
                Divider()
                AgentPorts(harnesses: scan.harnesses.filter { $0.harness != .git })
                Divider()
                if let git = scan.harnesses.first(where: { $0.harness == .git }) {
                    GitFloor(report: git)
                }
                OtherProblems(scan: scan)
            case .failure(let error):
                Label("Skanningen feilet: \(String(describing: error))", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red).font(.callout)
            }
        }
    }
}

extension ControlLayer {
    var name: String {
        switch self {
        case .l1: "Intensjon"
        case .l2: "Godkjenning"
        case .l3: "Plan & front"
        case .l4: "Runtime-port"
        case .l5: "Verifikasjon"
        }
    }
}

extension Enforcement {
    var color: Color {
        switch self {
        case .hardPort: .green
        case .mykRegel: .yellow
        case .mangler: .red
        }
    }

    var label: String {
        switch self {
        case .hardPort: "Hard port"
        case .mykRegel: "Myk regel"
        case .mangler: "Mangler"
        }
    }
}

struct EnforcementDot: View {
    let enforcement: Enforcement
    var body: some View { Circle().fill(enforcement.color).frame(width: 8, height: 8) }
}

/// Én linje som forklarer fargene.
struct EnforcementLegend: View {
    var body: some View {
        HStack(spacing: 10) {
            ForEach([Enforcement.hardPort, .mykRegel, .mangler], id: \.self) { e in
                HStack(spacing: 4) {
                    EnforcementDot(enforcement: e)
                    Text(e.label)
                }
            }
            Text("· rødt = funn").foregroundStyle(.secondary)
        }
        .font(.caption)
    }
}

/// Kontroll-lagene med beviset fra skanningen: én linje med stiene alltid synlig, og hele
/// beviset (håndheving, sti, detalj) når raden klikkes.
struct LayerList: View {
    let layers: [LayerReport]
    @State private var expanded: Set<ControlLayer> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Kontroll-lag").font(.subheadline.bold())
                Spacer()
                Text("klikk for bevis").font(.caption2).foregroundStyle(.secondary)
            }
            ForEach(layers, id: \.layer) { report in
                let color = report.findings.isEmpty ? report.enforcement.color : .red
                let open = expanded.contains(report.layer)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Image(systemName: open ? "chevron.down" : "chevron.right")
                            .font(.caption2).foregroundStyle(.secondary).frame(width: 8)
                        Text(report.layer.rawValue)
                            .font(.caption.monospaced().bold())
                            .frame(width: 26)
                            .padding(.vertical, 2)
                            .background(color.opacity(0.22), in: Capsule())
                            .overlay(Capsule().strokeBorder(color.opacity(0.7)))
                        Text(report.layer.name).font(.callout)
                        Spacer()
                        Text(report.enforcement.label).font(.caption.bold()).foregroundStyle(report.enforcement.color)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if open { expanded.remove(report.layer) } else { expanded.insert(report.layer) }
                    }
                    Group {
                        if open {
                            EvidenceList(evidence: report.evidence)
                        } else {
                            Text(Self.paths(report.evidence)).font(.caption).foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .lineLimit(1).truncationMode(.tail)
                        }
                        ForEach(Array(report.findings.enumerated()), id: \.offset) { _, finding in
                            Text(finding.message).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.leading, 46)
                }
            }
        }
    }

    /// Unike stier i rekkefølge, for undertittelen.
    static func paths(_ evidence: [Evidence]) -> String {
        var seen = Set<String>()
        let unique = evidence.map(\.path).filter { seen.insert($0).inserted }
        return unique.isEmpty ? "ingen bevis funnet" : unique.joined(separator: ", ")
    }
}

struct EvidenceList: View {
    let evidence: [Evidence]

    var body: some View {
        if evidence.isEmpty {
            Text("ingen bevis funnet").font(.caption).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(evidence.enumerated()), id: \.offset) { _, e in
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        EnforcementDot(enforcement: e.enforcement)
                        VStack(alignment: .leading, spacing: 0) {
                            PathLink(path: e.path)
                            Text(e.harness.map { "\(AgentPorts.name($0)): \(e.detail)" } ?? e.detail)
                                .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}

/// Agent-portene (Claude Code, agy, Copilot) mot L2–L4, der portene håndheves per agent.
struct AgentPorts: View {
    let harnesses: [HarnessReport]
    private let columns: [ControlLayer] = [.l2, .l3, .l4]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Agent-porter i repoet (PreToolUse)").font(.subheadline.bold())
                Text("Grønn = blokkerende hook koblet og kjørbar i repoet").font(.caption).foregroundStyle(.secondary)
            }
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 5) {
                GridRow {
                    Color.clear.frame(width: 1, height: 1)
                    ForEach(columns, id: \.self) { layer in
                        Text(layer.rawValue).font(.caption2.monospaced()).foregroundStyle(.secondary)
                            .gridColumnAlignment(.center)
                    }
                }
                ForEach(harnesses, id: \.harness) { report in
                    GridRow {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(Self.name(report.harness)).font(.callout)
                                .foregroundStyle(report.wired ? .primary : .secondary)
                            if !report.wired {
                                Text("ikke koblet").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        ForEach(columns, id: \.self) { layer in
                            if let cell = report.layers.first(where: { $0.layer == layer }) {
                                EnforcementDot(enforcement: cell.enforcement)
                            } else {
                                Color.clear.frame(width: 8, height: 8)
                            }
                        }
                    }
                    ForEach(Array(report.findings.enumerated()), id: \.offset) { _, finding in
                        GridRow {
                            Text(finding.message).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                                .gridCellColumns(4).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    static func name(_ id: HarnessID) -> String {
        switch id {
        case .claudeCode: "Claude Code"
        case .agy: "agy"
        case .copilot: "Copilot"
        case .git: "git"
        default: id.rawValue
        }
    }
}

/// Git-gulvet (`pre-commit`) gjelder alle, også mennesker. Det dekker bare L3 og L4.
struct GitFloor: View {
    let report: HarnessReport

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Git-gulv (`pre-commit`)").font(.subheadline.bold())
            row(.l3, check: "`fate check`")
            row(.l4, check: "`no-machine-paths`")
            ForEach(Array(report.findings.enumerated()), id: \.offset) { _, finding in
                Text(finding.message).font(.caption).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func row(_ layer: ControlLayer, check: LocalizedStringKey) -> some View {
        let enforcement = report.layers.first(where: { $0.layer == layer })?.enforcement ?? .mangler
        HStack(spacing: 6) {
            EnforcementDot(enforcement: enforcement)
            Text(layer.rawValue).font(.caption.monospaced().bold())
            Text(check).font(.callout)
            Spacer()
            Text(enforcement.label).font(.caption.bold()).foregroundStyle(enforcement.color)
        }
    }
}

/// Kontraktsdrift og _Avoid_-termer teller også i funn-badgen, så de vises her.
struct OtherProblems: View {
    let scan: ScanReport

    var body: some View {
        let lines = scan.contractDrift.map { "Kontraktsdrift i \($0.file): \($0.detail)" }
            + scan.avoidTerms.map { "\($0.file):\($0.line): «\($0.term)» – bruk «\($0.useInstead)»" }
        if !lines.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Text("Andre funn").font(.subheadline.bold())
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.caption).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
