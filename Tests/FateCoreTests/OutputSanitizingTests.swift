import Foundation
import Testing
@testable import FateCore

/// FOM-19 Snitt 3 (R2, del 1): tekst fra plan-filer (og feilmeldinger) skal ikke kunne styre
/// terminalen eller bryte Mermaid-linjer. Kontrolltegn, linjeskift og bidi-overstyringer vises
/// som synlige erstatningstegn eller mellomrom.
@Suite("Utdata renser kontrolltegn fra plan-innhold")
struct OutputSanitizingTests {
    /// Tittel med ESC-sekvens, linjeskift, vognretur, BEL, linjeseparator og høyre-til-venstre-overstyring,
    /// skrevet som YAML-escapes slik at fila selv er ren tekst.
    static let hostileTitle = #"Ond\u001b[2J\u001b[31m tittel\nlinje2\r\u0007\u2028\u202eslutt"#

    static func planText(_ id: String, title: String) -> String {
        """
        ---
        id: \(id)
        title: "\(title)"
        level: tactical
        status: backlog
        approved: true
        depends_on: []
        tools: ["read"]
        ---

        # \(id)
        """
    }

    /// Tegn som ikke må nå terminalen eller Mermaid-utdata.
    static func isUnsafe(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator: return true
        default: return (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
        }
    }

    static func unsafeScalars(_ text: String) -> [String] {
        text.unicodeScalars.filter(isUnsafe).map { String(format: "U+%04X", $0.value) }
    }

    @Test func tuiViserIngenKontrolltegnFraTittelFeilOgStatus() throws {
        let repo = try TempRepo()
        try repo.write("plan/01-a.md", Self.planText("A-1", title: Self.hostileTitle))
        let snapshot = try RepoSnapshot.load(root: repo.root).get()
        let id = try #require(NodeID("A-1"))
        #expect(snapshot.graph?.node(id)?.title.rawValue.contains("\u{1B}") == true)

        for view in [TerminalView.front, .graf] {
            var state = TerminalScreenState(view: view, repoName: "r\u{1B}]0;tittel\u{07}")
            state.selected = id
            state.status = TerminalStatus("feil\u{1B}[2J\nlinje", isError: true)
            let lines = TerminalScreen.render(snapshot: snapshot, loadError: nil, state: state, width: 120, height: 20)
            #expect(lines.count == 20)
            for line in lines {
                #expect(Self.unsafeScalars(line.text).isEmpty, "\(view): \(line.text.debugDescription)")
            }
        }

        let state = TerminalScreenState(view: .front, repoName: "r")
        let failed = TerminalScreen.render(snapshot: nil, loadError: "plan/01-a.md\u{1B}[2J: feil\nlinje", state: state,
                                           width: 120, height: 10)
        for line in failed {
            #expect(Self.unsafeScalars(line.text).isEmpty, "\(line.text.debugDescription)")
        }
    }

    @Test func mermaidHolderHverNodePaEnLinje() throws {
        let catalog = PlanCatalog(entries: [
            PlanCatalog.Entry(path: "plan/01-a.md", node: try #require(NodeValidator.validate(
                text: Self.planText("A-1", title: Self.hostileTitle), file: "plan/01-a.md").node)),
        ])
        let out = Mermaid.render(try PlanGraph(catalog))
        let lines = out.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        // graph BT, én nodelinje, én klasselinje og fire classDef.
        #expect(lines.count == 7, "\(out.debugDescription)")
        #expect(lines[1].hasPrefix("  A_1[\"A-1 · Ond"))
        #expect(lines[1].hasSuffix("slutt\"]"))
        for line in lines {
            #expect(Self.unsafeScalars(line).isEmpty, "\(line.debugDescription)")
        }
    }
}
