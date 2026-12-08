import Foundation
import Testing
@testable import FateCore

@Suite("fate tui: rene renderere og tasttolker")
struct TerminalScreenTests {
    /// X-1 (done) ← X-2 (active) ← X-3 (backlog, ikke godkjent) og X-4 fri. X-2 er Executable,
    /// og X-4 er Eligible og venter.
    func sample() throws -> PlanGraph {
        try graph([
            "1-a.md": planFile("X-1", status: "done", approved: true),
            "2-b.md": planFile("X-2", status: "active", approved: true, deps: ["X-1"]),
            "3-c.md": planFile("X-3", deps: ["X-2"]),
            "4-d.md": planFile("X-4"),
        ])
    }

    func texts(_ lines: [TerminalLine]) -> [String] { lines.map(\.text) }

    @Test func grafenTegnesNedenfraOgOpp() throws {
        let lines = TerminalScreen.graf(try sample(), nil, .unicode, width: 40)
        #expect(texts(lines) == [
            "── rang 2", "  ○ X-3  ↑ X-2",
            "── rang 1", "  ● X-2  ↑ X-1",
            "── rang 0", "  ✓ X-1", "  ○ X-4",
        ])
        // Executable (X-2) er grønn, Eligible som venter (X-4) gul, resten nøytral.
        let style = Dictionary(uniqueKeysWithValues: lines.compactMap { l in l.node.map { ($0, l.style) } })
        #expect(style == [NodeID("X-2")!: .good, NodeID("X-4")!: .warn, NodeID("X-3")!: .plain, NodeID("X-1")!: .plain])
    }

    /// Fra 48 kolonner står tittelen i en felles kolonne etter forgjengerne.
    @Test func bredGrafViserTittel() throws {
        let g = try graph([
            "1-a.md": planFile("X-1", status: "done", approved: true),
            "2-b.md": planFile("X-2", deps: ["X-1"]),
        ])
        #expect(texts(TerminalScreen.graf(g, nil, .unicode, width: 47)).contains("  ○ X-2  ↑ X-1"))
        let wide = texts(TerminalScreen.graf(g, nil, .unicode, width: 48))
        #expect(wide.contains("  ○ X-2  ↑ X-1  X-2"))
        #expect(wide.contains("  ✓ X-1         X-1"))
    }

    @Test func asciiModusHarIngenUnicode() throws {
        let g = try sample()
        let graf = TerminalScreen.graf(g, NodeID("X-2"), .plain, width: 40)
        #expect(texts(graf).contains("> * X-2  ^ X-1"))
        // Glyfene (status, peker, pil og strek) er ASCII; bare overskriftene i fronten er norsk tekst.
        // Hintraden under valgt node (dempet) er tekst med `·` som tastehjelpen, ikke glyfer.
        let rows = (graf + TerminalScreen.front(g, nil, .plain, width: 60)).filter { $0.node != nil && $0.style != .dim }
        #expect(rows.allSatisfy { $0.text.unicodeScalars.allSatisfy(\.isASCII) })
    }

    @Test func frontenSkillerExecutableOgEligible() throws {
        let lines = TerminalScreen.front(try sample(), NodeID("X-4"), .unicode, width: 60)
        #expect(texts(lines) == [
            "Executable – agenten kan arbeide (1)", "  ● X-2 X-2",
            "",
            "Eligible – venter på deg (1)", "▸ ○ X-4 X-4", "    a Godkjenn · e rediger",
        ])
        #expect(lines.filter { $0.style == .selected }.map(\.node) == [NodeID("X-4")])
        // Smal pane: korte overskrifter.
        let narrow = texts(TerminalScreen.front(try sample(), nil, .unicode, width: 43))
        #expect(narrow.contains("Executable (1)") && narrow.contains("Eligible (1)"))
    }

    @Test func valgFølgerSkjermrekkefølgenOgStopperIEndene() throws {
        let g = try sample()
        #expect(TerminalScreen.selectable(.front, in: g) == ids(["X-2", "X-4"]))
        #expect(TerminalScreen.selectable(.graf, in: g) == ids(["X-3", "X-2", "X-1", "X-4"]))
        #expect(TerminalScreen.selectable(.helse, in: g) == [])
        let list = TerminalScreen.selectable(.graf, in: g)
        #expect(TerminalScreen.move(NodeID("X-4"), by: 1, in: list) == NodeID("X-4"))
        #expect(TerminalScreen.move(NodeID("X-3"), by: -1, in: list) == NodeID("X-3"))
        #expect(TerminalScreen.move(nil, by: 1, in: list) == NodeID("X-3"))
        #expect(TerminalScreen.normalize(NodeID("X-1"), in: TerminalScreen.selectable(.front, in: g)) == NodeID("X-2"))
    }

    @Test func avkortingMarkeres() {
        #expect(TextCell.truncate("Rex-pane TUI", to: 8) == "Rex-pan…")
        #expect(TextCell.truncate("Rex-pane TUI", to: 8, ascii: true) == "Rex-pan~")
        #expect(TextCell.truncate("kort", to: 8) == "kort")
        #expect(TextCell.truncate("x", to: 0) == "")
    }

    /// Hele skjermen for dette repoet i en smal pane: nøyaktig én linje per rad, ingen linje
    /// bredere enn panen, fanene alltid hele, bunnlinjen festet nederst, og den valgte noden synlig
    /// også når listen må rulles.
    @Test(arguments: [TerminalView.front, .graf, .helse])
    func skjermenPasserISmalPane(_ view: TerminalView) throws {
        let snapshot = try RepoSnapshot.load(root: repoRoot).get()
        let g = try #require(snapshot.graph)
        let last = TerminalScreen.selectable(view, in: g).last
        let state = TerminalScreenState(view: view, selected: last, repoName: "fate-of-man")
        let lines = TerminalScreen.render(snapshot: snapshot, loadError: nil, state: state, width: 40, height: 12)
        #expect(lines.count == 12)
        #expect(lines.allSatisfy { TextCell.width($0.text) <= 40 })
        // Topplinjen er brutt i to: repo og status, så fanene, så skillelinjen.
        #expect(lines[0].text.hasPrefix("fate · fate-of-man · "))
        #expect(lines[1].text.contains("[\(view.rawValue) \(view.title)]") && lines[1].text.hasSuffix("3 Helse]") || lines[1].text.hasSuffix("3 Helse"))
        #expect(lines[2].text == String(repeating: "─", count: 40))
        #expect(lines[11].text.hasPrefix("j/k"))
        #expect(lines.filter { $0.text == String(repeating: "─", count: 40) }.count == 2)
        if let last { #expect(lines.contains { $0.node == last && $0.style == .selected }) }
    }

    @Test func toppOgBunnStårFastIHøyPane() throws {
        let snapshot = try RepoSnapshot.load(root: repoRoot).get()
        let state = TerminalScreenState(view: .front, repoName: "r")
        let lines = TerminalScreen.render(snapshot: snapshot, loadError: nil, state: state, width: 100, height: 60)
        #expect(lines.count == 60)
        #expect(lines[0].text.contains("[1 Front] 2 Graf 3 Helse"))
        #expect(lines[1].text.allSatisfy { $0 == "─" })
        #expect(lines[59].text.hasPrefix("j/k"))
        #expect(lines[57].text.allSatisfy { $0 == "─" })
        #expect(lines[56].text.isEmpty) // utfylling mellom kroppen og bunnlinjen
    }

    @Test func helseHarPeneNavnOgLuftTilHøyre() throws {
        let snapshot = try RepoSnapshot.load(root: repoRoot).get()
        let wide = texts(TerminalScreen.health(snapshot, .unicode, width: 40))
        for name in ["Claude Code", "agy", "Copilot", "Git-gulv"] {
            #expect(wide.contains { $0.hasPrefix("  \(name) ") })
        }
        // Høyre kolonne ender én kolonne før kanten.
        let layers = wide.filter { $0.hasPrefix("  L") }
        #expect(layers.count == 5 && layers.allSatisfy { TextCell.width($0) == 39 })
        #expect(wide.contains(""))
        let tiny = texts(TerminalScreen.health(snapshot, .unicode, width: 27)).filter { $0.hasPrefix("  L") }
        #expect(tiny.allSatisfy { $0.hasSuffix(" Hard") || $0.hasSuffix(" Myk") || $0.hasSuffix(" Mangler") })
        #expect(TerminalScreen.spread("ab", "cd", 10) == "ab     cd")
        let state = TerminalScreenState(view: .helse, repoName: "r")
        let bottom = TerminalScreen.render(snapshot: snapshot, loadError: nil, state: state, width: 26, height: 18).last
        #expect(bottom?.text == "j/k · 1-3 · q avslutt")
    }

    /// VT100 «pending wrap»: etter et tegn i siste kolonne står markøren fortsatt der. Et `ESC [K`
    /// etter teksten ville slette det tegnet; ``TerminalFrame`` sletter derfor linjen før teksten.
    @Test func linjerMedFullBreddeBeholderSisteTegn() throws {
        let snapshot = try RepoSnapshot.load(root: repoRoot).get()
        for view in TerminalView.allCases {
            for width in [24, 27, 40, 47, 48, 80] {
                let state = TerminalScreenState(view: view, repoName: "fate-of-man")
                let lines = TerminalScreen.render(snapshot: snapshot, loadError: nil, state: state, width: width, height: 20)
                var vt = VT100(width: width, height: 20)
                // Gammelt innhold på skjermen skal også bort.
                vt.feed(String(repeating: String(repeating: "#", count: width), count: 20))
                vt.feed(TerminalFrame.encode(lines))
                #expect(vt.rows == lines.map { $0.text.padding(toLength: width, withPad: " ", startingAt: 0) },
                        "visning \(view), bredde \(width)")
            }
        }
        // Gammel koding (sletting etter teksten) ville spist siste tegn: emulatoren fanger det.
        var vt = VT100(width: 4, height: 1)
        vt.feed("\u{1B}[HHard\u{1B}[K")
        #expect(vt.rows == ["Har "])
    }

    @Test func lastefeilVises() {
        let state = TerminalScreenState(repoName: "r")
        let lines = TerminalScreen.render(snapshot: nil, loadError: "plan: finnes ikke", state: state, width: 40, height: 10)
        #expect(lines.contains { $0.text == "plan: finnes ikke" && $0.style == .bad })
    }

    @Test func tastaturkart() {
        func cmd(_ k: TerminalKey) -> TerminalCommand? { TerminalCommand.command(for: k) }
        #expect(cmd(.char("q")) == .quit && cmd(.interrupt) == .quit)
        #expect(cmd(.char("j")) == .move(1) && cmd(.down) == .move(1))
        #expect(cmd(.char("k")) == .move(-1) && cmd(.up) == .move(-1))
        #expect(cmd(.char("2")) == .view(.graf) && cmd(.char("4")) == nil)
        #expect(cmd(.char("a")) == .act(.approve) && cmd(.char("p")) == .act(.pause) && cmd(.char("r")) == .act(.resume))
        #expect(cmd(.char("e")) == .edit)
        // Tilbakekalling og complete har bevisst ingen tast.
        #expect(cmd(.char("x")) == nil && cmd(.char("c")) == nil)
    }

    @Test func editorvalg() {
        #expect(EditorChoice.resolve(["VISUAL": "code -w", "EDITOR": "nano"]) == "code -w")
        #expect(EditorChoice.resolve(["VISUAL": "  ", "EDITOR": "nano"]) == "nano")
        #expect(EditorChoice.resolve(["EDITOR": ""]) == "vi")
        #expect(EditorChoice.resolve([:]) == "vi")
        // Stien er `$1`, aldri en del av skriptet, så mellomrom og `$` i stien er trygge.
        #expect(EditorChoice.shellArguments(editor: "code -w", file: "plan/a b$x.md")
                == ["/bin/sh", "-c", "code -w \"$1\"", "sh", "plan/a b$x.md"])
    }

    /// Hintet under valgt node viser bare lovlige handlinger: X-2 (active) kan pauses, X-4
    /// (backlog, ikke godkjent) kan godkjennes, og `e` virker alltid.
    @Test func handlingshintUnderValgtNode() throws {
        let g = try sample()
        let front = texts(TerminalScreen.front(g, NodeID("X-2"), .unicode, width: 60))
        #expect(front[1...2] == ["▸ ● X-2 X-2", "    p Pause · e rediger"])
        let graf = texts(TerminalScreen.graf(g, NodeID("X-4"), .unicode, width: 40))
        #expect(graf.suffix(2) == ["▸ ○ X-4", "    a Godkjenn · e rediger"])
    }

    @Test func statuslinjenErstatterTastehjelpen() throws {
        let snapshot = try RepoSnapshot.load(root: repoRoot).get()
        var state = TerminalScreenState(view: .helse, repoName: "r", status: TerminalStatus("Filen er endret", isError: true))
        #expect(TerminalScreen.render(snapshot: snapshot, loadError: nil, state: state, width: 40, height: 12).last
                == TerminalLine("Filen er endret", .bad))
        state.status = TerminalStatus("FOM-06: Pause", isError: false)
        #expect(TerminalScreen.render(snapshot: snapshot, loadError: nil, state: state, width: 40, height: 12).last?.style == .good)
    }

    /// Helse ruller med j/k og stopper i begge ender, så det som var under kanten blir synlig.
    @Test func helseRuller() throws {
        let repo = try TempRepo.healthy()
        let snapshot = try RepoSnapshot.load(root: repo.root).get()
        var state = TerminalScreenState(view: .helse, repoName: "r")
        func screen() -> [String] { texts(TerminalScreen.render(snapshot: snapshot, loadError: nil, state: state, width: 30, height: 10)) }
        func clamp(_ n: Int) -> Int { TerminalScreen.clampScroll(n, snapshot: snapshot, loadError: nil, state: state, width: 30, height: 10) }
        #expect(screen().contains("Kontroll-lag") && !screen().contains("Ingen funn"))
        let bottom = clamp(1000)
        #expect(bottom > 0 && clamp(-5) == 0)
        state.scroll = bottom
        #expect(screen().contains("Ingen funn") && !screen().contains("Kontroll-lag"))
        #expect(clamp(bottom + 1) == bottom)
        #expect(screen().count == 10)
    }

    @Test func taster() {
        #expect(TerminalKey.decode(Array("jk1q".utf8)) == [.char("j"), .char("k"), .char("1"), .char("q")])
        #expect(TerminalKey.decode([0x1B, 0x5B, 0x41, 0x1B, 0x5B, 0x42]) == [.up, .down])
        #expect(TerminalKey.decode([0x1B, 0x4F, 0x42]) == [.down])
        // Modifikator (`ESC [ 1 ; 5 A`) gir fortsatt pil opp, og ukjente sekvenser forkastes.
        #expect(TerminalKey.decode(Array("\u{1B}[1;5A".utf8)) == [.up])
        #expect(TerminalKey.decode(Array("\u{1B}[5~j".utf8)) == [.char("j")])
        #expect(TerminalKey.decode([0x03]) == [.interrupt])
        #expect(TerminalKey.decode([0x1B]) == [])
    }
}

