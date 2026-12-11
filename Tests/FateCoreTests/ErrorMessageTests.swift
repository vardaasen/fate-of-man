import Testing
@testable import FateCore

/// FOM-19 Snitt 4 (D6): `ScanError` og `TransitionError` har en `message` til mennesket, og flatene
/// viser den i stedet for enum-navnet.
@Suite("Feilmeldinger: ScanError og TransitionError")
struct ErrorMessageTests {
    static let transitionErrors: [TransitionError] = [
        .doneIsTerminal, .actorNotAllowed(.agent), .actorNotAllowed(.human), .invalidSource(.backlog),
        .witnessMismatch(expected: NodeID("A-1")!, got: NodeID("A-2")!), .notApproved, .alreadyApproved,
    ]

    @Test func overgangsfeilHarMeldingUtenEnumNavn() {
        for error in Self.transitionErrors {
            #expect(!error.message.isEmpty)
            #expect(!error.message.contains(String(describing: error)), "\(error)")
            #expect(PlanWriteError.transition(error).userMessage == "Overgangen er ikke tillatt: \(error.message)")
        }
        #expect(TransitionError.invalidSource(.paused).message.contains("`paused`"))
    }

    @Test func agentKanIkkeGodkjenneMeldingenSierHvorfor() throws {
        let node = try #require(NodeValidator.validate(text: planFile("A-1")).node)
        do throws(TransitionError) {
            _ = try node.applying(.approve, by: .agent)
            Issue.record("agenten fikk godkjenne")
        } catch {
            #expect(error.message == "bare mennesket kan gjøre denne overgangen")
        }
    }

    @Test func skannefeilHarMeldingen() {
        #expect(ScanError.notADirectory("x").message == "`x` er ikke en katalog")
        #expect(ScanError.unknownProfile("p", available: ["a", "b"]).message == "ukjent profil `p`; finnes: a, b")
        #expect(ScanError.noPool(profile: "p").message == "--profile p krever en pool (--pool eller FATE_POOL)")
    }

    @Test func helseITuiViserMeldingenVedSkannefeil() throws {
        let repo = try TempRepo.healthy()
        let loaded = try RepoSnapshot.load(root: repo.root).get()
        let snapshot = RepoSnapshot(planDir: loaded.planDir, report: loaded.report,
                                    scan: .failure(.notADirectory("borte")), fingerprints: loaded.fingerprints)
        let state = TerminalScreenState(view: .helse, repoName: "r")
        let lines = TerminalScreen.render(snapshot: snapshot, loadError: nil, state: state, width: 80, height: 30).map(\.text)
        #expect(lines.contains("Skanningen feilet: `borte` er ikke en katalog"))
    }
}
