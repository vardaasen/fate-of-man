import FateCore
import SwiftUI

/// Innholdet i det flytende panelet.
struct MonitorView: View {
    let model: MonitorModel
    let chooseRepo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let banner = model.banner {
                BannerView(text: banner) { model.banner = nil }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
        .padding(.top, 28) // under den gjennomsiktige tittellinjen
        .frame(minWidth: 300, minHeight: 200)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: model.menuBarSymbol).foregroundStyle(.secondary)
            Text(model.repo?.lastPathComponent ?? "Ingen repo").font(.headline).lineLimit(1)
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
            Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
        } else if let snapshot = model.snapshot {
            if let graph = snapshot.graph {
                TacticalView(graph: graph, busy: model.busy, perform: model.perform)
            } else {
                DiagnosticsView(diagnostics: snapshot.report.diagnostics)
            }
        } else {
            ProgressView().controlSize(.small)
        }
    }
}

struct BannerView: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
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
                    Text(d.message).font(.callout)
                    if let file = d.file {
                        Text(URL(fileURLWithPath: file).lastPathComponent).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
