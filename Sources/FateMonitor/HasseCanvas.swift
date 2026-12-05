import FateCore
import SwiftUI

/// Hasse-diagrammet tegnet i en ren SwiftUI `Canvas` i ekte Hasse-retning: nedenfra og opp, med
/// minimale elementer (rang 0) nederst og fronten øverst. Plassering fra ``HasseLayout``; klikk
/// velger en node.
struct HasseCanvas: View {
    let graph: PlanGraph
    @Binding var selected: NodeID?

    private static let node = CGSize(width: 56, height: 22)
    private static let gap = CGSize(width: 10, height: 20)
    /// Luft rundt grafen, så markeringsringen (3 pt utenfor noden) aldri klippes.
    private static let pad = CGSize(width: 6, height: 14)

    private var layout: HasseLayout { HasseLayout(graph) }

    var body: some View {
        let layout = layout
        let height = Self.height(layout)
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { proxy in
                let rects = Self.rects(layout, width: proxy.size.width)
                Canvas { context, _ in
                    draw(edges: rects, in: &context)
                    for id in graph.order { if let rect = rects[id] { draw(node: id, rect: rect, in: &context) } }
                }
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { point in
                    let hit = rects.first { $0.value.insetBy(dx: -3, dy: -3).contains(point) }?.key
                    selected = hit == selected ? nil : hit
                }
            }
            .frame(height: height)
        }
    }

    static func height(_ layout: HasseLayout) -> CGFloat {
        let ranks = CGFloat(max(layout.ranks.count, 1))
        return ranks * (node.height + gap.height) - gap.height + 2 * pad.height
    }

    /// Hver rang sentreres horisontalt. Brukes både til tegning og treff-test.
    static func rects(_ layout: HasseLayout, width: CGFloat) -> [NodeID: CGRect] {
        var out: [NodeID: CGRect] = [:]
        let pitch = node.width + gap.width
        let usable = max(node.width, width - 2 * pad.width)
        let fit = max(1, Int((usable + gap.width) / pitch))
        let top = layout.ranks.count - 1
        for (r, ids) in layout.ranks.enumerated() {
            // Brede ranger klemmes sammen heller enn å gå utenfor panelet.
            let step = ids.count > fit ? max(node.width * 0.6, (usable - node.width) / CGFloat(max(ids.count - 1, 1))) : pitch
            let total = CGFloat(ids.count - 1) * step + node.width
            let x0 = pad.width + max(0, (usable - total) / 2)
            // Høyeste rang øverst, rang 0 nederst.
            let y = pad.height + CGFloat(top - r) * (node.height + gap.height)
            for (i, id) in ids.enumerated() {
                out[id] = CGRect(x: x0 + CGFloat(i) * step, y: y, width: node.width, height: node.height)
            }
        }
        return out
    }

    private func draw(edges rects: [NodeID: CGRect], in context: inout GraphicsContext) {
        var path = Path()
        for edge in graph.hasseEdges {
            guard let a = rects[edge.from], let b = rects[edge.to] else { continue }
            // Avhengigheten ligger under: kanten går fra toppen av `from` opp til bunnen av `to`.
            let start = CGPoint(x: a.midX, y: a.minY)
            let end = CGPoint(x: b.midX, y: b.maxY)
            let bend = (end.y - start.y) / 2
            path.move(to: start)
            path.addCurve(to: end, control1: CGPoint(x: start.x, y: start.y + bend),
                          control2: CGPoint(x: end.x, y: end.y - bend))
        }
        context.stroke(path, with: .color(.secondary.opacity(0.6)), lineWidth: 1)
    }

    private func draw(node id: NodeID, rect: CGRect, in context: inout GraphicsContext) {
        guard let node = graph.node(id) else { return }
        let shape = Path(roundedRect: rect, cornerRadius: 5)
        context.fill(shape, with: .color(Self.fill(node.state.status)))

        if graph.executable.contains(id) {
            context.stroke(shape, with: .color(.green), lineWidth: 2.5)
        } else if graph.eligible.contains(id) {
            context.stroke(shape, with: .color(.orange), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
        } else {
            context.stroke(shape, with: .color(.secondary.opacity(0.5)), lineWidth: 1)
        }
        if id == selected {
            context.stroke(Path(roundedRect: rect.insetBy(dx: -3, dy: -3), cornerRadius: 7),
                           with: .color(.accentColor), lineWidth: 2)
        }
        let text = Text(id.rawValue).font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundColor(node.state == .done ? .secondary : .primary)
        context.draw(text, at: CGPoint(x: rect.midX, y: rect.midY))
    }

    static func fill(_ status: NodeStatus) -> Color {
        switch status {
        case .done: .gray.opacity(0.22)
        case .active: .blue.opacity(0.28)
        case .paused: .orange.opacity(0.28)
        case .backlog: .clear
        }
    }
}

