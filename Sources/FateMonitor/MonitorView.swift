import FateCore
import SwiftUI

/// Innholdet i det flytende panelet: en kompakt topplinje og tre faner (Front, Graf, Helse).
struct MonitorView: View {
    @Bindable var model: MonitorModel
    let chooseRepo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let banner = model.banner {
                BannerView(text: banner) { model.banner = nil }
            }
            Picker("Fane", selection: $model.tab) {
                ForEach(MonitorTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if model.tab == .graf, let graph = model.snapshot?.graph, model.loadError == nil {
                // Graf-fanen styrer scrollingen selv: bare grafen scroller, detaljkortet står fast.
                GraphTab(graph: graph, selected: $model.selected, busy: model.busy, perform: model.perform)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) { content }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .padding(.top, 26) // under den gjennomsiktige tittellinjen
        .environment(\.repoRoot, model.repo)
        .frame(minWidth: 320, minHeight: 300)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(model.repo?.lastPathComponent ?? "Ingen repo").font(.headline).lineLimit(1)
            if let snapshot = model.snapshot {
                HealthBadge(snapshot: snapshot) { model.tab = .helse }
            }
            Spacer()
            Button(action: model.reload) { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.borderless).help("Last inn på nytt")
            Button(action: chooseRepo) { Image(systemName: "folder") }
                .buttonStyle(.borderless).help("Velg repo…")
        }
    }

    @ViewBuilder private var content: some View {
        if model.repo == nil {
            Text("Velg et repo med `plan/` (mappe-knappen eller menylinjen).").foregroundStyle(.secondary)
        } else if let error = model.loadError {
            Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red).textSelection(.enabled)
        } else if let snapshot = model.snapshot {
            switch model.tab {
            case .front:
                if let graph = snapshot.graph {
                    TacticalView(graph: graph, busy: model.busy, selected: model.selected, perform: model.perform)
                } else {
                    DiagnosticsView(diagnostics: snapshot.report.diagnostics)
                }
            case .graf:
                // Med gyldig graf vises GraphTab utenfor ScrollView (se body).
                DiagnosticsView(diagnostics: snapshot.report.diagnostics)
            case .helse:
                HealthView(snapshot: snapshot)
            }
        } else {
            ProgressView().controlSize(.small)
        }
    }
}

/// Klikkbar status i topplinjen: antall funn fra skanningen og plan-sjekken. Åpner Helse.
struct HealthBadge: View {
    let snapshot: Snapshot
    let open: () -> Void

    var body: some View {
        let count = snapshot.problemCount
        let ok = snapshot.isHealthy
        Button(action: open) {
            Label(ok ? "0 funn" : (count > 0 ? "\(count) funn" : "Ikke OK"),
                  systemImage: ok ? "checkmark" : "xmark")
                .font(.caption.bold())
                .padding(.horizontal, 6).padding(.vertical, 2)
                .foregroundStyle(ok ? .green : .red)
                .background((ok ? Color.green : .red).opacity(0.15), in: Capsule())
        }
        .buttonStyle(.plain)
        .help("Vis Helse")
    }
}

extension Snapshot {
    /// Alle funn som gjør `fate scan` eller `fate check` rød, som tekstlinjer.
    var problems: [String] {
        var lines = report.diagnostics.map { "\($0.rule.rawValue): \($0.message)" }
        if case .success(let scan) = scan {
            // plan_invalid er allerede med som regelbrudd fra plan-sjekken over.
            lines += scan.findings.filter { $0.code != .planInvalid || report.diagnostics.isEmpty }.map(\.message)
            lines += scan.contractDrift.map { "Kontraktsdrift i \($0.file): \($0.detail)" }
            lines += scan.avoidTerms.map { "\($0.file):\($0.line): «\($0.term)» – bruk «\($0.useInstead)»" }
        }
        return lines
    }

    var problemCount: Int { problems.count }

    var isHealthy: Bool {
        guard report.ok, case .success(let scan) = scan else { return false }
        return scan.ok
    }
}

struct BannerView: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            Spacer(minLength: 0)
            Button(action: dismiss) { Image(systemName: "xmark") }.buttonStyle(.borderless)
        }
        .padding(8)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// Når planen bryter reglene, vises bruddene og ingen knapper.
struct DiagnosticsView: View {
    let diagnostics: [Diagnostic]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Planen har \(diagnostics.count) regelbrudd – handlinger er deaktivert", systemImage: "xmark.octagon")
                .foregroundStyle(.red).font(.subheadline.bold())
            ForEach(Array(diagnostics.enumerated()), id: \.offset) { _, d in
                VStack(alignment: .leading, spacing: 1) {
                    Text(d.message).font(.callout).textSelection(.enabled)
                    if let file = d.file {
                        PathLink(path: file)
                    }
                }
            }
        }
    }
}