/// Minimal VT100-emulator for testene: tegn, CR, LF, `ESC [H`, `ESC [2K`, `ESC [K`, `ESC [J` og SGR
/// (ignoreres), med «pending wrap» i siste kolonne som i ekte terminaler.
struct VT100 {
    let width: Int
    let height: Int
    private var grid: [[Character]]
    private var row = 0, col = 0
    private var pendingWrap = false

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        grid = Array(repeating: Array(repeating: " ", count: width), count: height)
    }

    var rows: [String] { grid.map { String($0) } }

    mutating func feed(_ text: String) {
        var it = Array(text)[...]
        while let c = it.popFirst() {
            switch c {
            case "\u{1B}":
                guard it.popFirst() == "[" else { continue }
                var params = ""
                while let p = it.popFirst() {
                    if p.isLetter || p == "~" { csi(params, p); break }
                    params.append(p)
                }
            case "\r":
                col = 0; pendingWrap = false
            case "\n":
                row = min(row + 1, height - 1); pendingWrap = false
            case "\r\n": // Swift slår CR LF sammen til én `Character`.
                col = 0; row = min(row + 1, height - 1); pendingWrap = false
            default:
                if pendingWrap { col = 0; row = min(row + 1, height - 1); pendingWrap = false }
                grid[row][col] = c
                if col == width - 1 { pendingWrap = true } else { col += 1 }
            }
        }
    }

    private mutating func csi(_ params: String, _ final: Character) {
        switch (params, final) {
        case ("", "H"): row = 0; col = 0; pendingWrap = false
        case ("2", "K"): grid[row] = Array(repeating: " ", count: width)
        case ("", "K"): for i in col..<width { grid[row][i] = " " }
        case ("", "J"):
            for i in col..<width { grid[row][i] = " " }
            for r in (row + 1)..<height { grid[r] = Array(repeating: " ", count: width) }
        default: break // SGR og annet påvirker ikke innholdet
        }
    }
}
