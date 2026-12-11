// Ren tekstrendering for `fate tui`: tilstand inn, linjer ut. Ingen terminal-I/O her; den bor i
// `fate`-targetet. Linjene har en stil, og terminalen gjør stilen om til ANSI.

/// De tre visningene, med samme tast som fanenummeret i FateMonitor.
public enum TerminalView: Int, CaseIterable, Sendable, Hashable {
    case front = 1, graf, helse

    public var title: String {
        switch self {
        case .front: "Front"
        case .graf: "Graf"
        case .helse: "Helse"
        }
    }
}

/// Glyfene i visningene. `ascii` er for terminaler og fonter uten Unicode.
public struct TerminalGlyphs: Sendable, Hashable {
    public let backlog, active, paused, done: String
    public let pointer, up, rule, ellipsis: String
    public let ascii: Bool

    public static let unicode = TerminalGlyphs(backlog: "○", active: "●", paused: "◐", done: "✓",
                                               pointer: "▸", up: "↑", rule: "─", ellipsis: "…", ascii: false)
    public static let plain = TerminalGlyphs(backlog: "o", active: "*", paused: "=", done: "x",
                                             pointer: ">", up: "^", rule: "-", ellipsis: "~", ascii: true)

    public func status(_ status: NodeStatus) -> String {
        switch status {
        case .backlog: backlog
        case .active: active
        case .paused: paused
        case .done: done
        }
    }
}

/// Én linje på skjermen. `node` er satt for linjer som kan velges.
public struct TerminalLine: Sendable, Hashable {
    public enum Style: Sendable, Hashable { case plain, header, dim, selected, good, warn, bad }

    public let text: String
    public let style: Style
    public let node: NodeID?

    public init(_ text: String, _ style: Style = .plain, node: NodeID? = nil) {
        self.text = text
        self.style = style
        self.node = node
    }
}

/// Det TUI-en viser nå. Endres av tastene; selve dataene kommer fra ``RepoSnapshot``.
public struct TerminalScreenState: Sendable, Hashable {
    public var view: TerminalView
    public var selected: NodeID?
    public var glyphs: TerminalGlyphs
    public var repoName: String
    /// Melding i bunnlinjen etter en handling. `nil` viser tastehjelpen.
    public var status: TerminalStatus?
    /// Rulling i Helse, som ikke har noe valg å følge. Klemmes av ``TerminalScreen/clampScroll(_:snapshot:loadError:state:width:height:)``.
    public var scroll: Int

    public init(view: TerminalView = .front, selected: NodeID? = nil, glyphs: TerminalGlyphs = .unicode,
                repoName: String, status: TerminalStatus? = nil, scroll: Int = 0) {
        self.view = view
        self.selected = selected
        self.glyphs = glyphs
        self.repoName = repoName
        self.status = status
        self.scroll = scroll
    }
}

/// Melding i bunnlinjen: kvittering (grønn) eller feil (rød).
public struct TerminalStatus: Sendable, Hashable {
    public let text: String
    public let isError: Bool

    public init(_ text: String, isError: Bool) {
        self.text = text
        self.isError = isError
    }
}

public enum TerminalScreen {
    /// Nodene `j`/`k` flytter mellom i visningen, i den rekkefølgen de står på skjermen.
    public static func selectable(_ view: TerminalView, in graph: PlanGraph) -> [NodeID] {
        switch view {
        case .front: frontGroups(graph).flatMap(\.ids)
        case .graf: HasseLayout(graph).ranks.reversed().flatMap { $0 }
        case .helse: []
        }
    }

    /// Valget beholdes når noden finnes i listen, ellers velges den første.
    public static func normalize(_ selected: NodeID?, in list: [NodeID]) -> NodeID? {
        if let selected, list.contains(selected) { return selected }
        return list.first
    }

    /// Flytter valget `delta` steg og stopper i endene.
    public static func move(_ selected: NodeID?, by delta: Int, in list: [NodeID]) -> NodeID? {
        guard !list.isEmpty else { return selected }
        guard let selected, let i = list.firstIndex(of: selected) else { return list.first }
        return list[min(max(i + delta, 0), list.count - 1)]
    }

    /// Under denne bredden brukes korte overskrifter i Front.
    public static let narrowWidth = 44
    /// Under denne bredden brukes korte håndhevingsnavn i Helse (`Hard`/`Myk`).
    public static let tinyWidth = 28
    /// Fra denne bredden viser Graf også nodetittelen.
    public static let grafTitleWidth = 48

