import Foundation
import Testing
@testable import FateCore

/// En temp-kopi av `valid/graph-diamond/`. DIA-1 er done, DIA-2 active, DIA-3 backlog uten
/// godkjenning, og DIA-4 backlog med godkjenning (ikke Eligible).
private struct Diamond {
    let dir: URL
    var planDir: String { dir.path(percentEncoded: false) }

    init() throws {
        dir = FileManager.default.temporaryDirectory.appending(path: "fate-writer-\(UUID().uuidString)")
        try FileManager.default.copyItem(at: examplesDir.appending(path: "valid/graph-diamond"), to: dir)
        try FileManager.default.removeItem(at: dir.appending(path: "expected.json"))
    }

    func url(_ name: String) -> URL { dir.appending(path: name) }
    func text(_ name: String) -> String { readText(url(name)) }
    func fingerprint(_ name: String) -> FileFingerprint { FileFingerprint(text: text(name)) }
    func set(_ name: String, _ text: String) throws { try text.write(to: url(name), atomically: true, encoding: .utf8) }

    func apply(_ action: HumanAction, _ id: String, _ name: String) throws(PlanWriteError) -> PlanWriteResult {
        try PlanWriter.apply(action, to: NodeID(id)!, planDir: planDir, expecting: fingerprint(name))
    }

    func graph() throws -> PlanGraph {
        try #require(try PlanChecker.check(at: planDir).graph)
    }

    /// Linjene som er endret (samme antall linjer før og etter).
    static func changedLines(_ a: String, _ b: String) -> [String] {
        let (x, y) = (a.components(separatedBy: "\n"), b.components(separatedBy: "\n"))
        #expect(x.count == y.count)
        return zip(x, y).filter { $0 != $1 }.map(\.1)
    }
}

@Suite("FrontmatterPatch: bare status og approved endres")
struct FrontmatterPatchTests {
    @Test func beholderKommentarerAnførselstegnOgBrødtekst() throws {
        let before = """
        ---
        # kommentar øverst
        id: X-1
        title: "X"
        level: tactical
        status: "backlog"   # står i kø
        approved: false # venter på mennesket
        depends_on: []
        tools: ["read"]
        ---

        status: backlog
        approved: false

        """
        let after = try FrontmatterPatch.patch(before, status: .paused, approved: true)
        #expect(Diamond.changedLines(before, after) == [
            "status: \"paused\"   # står i kø",
            "approved: true # venter på mennesket",
        ])
        #expect(NodeValidator.validate(text: after).node?.state == .paused(.approved))
    }

    @Test func beholderCRLFOgBOM() throws {
        let before = "\u{FEFF}---\r\nid: X-1\r\ntitle: \"X\"\r\nlevel: tactical\r\nstatus: active\r\napproved: true\r\ndepends_on: []\r\ntools: [\"read\"]\r\n---\r\nTekst\r\n"
        let after = try FrontmatterPatch.patch(before, status: .paused, approved: false)
        #expect(after == before
            .replacingOccurrences(of: "status: active\r\n", with: "status: paused\r\n")
            .replacingOccurrences(of: "approved: true\r\n", with: "approved: false\r\n"))
    }

    @Test func uendretNårVerdieneErLike() throws {
        let text = planFile("X-1", status: "backlog", approved: false)
        #expect(try FrontmatterPatch.patch(text, status: .backlog, approved: false) == text)
    }

    @Test(arguments: [
        "id: X-1\n",                                        // ingen frontmatter
        "---\nid: X-1\nstatus: backlog\n",                   // ikke avsluttet
        "---\nid: X-1\napproved: false\n---\n",              // mangler status
        "---\nstatus: backlog\napproved: false\napproved: true\n---\n", // to ganger
        "---\nstatus:\napproved: false\n---\n",              // tom verdi
    ])
    func feilerLukket(_ text: String) {
        #expect(throws: FrontmatterPatch.Failure.self) {
            try FrontmatterPatch.patch(text, status: .paused, approved: true)
        }
    }
}

@Suite("HumanAction: lovlige knapper per node")
struct HumanActionTests {
    @Test func tilgjengeligeHandlinger() throws {
        let graph = try Diamond().graph()
        #expect(graph.availableActions(for: NodeID("DIA-1")!) == [])            // done
        #expect(graph.availableActions(for: NodeID("DIA-2")!) == [.pause, .revoke]) // active
        #expect(graph.availableActions(for: NodeID("DIA-3")!) == [.approve])    // backlog, ikke godkjent
        #expect(graph.availableActions(for: NodeID("DIA-4")!) == [.revoke])     // backlog, godkjent
        #expect(graph.availableActions(for: NodeID("DIA-9")!) == [])
    }
}

@Suite("PlanWriter: atomisk menneskeskriving")
struct PlanWriterTests {
    @Test func godkjennEndrerBareApproved() throws {
        let d = try Diamond()
        let before = d.text("3-c.md")
        let result = try d.apply(.approve, "DIA-3", "3-c.md")
        #expect(Diamond.changedLines(before, d.text("3-c.md")) == ["approved: true"])
        #expect(result.node.state == .backlog(.approved))
        #expect(result.fingerprint == d.fingerprint("3-c.md"))
        #expect(try d.graph().executable.contains(NodeID("DIA-3")!))
    }