/// Graf-fanen: bare grafen scroller. Detaljkortet står fast under grafen, eller til venstre for
/// den når panelet er minst 520 pt bredt, så kortet og knappene alltid er helt synlige.
struct GraphTab: View {
    let graph: PlanGraph
    @Binding var selected: NodeID?
    let busy: Bool
    let perform: (HumanAction, NodeID) -> Void

    static let sideBySideWidth: CGFloat = 520

    var body: some View {
        GeometryReader { proxy in
            if proxy.size.width >= Self.sideBySideWidth {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 10) {
                        details
                        GraphLegend(compact: true)
                        Spacer(minLength: 0)
                    }
                    .frame(width: 220)
                    graphArea
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    graphArea
                    GraphLegend(compact: false)
                    details
                }
            }
        }
    }

    private var graphArea: some View {
        ScrollView(.vertical) {
            HasseCanvas(graph: graph, selected: $selected)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder private var details: some View {
        if let id = selected, let node = graph.node(id) {
            NodeDetailCard(node: node, path: graph.path(id), predicate: Self.predicate(id, graph),
                           actions: graph.availableActions(for: id), busy: busy) { perform($0, id) }
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Klikk en node for detaljer og handlinger.").font(.caption).foregroundStyle(.secondary)
        }
    }

    static func predicate(_ id: NodeID, _ graph: PlanGraph) -> String {
        if graph.node(id)?.state == .done { return "ferdig" }
        if graph.executable.contains(id) { return "Executable" }
        if graph.eligible.contains(id) { return "Eligible" }
        return "ikke Eligible (venter på avhengigheter)"
    }
}

struct GraphLegend: View {
    /// I smal sidekolonne brytes forklaringen i to linjer.
    let compact: Bool

    var body: some View {
        let layout = compact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            HStack(spacing: 8) {
                swatch(fill: .clear, stroke: .green, width: 2.5, dash: [], "Executable")
                swatch(fill: .clear, stroke: .orange, width: 1.5, dash: [3, 2], "Eligible")
            }
            HStack(spacing: 8) {
                swatch(fill: HasseCanvas.fill(.active), stroke: .secondary.opacity(0.5), width: 1, dash: [], "active")
                swatch(fill: HasseCanvas.fill(.paused), stroke: .secondary.opacity(0.5), width: 1, dash: [], "paused")
                swatch(fill: HasseCanvas.fill(.done), stroke: .secondary.opacity(0.5), width: 1, dash: [], "done")
            }
        }
        .font(.caption2)
    }

    private func swatch(fill: Color, stroke: Color, width: CGFloat, dash: [CGFloat], _ label: String) -> some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 3).fill(fill)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(stroke, style: StrokeStyle(lineWidth: width, dash: dash)))
                .frame(width: 14, height: 10)
            Text(label)
        }
    }
}

/// Kompakt kort for valgt node: felt fra frontmatter og de lovlige handlingene.
struct NodeDetailCard: View {
    let node: PlanNode
    let path: String?
    let predicate: String
    let actions: [HumanAction]
    let busy: Bool
    let perform: (HumanAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(node.id.rawValue).font(.callout.monospaced().bold())
                StatusBadge(state: node.state)
                Spacer()
                Text(predicate).font(.caption).foregroundStyle(.secondary)
            }
            Text(node.title.rawValue).font(.callout).fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
                field("Plannivå", node.level == .strategic ? "strategisk" : "taktisk")
                field("Status", node.state.status.rawValue)
                field("Menneske-godkjenning", node.state.approved ? "ja" : "nei")
                field("Avhengigheter", node.dependsOn.ids.isEmpty ? "ingen" : node.dependsOn.ids.map(\.rawValue).joined(separator: ", "))
                field("Tools", node.tools.tools.map(\.rawValue).joined(separator: ", "))
                if let path {
                    GridRow {
                        Text("Fil").foregroundStyle(.secondary)
                        PathLink(path: path)
                    }
                }
            }
            .font(.caption)
            .textSelection(.enabled)
            ActionButtons(actions: actions, busy: busy, perform: perform)
        }
        .padding(10)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor.opacity(0.3)))
    }

    private func field(_ name: String, _ value: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary)
            Text(value).fixedSize(horizontal: false, vertical: true)
        }
    }
}