    /// Hele skjermen: nøyaktig `height` linjer, hver høyst `width` tegn. Topplinjen og bunnlinjen
    /// står fast, og kroppen fylles ut med tomme linjer imellom.
    public static func render(snapshot: RepoSnapshot?, loadError: String?, state: TerminalScreenState,
                              width: Int, height: Int) -> [TerminalLine] {
        guard height > 0 else { return [] }
        let g = state.glyphs
        let (top, fullBody, bottom) = parts(snapshot: snapshot, loadError: loadError, state: state, width: width)
        let bodyHeight = max(0, height - top.count - bottom.count)
        var body: [TerminalLine]
        if state.view == .helse {
            let offset = min(max(0, state.scroll), max(0, fullBody.count - bodyHeight))
            body = Array(fullBody.dropFirst(offset).prefix(bodyHeight))
        } else {
            body = scrolled(fullBody, to: state.selected, height: bodyHeight)
        }
        body += Array(repeating: TerminalLine(""), count: bodyHeight - body.count)
        var lines = top + body + bottom
        // Svært lave paner: bunnlinjen (tastehjelpen) går foran skillelinjene.
        if lines.count > height { lines = Array((top.prefix(1) + bottom.suffix(1)).suffix(height)) }
        // Alt som vises (titler, feil, status, reponavn) går gjennom denne ene rensingen.
        return lines.map {
            TerminalLine(TextCell.truncate(TextCell.sanitize($0.text, ascii: g.ascii), to: width, ascii: g.ascii),
                         $0.style, node: $0.node)
        }
    }

    /// Rullingen i Helse klemt til innholdet, så `k` virker med en gang etter at bunnen er nådd.
    public static func clampScroll(_ scroll: Int, snapshot: RepoSnapshot?, loadError: String?,
                                   state: TerminalScreenState, width: Int, height: Int) -> Int {
        let (top, body, bottom) = parts(snapshot: snapshot, loadError: loadError, state: state, width: width)
        let bodyHeight = max(0, height - top.count - bottom.count)
        return min(max(0, scroll), max(0, body.count - bodyHeight))
    }

    private static func parts(snapshot: RepoSnapshot?, loadError: String?, state: TerminalScreenState,
                              width: Int) -> (top: [TerminalLine], body: [TerminalLine], bottom: [TerminalLine]) {
        let g = state.glyphs
        let rule = TerminalLine(String(repeating: g.rule, count: max(0, width)), .dim)
        let top = header(snapshot: snapshot, loadError: loadError, state: state, width: width) + [rule]

        var body: [TerminalLine]
        var detail: TerminalLine?
        if let loadError {
            body = [TerminalLine("Kan ikke lese planen:", .bad), TerminalLine(loadError, .bad)]
        } else if let snapshot {
            switch state.view {
            case .front, .graf:
                if let graph = snapshot.graph {
                    body = state.view == .front
                        ? front(graph, state.selected, g, width: width)
                        : graf(graph, state.selected, g, width: width)
                    if let id = state.selected, let node = graph.node(id) {
                        detail = TerminalLine("\(id) · \(node.state.status.rawValue)\(node.state.approved ? "" : " · ikke godkjent") · \(node.title)", .dim)
                    }
                } else {
                    body = invalid(snapshot.report)
                }
            case .helse:
                body = health(snapshot, g, width: width)
            }
        } else {
            body = [TerminalLine("Laster \(g.ellipsis)", .dim)]
        }

        let fullHelp = g.ascii ? "j/k flytt · 1-3 visning · q avslutt" : "j/k ↑↓ flytt · 1-3 visning · q avslutt"
        let help = TextCell.width(fullHelp) <= width ? fullHelp : "j/k · 1-3 · q avslutt"
        let footer = state.status.map { TerminalLine($0.text, $0.isError ? .bad : .good) } ?? TerminalLine(help, .dim)
        let bottom = [rule] + (detail.map { [$0] } ?? []) + [footer]
        return (top, body, bottom)
    }

