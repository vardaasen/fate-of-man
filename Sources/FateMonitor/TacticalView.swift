import FateCore
import SwiftUI

/// Taktisk linje: Executable (agenten kan arbeide) og Eligible som venter på mennesket, tydelig
/// adskilt. Knappene er bare de handlingene som er lovlige for noden nå.
struct TacticalView: View {
    let graph: PlanGraph
    let busy: Bool
    let selected: NodeID?
    let perform: (HumanAction, NodeID) -> Void

    private var waiting: [NodeID] { graph.eligible.filter { !graph.executable.contains($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            section("Executable", subtitle: "agenten kan arbeide", systemImage: "bolt.fill", tint: .green,
                    ids: graph.executable, empty: "Ingen node er Executable.")
            section("Eligible", subtitle: "venter på deg", systemImage: "hand.raised.fill", tint: .orange,
                    ids: waiting, empty: "Ingen node venter på godkjenning.")
        }
    }

    private func section(_ title: String, subtitle: String, systemImage: String, tint: Color,
                         ids: [NodeID], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: systemImage).foregroundStyle(tint)
                Text(title).font(.subheadline.bold())
                Text("– \(subtitle)").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text("\(ids.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            if ids.isEmpty {
                Text(empty).font(.callout).foregroundStyle(.secondary)
            } else {
                ForEach(ids, id: \.self) { id in
                    if let node = graph.node(id) {
                        NodeRow(node: node, path: graph.path(id), actions: graph.availableActions(for: id), busy: busy) { perform($0, id) }
                            .padding(4)
                            .background(id == selected ? Color.accentColor.opacity(0.15) : .clear,
                                        in: RoundedRectangle(cornerRadius: 6))
                    }
                }
            }
        }
        .padding(10)
        .background(tint.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tint.opacity(0.25)))
    }
}

struct NodeRow: View {
    let node: PlanNode
    let path: String?
    let actions: [HumanAction]
    let busy: Bool
    let perform: (HumanAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(node.id.rawValue).font(.callout.monospaced().bold())
                StatusBadge(state: node.state)
                Spacer()
                if let path { PathLink(path: path, font: .caption2.monospaced()).foregroundStyle(.secondary) }
            }
            Text(node.title.rawValue).font(.callout).lineLimit(2).foregroundStyle(.primary.opacity(0.85))
                .textSelection(.enabled)
            ActionButtons(actions: actions, busy: busy, perform: perform)
        }
        .padding(.vertical, 2)
    }
}

/// De lovlige menneskehandlingene for en node, brukt i Front og i detaljkortet i Graf.
struct ActionButtons: View {
    let actions: [HumanAction]
    let busy: Bool
    let perform: (HumanAction) -> Void

    var body: some View {
        if !actions.isEmpty {
            HStack(spacing: 6) {
                ForEach(actions, id: \.self) { action in
                    Button(action.label) { perform(action) }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                        .tint(action == .revoke ? .red : action == .approve ? .green : nil)
                }
            }
            .disabled(busy)
        }
    }
}

struct StatusBadge: View {
    let state: NodeState

    var body: some View {
        Text(label)
            .font(.caption2.bold())
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }

    private var label: String {
        state.status.rawValue + (state.approved ? "" : " · ikke godkjent")
    }

    private var color: Color {
        switch state.status {
        case .active: .blue
        case .paused: .orange
        case .done: .gray
        case .backlog: .secondary
        }
    }
}