    @Test func pauseBeholderGodkjenning() throws {
        let d = try Diamond()
        let before = d.text("2-b.md")
        try d.apply(.pause, "DIA-2", "2-b.md")
        #expect(Diamond.changedLines(before, d.text("2-b.md")) == ["status: paused"])
        let graph = try d.graph()
        #expect(graph.node(NodeID("DIA-2")!)?.state == .paused(.approved))
        #expect(graph.eligible.contains(NodeID("DIA-2")!) && !graph.executable.contains(NodeID("DIA-2")!))
    }

    @Test func gjenopptaEtterPause() throws {
        let d = try Diamond()
        try d.apply(.pause, "DIA-2", "2-b.md")
        try d.apply(.resume, "DIA-2", "2-b.md")
        #expect(try d.graph().node(NodeID("DIA-2")!)?.state == .active)
    }

    @Test func tilbakekallPåActiveSkriverBeggeFelteneSamtidig() throws {
        let d = try Diamond()
        let before = d.text("2-b.md")
        try d.apply(.revoke, "DIA-2", "2-b.md")
        #expect(Diamond.changedLines(before, d.text("2-b.md")) == ["status: paused", "approved: false"])
        #expect(try d.graph().node(NodeID("DIA-2")!)?.state == .paused(.unapproved))
    }

    @Test func ulovligOvergangRørerIkkeFilen() throws {
        let d = try Diamond()
        let before = d.text("1-a.md")
        #expect(throws: PlanWriteError.transition(.doneIsTerminal)) { try d.apply(.pause, "DIA-1", "1-a.md") }
        #expect(throws: PlanWriteError.transition(.alreadyApproved)) { try d.apply(.approve, "DIA-4", "4-d.md") }
        #expect(d.text("1-a.md") == before)
    }

    @Test func gjenopptaKreverEligible() throws {
        let d = try Diamond()
        // DIA-4 er ikke Eligible, så grafen gir ingen witness.
        #expect(throws: PlanWriteError.notEligible(NodeID("DIA-4")!)) { try d.apply(.resume, "DIA-4", "4-d.md") }
    }

    @Test func ukjentNode() throws {
        let d = try Diamond()
        #expect(throws: PlanWriteError.nodeMissing(NodeID("DIA-9")!)) {
            try PlanWriter.apply(.approve, to: NodeID("DIA-9")!, planDir: d.planDir, expecting: FileFingerprint(text: ""))
        }
    }

    @Test func utdatertAvtrykkAvvises() throws {
        let d = try Diamond()
        let stale = d.fingerprint("3-c.md")
        let edited = d.text("3-c.md") + "\nEndret av noen andre.\n"
        try d.set("3-c.md", edited)
        #expect(throws: PlanWriteError.stale(path: d.planDir + "/3-c.md")) {
            try PlanWriter.apply(.approve, to: NodeID("DIA-3")!, planDir: d.planDir, expecting: stale)
        }
        #expect(d.text("3-c.md") == edited)
    }

    @Test func ugyldigPlanAvvisesFørSkriving() throws {
        let d = try Diamond()
        // G4-brudd: DIA-4 kan ikke være paused før DIA-2 og DIA-3 er done.
        try d.set("4-d.md", d.text("4-d.md").replacingOccurrences(of: "status: backlog", with: "status: paused"))
        let before = d.text("3-c.md")
        do {
            try d.apply(.approve, "DIA-3", "3-c.md")
            Issue.record("forventet planInvalid")
        } catch {
            guard case .planInvalid(let diags) = error else { Issue.record("fikk \(error)"); return }
            #expect(diags.map(\.rule) == [.g4, .g4])
        }
        #expect(d.text("3-c.md") == before)
    }

    @Test func atomiskUtenRestfilerOgMedSammeRettigheter() throws {
        let d = try Diamond()
        let file = d.url("3-c.md").path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: file)
        try d.apply(.approve, "DIA-3", "3-c.md")
        let names = try FileManager.default.contentsOfDirectory(atPath: d.planDir).sorted()
        #expect(names == ["1-a.md", "2-b.md", "3-c.md", "4-d.md"])
        #expect(try FileManager.default.attributesOfItem(atPath: file)[.posixPermissions] as? Int == 0o640)
        #expect(try PlanChecker.check(at: d.planDir).ok)
    }

    @Test func skrivefeilRapporteres() throws {
        struct Failing: PlanFileWriter {
            func replace(_ path: String, with text: String) throws(PlanFileWriteFailure) {
                throw PlanFileWriteFailure(path: path, message: "disk full")
            }
        }
        let d = try Diamond()
        let before = d.text("3-c.md")
        #expect(throws: PlanWriteError.self) {
            try PlanWriter.apply(.approve, to: NodeID("DIA-3")!, planDir: d.planDir,
                                 expecting: d.fingerprint("3-c.md"), writer: Failing())
        }
        #expect(d.text("3-c.md") == before)
    }
}