    /// Én linje når repo, status og faner får plass, ellers to (repo og status over fanene), så
    /// fanene aldri forsvinner ut av høyre kant.
    static func header(snapshot: RepoSnapshot?, loadError: String?, state: TerminalScreenState,
                       width: Int) -> [TerminalLine] {
        let status: String
        if loadError != nil { status = "feil" }
        else if let snapshot { status = snapshot.isHealthy ? "OK" : "\(snapshot.problems.count) funn" }
        else { status = "laster" }
        let left = "fate · \(state.repoName) · \(status)"
        let tabs = TerminalView.allCases
            .map { $0 == state.view ? "[\($0.rawValue) \($0.title)]" : "\($0.rawValue) \($0.title)" }
            .joined(separator: " ")
        let oneLine = "\(left)  \(tabs)"
        if TextCell.width(oneLine) <= width { return [TerminalLine(oneLine, .header)] }
        return [TerminalLine(left, .header), TerminalLine(tabs, .header)]
    }

    // MARK: Visningene

    private static func frontGroups(_ graph: PlanGraph) -> [(title: String, short: String, ids: [NodeID])] {
        let waiting = graph.eligible.filter { !graph.executable.contains($0) }
        return [("Executable – agenten kan arbeide", "Executable", graph.executable),
                ("Eligible – venter på deg", "Eligible", waiting)]
    }

    static func front(_ graph: PlanGraph, _ selected: NodeID?, _ g: TerminalGlyphs, width: Int) -> [TerminalLine] {
        var lines: [TerminalLine] = []
        for (title, short, ids) in frontGroups(graph) {
            if !lines.isEmpty { lines.append(TerminalLine("")) }
            lines.append(TerminalLine("\(width < narrowWidth ? short : title) (\(ids.count))", .header))
            if ids.isEmpty { lines.append(TerminalLine("  ingen", .dim)) }
            for id in ids {
                let node = graph.node(id)!
                lines.append(row(id, "\(g.status(node.state.status)) \(id) \(node.title)", selected, g))
                if id == selected { lines.append(actionHint(graph, id)) }
            }
        }
        return lines
    }

    /// Hasse-diagrammet nedenfra og opp: rang 0 (uten avhengigheter) står nederst, og hver node
    /// viser de direkte forgjengerne den hviler på. Executable er grønn og Eligible gul. Fra
    /// ``grafTitleWidth`` kolonner står tittelen i en egen kolonne etter forgjengerne.
    static func graf(_ graph: PlanGraph, _ selected: NodeID?, _ g: TerminalGlyphs, width: Int) -> [TerminalLine] {
        var below: [NodeID: [NodeID]] = [:]
        for edge in graph.hasseEdges { below[edge.to, default: []].append(edge.from) }
        let layout = HasseLayout(graph)
        let executable = Set(graph.executable)
        let eligible = Set(graph.eligible)

        func text(_ id: NodeID) -> String {
            let preds = below[id, default: []].sorted().map(\.rawValue)
            let rest = preds.isEmpty ? "" : "  \(g.up) " + preds.joined(separator: " ")
            return "\(g.status(graph.node(id)!.state.status)) \(id)\(rest)"
        }
        let showTitle = width >= grafTitleWidth
        let column = graph.order.map { TextCell.width(text($0)) }.max() ?? 0

        var lines: [TerminalLine] = []
        for (rank, ids) in layout.ranks.enumerated().reversed() {
            lines.append(TerminalLine("\(g.rule)\(g.rule) rang \(rank)", .dim))
            for id in ids {
                var t = text(id)
                if showTitle {
                    t += String(repeating: " ", count: column - TextCell.width(t)) + "  \(graph.node(id)!.title)"
                }
                let style: TerminalLine.Style = executable.contains(id) ? .good : eligible.contains(id) ? .warn : .plain
                lines.append(row(id, t, selected, g, style: style))
                if id == selected { lines.append(actionHint(graph, id)) }
            }
        }
        return lines
    }

    static func health(_ snapshot: RepoSnapshot, _ g: TerminalGlyphs, width: Int) -> [TerminalLine] {
        var lines: [TerminalLine] = []
        func label(_ e: Enforcement) -> String { width < tinyWidth ? e.shortLabel : e.label }
        switch snapshot.scan {
        case .failure(let error):
            lines.append(TerminalLine("Skanningen feilet: \(error.message)", .bad))
        case .success(let scan):
            lines.append(TerminalLine("Kontroll-lag", .header))
            for layer in scan.layers {
                let style: TerminalLine.Style = !layer.findings.isEmpty ? .bad : style(for: layer.enforcement)
                lines.append(TerminalLine(spread("  \(layer.layer.rawValue) \(layer.layer.name)", label(layer.enforcement), width), style))
            }
            lines.append(TerminalLine(""))
            lines.append(TerminalLine("Porter", .header))
            for harness in scan.harnesses {
                let style: TerminalLine.Style = !harness.findings.isEmpty ? .bad : harness.wired ? .good : .dim
                lines.append(TerminalLine(spread("  \(harness.harness.displayName)", harness.wired ? "koblet" : "ikke koblet", width), style))
            }
        }
        let problems = snapshot.problems
        lines.append(TerminalLine(""))
        lines.append(TerminalLine(problems.isEmpty ? "Ingen funn" : "Funn (\(problems.count))", problems.isEmpty ? .good : .header))
        lines += problems.map { TerminalLine("  \($0)", .bad) }
        return lines
    }

    /// Tastene som virker på den valgte noden nå: bare lovlige handlinger, og alltid `e`.
    static func actionHint(_ graph: PlanGraph, _ id: NodeID) -> TerminalLine {
        let legal = Set(graph.availableActions(for: id))
        let keys = TerminalCommand.actionKeys.filter { legal.contains($0.action) }.map { "\($0.key) \($0.action.label)" }
        // `node` er satt, så rullingen tar med hintet under den valgte linjen.
        return TerminalLine("    " + (keys + ["e rediger"]).joined(separator: " · "), .dim, node: id)
    }

    private static func invalid(_ report: CheckReport) -> [TerminalLine] {
        [TerminalLine("Planen har \(report.diagnostics.count) regelbrudd", .bad)]
            + report.diagnostics.map { TerminalLine("  \($0.rule.rawValue): \($0.message)", .bad) }
    }

    // MARK: Hjelpere

    private static func row(_ id: NodeID, _ text: String, _ selected: NodeID?, _ g: TerminalGlyphs,
                            style: TerminalLine.Style = .plain) -> TerminalLine {
        id == selected ? TerminalLine("\(g.pointer) \(text)", .selected, node: id) : TerminalLine("  \(text)", style, node: id)
    }

    private static func style(for enforcement: Enforcement) -> TerminalLine.Style {
        switch enforcement {
        case .hardPort: .good
        case .mykRegel: .warn
        case .mangler: .bad
        }
    }

    /// Venstre og høyre tekst med mellomrom imellom. Høyre ender én kolonne før kanten, så linjen
    /// har litt luft og aldri fyller hele bredden.
    static func spread(_ left: String, _ right: String, _ width: Int) -> String {
        let gap = width - 1 - TextCell.width(left) - TextCell.width(right)
        return gap >= 1 ? left + String(repeating: " ", count: gap) + right : "\(left) \(right)"
    }

    /// Ruller så den valgte linjen er synlig.
    private static func scrolled(_ body: [TerminalLine], to selected: NodeID?, height: Int) -> [TerminalLine] {
        guard body.count > height else { return body }
        let index = selected.flatMap { s in body.lastIndex { $0.node == s } } ?? 0
        let offset = min(max(0, index - height + 1), body.count - height)
        return Array(body[offset..<(offset + height)])
    }
}

/// Gjør et skjermbilde om til bytene terminalen får, i ett `write`.
///
/// Hver linje slettes med `ESC [2K` **før** teksten skrives. En linje som er nøyaktig like bred
/// som terminalen, etterlater markøren i siste kolonne med ventende linjeskift (VT100 «pending
/// wrap»). En sletting *etter* teksten (`ESC [K`) ville da slette siste tegn. Av samme grunn
/// kommer det ingen sletting etter siste linje: ``TerminalScreen/render(snapshot:loadError:state:width:height:)``
/// gir alltid nøyaktig én linje per terminalrad.
public enum TerminalFrame {
    public static func encode(_ lines: [TerminalLine]) -> String {
        "\u{1B}[H" + lines.map { "\u{1B}[2K" + sgr($0.style) + $0.text + "\u{1B}[0m" }.joined(separator: "\r\n")
    }

    static func sgr(_ style: TerminalLine.Style) -> String {
        switch style {
        case .plain: ""
        case .header: "\u{1B}[1m"
        case .dim: "\u{1B}[2m"
        case .selected: "\u{1B}[7m"
        case .good: "\u{1B}[32m"
        case .warn: "\u{1B}[33m"
        case .bad: "\u{1B}[31m"
        }
    }
}
