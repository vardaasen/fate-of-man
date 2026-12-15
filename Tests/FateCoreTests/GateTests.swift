import Testing
@testable import FateCore

@Suite("Grensekontroll (GateEngine)")
struct GateTests {
    static let baseOID = CommitOID(String(repeating: "1", count: 40))!
    static let c1OID = CommitOID(String(repeating: "2", count: 40))!
    static let headOID = CommitOID(String(repeating: "3", count: 40))!
    static let mainOID = CommitOID(String(repeating: "4", count: 40))!

    static func planFile(
        id: String,
        title: String = "Testnode",
        level: String = "tactical",
        status: String = "backlog",
        approved: Bool = false,
        dependsOn: [String] = [],
        body: String = "Innhold.\n"
    ) -> String {
        let deps = dependsOn.map { "\"\($0)\"" }.joined(separator: ", ")
        return """
        ---
        id: \(id)
        title: "\(title)"
        level: \(level)
        status: \(status)
        approved: \(approved ? "true" : "false")
        depends_on: [\(deps)]
        tools: ["read", "edit"]
        ---

        # \(id)

        \(body)
        """
    }

    static func fakeMachinePath() -> String {
        "/" + "Us" + "ers/alice/hemlig.txt"
    }

    // MARK: - CommitOID

    @Test func commitOIDValideringOgAvvisningAvRefNavn() {
        let sha1 = "0123456789abcdef0123456789abcdef01234567"
        let sha256 = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

        #expect(CommitOID(sha1)?.rawValue == sha1)
        #expect(CommitOID(sha1)?.short == "0123456")
        #expect(CommitOID(sha256)?.rawValue == sha256)

        // Ref-navn og forkortede hasher skal avvises.
        #expect(CommitOID("feat/x") == nil)
        #expect(CommitOID("main") == nil)
        #expect(CommitOID("HEAD") == nil)
        #expect(CommitOID("refs/heads/master") == nil)
        #expect(CommitOID("945eb99") == nil)
        #expect(CommitOID("") == nil)
        #expect(CommitOID(String(repeating: "a", count: 39)) == nil)
        #expect(CommitOID(String(repeating: "a", count: 41)) == nil)
        #expect(CommitOID(String(repeating: "g", count: 40)) == nil)
        #expect(CommitOID(String(repeating: "A", count: 40)) == nil)
    }

    // MARK: - Lovlige endringer

    @Test func lovligKodeendringMedFellesExecutableBestar() {
        let plan = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let change = FileChange(path: "Sources/App.swift", kind: .added(.text("let x = 1\n")))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: plan,
            headPlan: plan,
            mainPlan: plan,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(report.passed)
        #expect(report.violations.isEmpty)
        #expect(report.witness?.baseOID == Self.baseOID)
        #expect(report.witness?.headOID == Self.headOID)
        #expect(report.witness?.mainOID == Self.baseOID)
    }

    @Test func nyNodeMedApprovedFalseTillatesUtenExecutable() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: false),
        ])
        let newText = Self.planFile(id: "T-2", status: "backlog", approved: false)
        let head = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: false),
            "plan/02-b.md": newText,
        ])
        let change = FileChange(path: "plan/02-b.md", kind: .added(.text(newText)))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(report.passed)
    }

    @Test func backlogTilActivePaExecutableNodeTillates() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: true),
        ])
        let activeText = Self.planFile(id: "T-1", status: "active", approved: true)
        let head = PlanSnapshot(files: ["plan/01-a.md": activeText])
        let change = FileChange(path: "plan/01-a.md", kind: .modified(.text(activeText)))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(report.passed)
    }

    @Test func binaerKodefilHoppesOverForMaskinstier() {
        let plan = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let change = FileChange(path: "Assets/icon.png", kind: .added(.binary))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: plan,
            headPlan: plan,
            mainPlan: plan,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(report.passed)
    }

    // MARK: - protect-approved og sletting

    @Test func endringAvApprovedAvvises() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: false),
        ])
        let approvedText = Self.planFile(id: "T-1", status: "backlog", approved: true)
        let head = PlanSnapshot(files: ["plan/01-a.md": approvedText])
        let change = FileChange(path: "plan/01-a.md", kind: .modified(.text(approvedText)))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.witness == nil)
        #expect(report.violations.contains { $0.rule == .protectApproved && $0.path == "plan/01-a.md" })
    }

    @Test func nyNodeMedApprovedTrueAvvises() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let newText = Self.planFile(id: "T-2", status: "backlog", approved: true)
        let head = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": newText,
        ])
        let change = FileChange(path: "plan/02-b.md", kind: .added(.text(newText)))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .protectApproved && $0.path == "plan/02-b.md" })
    }

    @Test func slettetPlanfilAvvises() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "backlog", approved: false),
        ])
        let head = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let change = FileChange(path: "plan/02-b.md", kind: .deleted)
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .planDeleted && $0.path == "plan/02-b.md" })
    }

    @Test func binaerPlanfilFeilerLukket() {
        let plan = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let change = FileChange(path: "plan/01-a.md", kind: .modified(.binary))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: plan,
            headPlan: plan,
            mainPlan: plan,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .protectApproved && $0.path == "plan/01-a.md" })
    }

    // MARK: - done-vern og agent-overganger

    @Test func statusDoneFraAgentAvvises() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let doneText = Self.planFile(id: "T-1", status: "done", approved: true)
        let head = PlanSnapshot(files: ["plan/01-a.md": doneText])
        let change = FileChange(path: "plan/01-a.md", kind: .modified(.text(doneText)))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .protectDone && $0.path == "plan/01-a.md" })
    }

    @Test func backlogTilActivePaIkkeExecutableNodeAvvises() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "backlog", approved: true, dependsOn: ["T-1"]),
        ])
        let activeB = Self.planFile(id: "T-2", status: "active", approved: true, dependsOn: ["T-1"])
        let head = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": activeB,
        ])
        let change = FileChange(path: "plan/02-b.md", kind: .modified(.text(activeB)))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .illegalAgentTransition && $0.path == "plan/02-b.md" })
        #expect(report.violations.contains { $0.rule == .planInvalid })
    }

    @Test func activeTilPausedFraAgentAvvises() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let pausedText = Self.planFile(id: "T-1", status: "paused", approved: true)
        let head = PlanSnapshot(files: ["plan/01-a.md": pausedText])
        let change = FileChange(path: "plan/01-a.md", kind: .modified(.text(pausedText)))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .illegalAgentTransition && $0.path == "plan/01-a.md" })
    }

    // MARK: - Maskinstier og ugyldig plan

    @Test func maskinstiIKodeOgPlanfilAvvises() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let badPlan = Self.planFile(id: "T-1", status: "active", approved: true, body: "Se \(Self.fakeMachinePath())\n")
        let head = PlanSnapshot(files: ["plan/01-a.md": badPlan])
        let changes = [
            FileChange(path: "Sources/A.swift", kind: .added(.text("let p = \"\(Self.fakeMachinePath())\"\n"))),
            FileChange(path: "plan/01-a.md", kind: .modified(.text(badPlan))),
        ]
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: changes,
            commits: [CommitDiff(oid: Self.headOID, changes: changes)]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .noMachinePaths && $0.path == "Sources/A.swift" })
        #expect(report.violations.contains { $0.rule == .noMachinePaths && $0.path == "plan/01-a.md" })
    }

    @Test func ugyldigPlanVedHeadAvvises() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let brokenNode = Self.planFile(id: "T-2", status: "backlog", approved: false, dependsOn: ["T-999"])
        let head = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": brokenNode,
        ])
        let change = FileChange(path: "plan/02-b.md", kind: .added(.text(brokenNode)))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .planInvalid && $0.path == "plan/02-b.md" })
    }

    // MARK: - Per-commit-kontroll (mellomliggende commits)

    @Test func mellomliggendeCommitMedMaskinstiSomFjernesAvvises() {
        let plan = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let dirtyChange = FileChange(path: "Sources/A.swift", kind: .added(.text("let p = \"\(Self.fakeMachinePath())\"\n")))
        let cleanChange = FileChange(path: "Sources/A.swift", kind: .modified(.text("let p = \"~/prosjekt\"\n")))
        let netChange = FileChange(path: "Sources/A.swift", kind: .added(.text("let p = \"~/prosjekt\"\n")))

        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: plan,
            headPlan: plan,
            mainPlan: plan,
            changes: [netChange],
            commits: [
                CommitDiff(oid: Self.c1OID, changes: [dirtyChange]),
                CommitDiff(oid: Self.headOID, changes: [cleanChange]),
            ]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.count == 1)
        #expect(report.violations[0].rule == .noMachinePaths)
        #expect(report.violations[0].path == "Sources/A.swift")
        #expect(report.violations[0].commit == Self.c1OID)
    }

    @Test func mellomliggendeCommitMedApprovedTrueSomTilbakestillesAvvises() {
        let baseText = Self.planFile(id: "T-1", status: "backlog", approved: false)
        let approvedText = Self.planFile(id: "T-1", status: "backlog", approved: true)
        let revertedText = Self.planFile(id: "T-1", status: "backlog", approved: false, body: "Notat.\n")

        let base = PlanSnapshot(files: ["plan/01-a.md": baseText])
        let head = PlanSnapshot(files: ["plan/01-a.md": revertedText])

        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [FileChange(path: "plan/01-a.md", kind: .modified(.text(revertedText)))],
            commits: [
                CommitDiff(oid: Self.c1OID, changes: [FileChange(path: "plan/01-a.md", kind: .modified(.text(approvedText)))]),
                CommitDiff(oid: Self.headOID, changes: [FileChange(path: "plan/01-a.md", kind: .modified(.text(revertedText)))]),
            ]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.count == 1)
        #expect(report.violations[0].rule == .protectApproved)
        #expect(report.violations[0].path == "plan/01-a.md")
        #expect(report.violations[0].commit == Self.c1OID)
    }

    @Test func mellomliggendeCommitMedStatusDoneSomSettesTilbakeTilActiveAvvises() {
        let baseText = Self.planFile(id: "T-1", status: "active", approved: true)
        let doneText = Self.planFile(id: "T-1", status: "done", approved: true)
        let revertedText = Self.planFile(id: "T-1", status: "active", approved: true, body: "Notat.\n")

        let base = PlanSnapshot(files: ["plan/01-a.md": baseText])
        let head = PlanSnapshot(files: ["plan/01-a.md": revertedText])

        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [FileChange(path: "plan/01-a.md", kind: .modified(.text(revertedText)))],
            commits: [
                CommitDiff(oid: Self.c1OID, changes: [FileChange(path: "plan/01-a.md", kind: .modified(.text(doneText)))]),
                CommitDiff(oid: Self.headOID, changes: [FileChange(path: "plan/01-a.md", kind: .modified(.text(revertedText)))]),
            ]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.count == 1)
        #expect(report.violations[0].rule == .protectDone)
        #expect(report.violations[0].path == "plan/01-a.md")
        #expect(report.violations[0].commit == Self.c1OID)
    }

    @Test func mellomliggendeCommitNyNodeMedApprovedTrueSomEndresTilFalseAvvises() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let badNew = Self.planFile(id: "T-2", status: "backlog", approved: true)
        let fixedNew = Self.planFile(id: "T-2", status: "backlog", approved: false)
        let head = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": fixedNew,
        ])

        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [FileChange(path: "plan/02-b.md", kind: .added(.text(fixedNew)))],
            commits: [
                CommitDiff(oid: Self.c1OID, changes: [FileChange(path: "plan/02-b.md", kind: .added(.text(badNew)))]),
                CommitDiff(oid: Self.headOID, changes: [FileChange(path: "plan/02-b.md", kind: .modified(.text(fixedNew)))]),
            ]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .protectApproved && $0.commit == Self.c1OID })
    }

    // MARK: - Hovedgrenen har gått videre (snittet base ∩ main)

    @Test func hovedgrenMedNyGodkjenningBestarNarOpprinneligFortsattErExecutable() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "backlog", approved: false),
        ])
        let main = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "backlog", approved: true),
        ])
        let change = FileChange(path: "Sources/A.swift", kind: .added(.text("let a = 1\n")))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.mainOID,
            basePlan: base,
            headPlan: base,
            mainPlan: main,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(report.passed)
    }

    @Test func hovedgrenMedNyDoneBestarNarOpprinneligFortsattErExecutable() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-c.md": Self.planFile(id: "T-2", status: "active", approved: true),
            "plan/03-d.md": Self.planFile(id: "T-3", status: "backlog", approved: true, dependsOn: ["T-2"]),
        ])
        let main = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-c.md": Self.planFile(id: "T-2", status: "done", approved: true),
            "plan/03-d.md": Self.planFile(id: "T-3", status: "backlog", approved: true, dependsOn: ["T-2"]),
        ])
        let change = FileChange(path: "Sources/A.swift", kind: .added(.text("let a = 1\n")))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.mainOID,
            basePlan: base,
            headPlan: base,
            mainPlan: main,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(report.passed)
    }

    @Test func hovedgrenMedTilbakekaltGodkjenningAvvisesSelvOmAnnenNodeBleGodkjent() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "backlog", approved: false),
        ])
        // Mennesket trakk tilbake T-1 og godkjente T-2: snittet base.executable ∩ main.executable er tomt.
        let main = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "paused", approved: false),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "backlog", approved: true),
        ])
        let change = FileChange(path: "Sources/A.swift", kind: .added(.text("let a = 1\n")))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.mainOID,
            basePlan: base,
            headPlan: base,
            mainPlan: main,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .executableNode })
    }

    @Test func backlogTilActiveAvvisesNarGodkjenningErTilbakekaltPaHovedgrenen() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: true),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "active", approved: true),
        ])
        let activeA = Self.planFile(id: "T-1", status: "active", approved: true)
        let head = PlanSnapshot(files: [
            "plan/01-a.md": activeA,
            "plan/02-b.md": Self.planFile(id: "T-2", status: "active", approved: true),
        ])
        // T-2 er fortsatt Executable på main, men T-1 ble tilbakekalt.
        let main = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: false),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "active", approved: true),
        ])
        let change = FileChange(path: "plan/01-a.md", kind: .modified(.text(activeA)))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.mainOID,
            basePlan: base,
            headPlan: head,
            mainPlan: main,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.contains { $0.rule == .illegalAgentTransition && $0.path == "plan/01-a.md" })
    }

    @Test func samlerAlleBruddISammeRapport() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "backlog", approved: false),
        ])
        let doneA = Self.planFile(id: "T-1", status: "done", approved: true)
        let head = PlanSnapshot(files: ["plan/01-a.md": doneA])
        let changes = [
            FileChange(path: "Sources/A.swift", kind: .added(.text("let p = \"\(Self.fakeMachinePath())\"\n"))),
            FileChange(path: "plan/01-a.md", kind: .modified(.text(doneA))),
            FileChange(path: "plan/02-b.md", kind: .deleted),
        ]
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: changes,
            commits: [CommitDiff(oid: Self.headOID, changes: changes)]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        let rules = Set(report.violations.map(\.rule))
        #expect(rules.contains(.noMachinePaths))
        #expect(rules.contains(.protectDone))
        #expect(rules.contains(.planDeleted))
    }

    @Test func mergeCommitPaAgentgrenAvvisesMedLinearHistory() {
        let plan = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let change = FileChange(path: "Sources/A.swift", kind: .added(.text("let a = 1\n")))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.mainOID,
            basePlan: plan,
            headPlan: plan,
            mainPlan: plan,
            changes: [change],
            commits: [
                CommitDiff(oid: Self.c1OID, parentCount: 1, changes: [change]),
                CommitDiff(oid: Self.headOID, parentCount: 2, changes: []),
            ]
        )

        let report = GateEngine.evaluate(input)
        #expect(!report.passed)
        #expect(report.violations.count == 1)
        #expect(report.violations[0].rule == .linearHistory)
        #expect(report.violations[0].commit == Self.headOID)
        #expect(report.violations[0].message == "agentgrenen må være lineær; rebase på hovedgrenen")
    }

    // MARK: - Et brudd i både en commit og nettodiffen meldes én gang (FOM-30 snitt 2)

    /// Bruddene som (regel, sti, commit), så testen ser den nøyaktige listen.
    static func found(_ report: GateReport) -> [String] {
        report.violations.map { "\($0.rule.id) \($0.path ?? "-") \($0.commit?.short ?? "nettodiff")" }
    }

    /// Én commit som er hele diffen: endringen finnes både i commiten og i nettodiffen.
    static func oneCommit(base: PlanSnapshot, head: PlanSnapshot, _ change: FileChange) -> GateInput {
        GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, changes: [change])]
        )
    }

    @Test func maskinstiIBådeCommitOgNettodiffMeldesÉnGang() {
        let plan = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let change = FileChange(path: "Sources/A.swift", kind: .added(.text("let p = \"\(Self.fakeMachinePath())\"\n")))
        let report = GateEngine.evaluate(Self.oneCommit(base: plan, head: plan, change))
        #expect(Self.found(report) == ["no-machine-paths Sources/A.swift \(Self.headOID.short)"])
    }

    @Test func endretApprovedIBådeCommitOgNettodiffMeldesÉnGang() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: false),
        ])
        let text = Self.planFile(id: "T-1", status: "backlog", approved: true)
        let change = FileChange(path: "plan/01-a.md", kind: .modified(.text(text)))
        let report = GateEngine.evaluate(Self.oneCommit(base: base, head: PlanSnapshot(files: ["plan/01-a.md": text]), change))
        #expect(Self.found(report) == ["protect-approved plan/01-a.md \(Self.headOID.short)"])
    }

    @Test func statusDoneIBådeCommitOgNettodiffMeldesÉnGang() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let text = Self.planFile(id: "T-1", status: "done", approved: true)
        let change = FileChange(path: "plan/01-a.md", kind: .modified(.text(text)))
        let report = GateEngine.evaluate(Self.oneCommit(base: base, head: PlanSnapshot(files: ["plan/01-a.md": text]), change))
        #expect(Self.found(report) == ["protect-done plan/01-a.md \(Self.headOID.short)"])
    }

    // MARK: - Grenene i evaluate som ingen test låste (FOM-30 snitt 2)

    /// Endringene i en merge-commit sjekkes ikke per commit: den gir bare `linear-history`. En maskinsti
    /// i den fanges av nettodiffen, uten commit.
    @Test func endringerIMergeCommitSjekkesBareINettodiffen() {
        let plan = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "active", approved: true),
        ])
        let change = FileChange(path: "Sources/A.swift", kind: .added(.text("let p = \"\(Self.fakeMachinePath())\"\n")))
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: plan,
            headPlan: plan,
            mainPlan: plan,
            changes: [change],
            commits: [CommitDiff(oid: Self.headOID, parentCount: 2, changes: [change])]
        )
        #expect(Self.found(GateEngine.evaluate(input)) == [
            "linear-history - \(Self.headOID.short)",
            "no-machine-paths Sources/A.swift nettodiff",
        ])
    }

    /// Brudd som bare nettodiffen har, meldes fra nettodiffen, sortert etter sti. Commitene her har ingen
    /// endringer, så sikkerhetsnettet er det eneste som fanger dem.
    @Test func bruddBareINettodiffenMeldesSortertEtterSti() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: false),
            "plan/02-b.md": Self.planFile(id: "T-2", status: "active", approved: true),
        ])
        let approved = Self.planFile(id: "T-1", status: "backlog", approved: true)
        let done = Self.planFile(id: "T-2", status: "done", approved: true)
        let head = PlanSnapshot(files: ["plan/01-a.md": approved, "plan/02-b.md": done])
        let changes = [
            FileChange(path: "plan/02-b.md", kind: .modified(.text(done))),
            FileChange(path: "plan/01-a.md", kind: .modified(.text(approved))),
            FileChange(path: "Sources/A.swift", kind: .added(.text("let p = \"\(Self.fakeMachinePath())\"\n"))),
        ]
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: changes,
            commits: [CommitDiff(oid: Self.headOID, changes: [])]
        )
        #expect(Self.found(GateEngine.evaluate(input)) == [
            "no-machine-paths Sources/A.swift nettodiff",
            "protect-approved plan/01-a.md nettodiff",
            "protect-done plan/02-b.md nettodiff",
        ])
    }

    /// Bruddene i en commit meldes sortert etter sti, uansett rekkefølgen endringene har i commiten.
    @Test func bruddIEnCommitMeldesSortertEtterSti() {
        let base = PlanSnapshot(files: [
            "plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: false),
        ])
        let approved = Self.planFile(id: "T-1", status: "backlog", approved: true)
        let changes = [
            FileChange(path: "plan/01-a.md", kind: .modified(.text(approved))),
            FileChange(path: "Sources/A.swift", kind: .added(.text("let p = \"\(Self.fakeMachinePath())\"\n"))),
        ]
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: PlanSnapshot(files: ["plan/01-a.md": approved]),
            mainPlan: base,
            changes: [],
            commits: [CommitDiff(oid: Self.headOID, changes: changes)]
        )
        #expect(Self.found(GateEngine.evaluate(input)) == [
            "no-machine-paths Sources/A.swift \(Self.headOID.short)",
            "protect-approved plan/01-a.md \(Self.headOID.short)",
        ])
    }

    /// En slettet plan-fil, både i diffen og borte fra `head`, meldes én gang.
    @Test func slettetPlanfilMeldesÉnGang() {
        let report = GateEngine.evaluate(Self.deletion(inDiff: true, onHead: false))
        #expect(Self.found(report) == ["plan-deleted plan/02-b.md nettodiff"])
    }

    /// En sletting i diffen meldes, også når plan-filen finnes i øyeblikksbildet av `head`.
    @Test func slettingIDiffenMeldesSelvOmFilenFinnesPåHead() {
        let report = GateEngine.evaluate(Self.deletion(inDiff: true, onHead: true))
        #expect(Self.found(report) == ["plan-deleted plan/02-b.md nettodiff"])
    }

    /// En plan-fil som mangler på `head`, meldes, også når diffen ikke har slettingen.
    @Test func planfilSomManglerPåHeadMeldesUtenSlettingIDiffen() {
        let report = GateEngine.evaluate(Self.deletion(inDiff: false, onHead: false))
        #expect(Self.found(report) == ["plan-deleted plan/02-b.md nettodiff"])
    }

    /// `plan/02-b.md` finnes på `base`. `inDiff`: diffen har slettingen. `onHead`: filen finnes på `head`.
    static func deletion(inDiff: Bool, onHead: Bool) -> GateInput {
        let a = Self.planFile(id: "T-1", status: "active", approved: true)
        let b = Self.planFile(id: "T-2", status: "backlog", approved: false)
        let base = PlanSnapshot(files: ["plan/01-a.md": a, "plan/02-b.md": b])
        let head = PlanSnapshot(files: onHead ? ["plan/01-a.md": a, "plan/02-b.md": b] : ["plan/01-a.md": a])
        let changes = inDiff ? [FileChange(path: "plan/02-b.md", kind: .deleted)] : []
        return GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: changes,
            commits: [CommitDiff(oid: Self.headOID, changes: [])]
        )
    }

    /// Kontrollen per commit hopper ikke over en sti som en tidligere commit har brudd på: hver commit
    /// som bryter regelen, meldes. Nettodiffen melder ikke stien en gang til.
    @Test func sammeBruddIToCommitsMeldesForHverCommit() {
        let a = Self.planFile(id: "T-1", status: "backlog", approved: false)
        let b = Self.planFile(id: "T-2", status: "active", approved: true)
        let base = PlanSnapshot(files: ["plan/01-a.md": a, "plan/02-b.md": b])
        func step(_ n: Int) -> [FileChange] {
            let approved = Self.planFile(id: "T-1", status: "backlog", approved: true, body: "Steg \(n).\n")
            let done = Self.planFile(id: "T-2", status: "done", approved: true, body: "Steg \(n).\n")
            return [
                FileChange(path: "Sources/A.swift", kind: .modified(.text("let p = \"\(Self.fakeMachinePath())\" // \(n)\n"))),
                FileChange(path: "plan/01-a.md", kind: .modified(.text(approved))),
                FileChange(path: "plan/02-b.md", kind: .modified(.text(done))),
            ]
        }
        let net = step(2)
        let head = PlanSnapshot(files: ["plan/01-a.md": Self.planFile(id: "T-1", status: "backlog", approved: true, body: "Steg 2.\n"),
                                        "plan/02-b.md": Self.planFile(id: "T-2", status: "done", approved: true, body: "Steg 2.\n")])
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: head,
            mainPlan: base,
            changes: net,
            commits: [CommitDiff(oid: Self.c1OID, changes: step(1)), CommitDiff(oid: Self.headOID, changes: net)]
        )
        let c1 = Self.c1OID.short, c2 = Self.headOID.short
        #expect(Self.found(GateEngine.evaluate(input)) == [
            "no-machine-paths Sources/A.swift \(c1)",
            "protect-approved plan/01-a.md \(c1)",
            "protect-done plan/02-b.md \(c1)",
            "no-machine-paths Sources/A.swift \(c2)",
            "protect-approved plan/01-a.md \(c2)",
            "protect-done plan/02-b.md \(c2)",
        ])
    }

    /// I nettodiffen meldes bruddene sti for sti, så en slettet plan-fil står på sin plass i rekkefølgen
    /// etter sti, foran bruddene for en sti som kommer etter den.
    @Test func slettetPlanfilMeldesPåSinPlassINettodiffen() {
        let a = Self.planFile(id: "T-1", status: "active", approved: true)
        let b = Self.planFile(id: "T-2", status: "backlog", approved: false)
        let approved = Self.planFile(id: "T-2", status: "backlog", approved: true)
        let base = PlanSnapshot(files: ["plan/01-a.md": a, "plan/02-b.md": b])
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: base,
            headPlan: PlanSnapshot(files: ["plan/02-b.md": approved]),
            mainPlan: base,
            changes: [
                FileChange(path: "plan/02-b.md", kind: .modified(.text(approved))),
                FileChange(path: "plan/01-a.md", kind: .deleted),
            ],
            commits: [CommitDiff(oid: Self.headOID, changes: [])]
        )
        #expect(Self.found(GateEngine.evaluate(input)) == [
            "plan-deleted plan/01-a.md nettodiff",
            "protect-approved plan/02-b.md nettodiff",
        ])
    }

    // MARK: - Statusoverganger i plan-filer (FOM-30 snitt 3)

    /// Bruddene som «regel sti | melding».
    static func listed(_ report: GateReport) -> [String] {
        report.violations.map { "\($0.rule.id) \($0.path ?? "-") | \($0.message)" }
    }

    /// Én commit som er hele diffen. `changed` er stiene som endres: fjernet på head gir sletting, ny på
    /// head gir en ny fil, ellers en endret tekstfil. Uten `main` er hovedgrenen lik base.
    static func planChange(
        base: [String: String],
        head: [String: String],
        main: [String: String]? = nil,
        changed: [String]
    ) -> GateInput {
        let changes = changed.map { path -> FileChange in
            guard let text = head[path] else { return FileChange(path: path, kind: .deleted) }
            return FileChange(path: path, kind: base[path] == nil ? .added(.text(text)) : .modified(.text(text)))
        }
        return GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: main == nil ? Self.baseOID : Self.mainOID,
            basePlan: PlanSnapshot(files: base),
            headPlan: PlanSnapshot(files: head),
            mainPlan: PlanSnapshot(files: main ?? base),
            changes: changes,
            commits: [CommitDiff(oid: Self.headOID, changes: changes)]
        )
    }

    /// Ett tilfelle: plan-filene på base, head og eventuelt hovedgrenen, stiene som endres, og den
    /// nøyaktige listen over brudd.
    struct PlanCase {
        let label: String
        var base: [String: String]
        var head: [String: String]
        var main: [String: String]? = nil
        var changed: [String] = ["plan/01-a.md"]
        let expected: [String]
    }

    static func check(_ cases: [PlanCase]) {
        for c in cases {
            let input = Self.planChange(base: c.base, head: c.head, main: c.main, changed: c.changed)
            #expect(Self.listed(GateEngine.evaluate(input)) == c.expected, Comment(rawValue: c.label))
        }
    }

    static func node(_ id: String, _ status: String, approved: Bool, dependsOn: [String] = [], body: String = "Innhold.\n") -> String {
        Self.planFile(id: id, status: status, approved: approved, dependsOn: dependsOn, body: body)
    }

    /// En ny plan-fil må starte som `backlog`. `done` gir `protect-done`, de andre `illegal-agent-transition`.
    /// `approved` er `false`, så `active` og `done` bryter også I1 (`protect-approved` og `plan-invalid`).
    @Test func nyPlanfilMåStarteSomBacklog() {
        let a = "plan/01-a.md", b = "plan/02-b.md"
        let t1 = Self.node("T-1", "active", approved: true)
        func added(_ status: String, _ expected: [String]) -> PlanCase {
            PlanCase(label: "ny \(status)", base: [a: t1], head: [a: t1, b: Self.node("T-2", status, approved: false)], changed: [b], expected: expected)
        }
        Self.check([
            added("backlog", []),
            added("active", [
                "protect-approved plan/02-b.md | plan/02-b.md: status active krever approved: true (I1).",
                "illegal-agent-transition plan/02-b.md | plan/02-b.md: ny node på agent-grenen må starte med status: backlog (fikk active).",
                "plan-invalid plan/02-b.md | I1: status `active` krever approved: true",
            ]),
            added("paused", [
                "illegal-agent-transition plan/02-b.md | plan/02-b.md: ny node på agent-grenen må starte med status: backlog (fikk paused).",
            ]),
            added("done", [
                "protect-approved plan/02-b.md | plan/02-b.md: status done krever approved: true (I1).",
                "protect-done plan/02-b.md | plan/02-b.md: ny node på agent-grenen kan ikke ha status: done (bare mennesket setter done).",
                "plan-invalid plan/02-b.md | I1: status `done` krever approved: true",
            ]),
        ])
    }

    /// Alle seksten par av status før og etter i en plan-fil som finnes, med `approved: true` på begge
    /// sider. Lik status og `backlog → active` for en node som er Executable ved base og på hovedgrenen,
    /// gir ingen brudd.
    @Test func statusbytteIEksisterendePlanfilGirRegelOgMeldingForHvertPar() {
        let a = "plan/01-a.md"
        let done = "protect-done plan/01-a.md | plan/01-a.md: status: done kan bare settes av mennesket på hovedgrenen."
        func terminal(_ to: String) -> String {
            "illegal-agent-transition plan/01-a.md | plan/01-a.md: status done er terminal og kan ikke endres til \(to)."
        }
        func illegal(_ from: String, _ to: String) -> String {
            "illegal-agent-transition plan/01-a.md | plan/01-a.md: agenten kan ikke endre status fra \(from) til \(to)."
        }
        let expected: [String: [String]] = [
            "backlog→backlog": [], "backlog→active": [], "backlog→paused": [illegal("backlog", "paused")], "backlog→done": [done],
            "active→backlog": [illegal("active", "backlog")], "active→active": [], "active→paused": [illegal("active", "paused")], "active→done": [done],
            "paused→backlog": [illegal("paused", "backlog")], "paused→active": [illegal("paused", "active")], "paused→paused": [], "paused→done": [done],
            "done→backlog": [terminal("backlog")], "done→active": [terminal("active")], "done→paused": [terminal("paused")], "done→done": [],
        ]
        let statuses = ["backlog", "active", "paused", "done"]
        Self.check(statuses.flatMap { from in
            statuses.map { to in
                PlanCase(
                    label: "\(from)→\(to)",
                    base: [a: Self.node("T-1", from, approved: true)],
                    head: [a: Self.node("T-1", to, approved: true, body: "Endret.\n")],
                    expected: expected["\(from)→\(to)"]!
                )
            }
        })
    }

    /// `backlog → active` feiler lukket med `illegal-agent-transition` når id-en eller planen ved base ikke
    /// kan leses, når noden ikke er Executable ved base, og når planen på hovedgrenen er ugyldig eller
    /// noden ikke lenger er Executable der. Uten Executable ved base bryter head også G4.
    @Test func backlogTilActiveFeilerLukketForHverGrunn() {
        let a = "plan/01-a.md", b = "plan/02-b.md"
        let backlog = Self.node("T-1", "backlog", approved: true)
        let active = Self.node("T-1", "active", approved: true)
        let other = Self.node("T-2", "backlog", approved: false)
        let broken = Self.node("T-2", "backlog", approved: false, dependsOn: ["T-9"])
        let noID = "illegal-agent-transition plan/01-a.md | plan/01-a.md: kan ikke avgjøre node-id for backlog → active – feiler lukket."
        Self.check([
            PlanCase(label: "id mangler", base: [a: backlog.replacingOccurrences(of: "id: T-1\n", with: "")], head: [a: active], expected: [noID]),
            PlanCase(label: "id ugyldig", base: [a: backlog.replacingOccurrences(of: "id: T-1\n", with: "id: ugyldig\n")], head: [a: active], expected: [noID]),
            PlanCase(label: "plan ugyldig ved base", base: [a: backlog, b: broken], head: [a: active, b: other], changed: [a, b], expected: [
                "illegal-agent-transition plan/01-a.md | plan/01-a.md: backlog → active krever gyldig plan/ ved base (1111111): plan/ har 1 regelbrudd.",
            ]),
            PlanCase(
                label: "ikke Executable ved base",
                base: [a: Self.node("T-1", "backlog", approved: true, dependsOn: ["T-2"]), b: other],
                head: [a: Self.node("T-1", "active", approved: true, dependsOn: ["T-2"]), b: other],
                expected: [
                    "illegal-agent-transition plan/01-a.md | plan/01-a.md: backlog → active krever at T-1 er Executable ved base (1111111).",
                    "plan-invalid plan/01-a.md | G4: status `active` krever at `T-2` er done (er `backlog`)",
                ]
            ),
            PlanCase(label: "plan ugyldig på hovedgrenen", base: [a: backlog], head: [a: active], main: [a: backlog, b: broken], expected: [
                "illegal-agent-transition plan/01-a.md | plan/01-a.md: backlog → active krever gyldig plan/ på hovedgrenen (4444444): plan/ har 1 regelbrudd.",
            ]),
            PlanCase(label: "ikke Executable på hovedgrenen", base: [a: backlog], head: [a: active], main: [a: Self.node("T-1", "backlog", approved: false)], expected: [
                "illegal-agent-transition plan/01-a.md | plan/01-a.md: backlog → active krever at T-1 fortsatt er Executable på hovedgrenen (4444444).",
            ]),
        ])
    }

    /// En status ved base som ikke kan leses, gir `illegal-agent-transition` og feiler lukket, også når
    /// filen ved base mangler frontmatter.
    @Test func statusVedBaseSomIkkeKanLesesFeilerLukket() {
        let a = "plan/01-a.md"
        let unreadable = "illegal-agent-transition plan/01-a.md | plan/01-a.md: status ved base kan ikke leses – feiler lukket."
        let backlog = Self.node("T-1", "backlog", approved: true)
        Self.check([
            PlanCase(label: "ukjent status", base: [a: backlog.replacingOccurrences(of: "status: backlog", with: "status: ukjent")], head: [a: backlog], expected: [unreadable]),
            PlanCase(label: "uten frontmatter", base: [a: "# T-1\n"], head: [a: Self.node("T-1", "backlog", approved: false)], expected: [unreadable]),
        ])
    }

    /// Frontmatter etter endringen som ikke kan leses, ukjent status, en binær fil og en sletting gir ingen
    /// brudd fra overgangen. Bruddene kommer fra `protect-approved`, `plan-invalid` og `plan-deleted`.
    @Test func uleseligEllerBinærEllerSlettetPlanfilGirIkkeBruddPåOvergangen() {
        let a = "plan/01-a.md", b = "plan/02-b.md"
        let backlog = Self.node("T-1", "backlog", approved: true)
        let other = Self.node("T-2", "backlog", approved: false)
        Self.check([
            PlanCase(label: "ukjent status etter", base: [a: backlog], head: [a: backlog.replacingOccurrences(of: "status: backlog", with: "status: ukjent")], expected: [
                "plan-invalid plan/01-a.md | `status` må være backlog | active | paused | done, fant streng \"ukjent\"",
            ]),
            PlanCase(label: "uten frontmatter etter", base: [a: backlog], head: [a: "# T-1\n"], expected: [
                "protect-approved plan/01-a.md | plan/01-a.md: frontmatter etter endringen kan ikke tolkes (linje 1: filen må starte med en linje som bare inneholder ---), så approved kan ikke verifiseres – feiler lukket",
                "plan-invalid plan/01-a.md | YAML: filen må starte med en linje som bare inneholder ---",
            ]),
            PlanCase(label: "sletting", base: [a: backlog, b: other], head: [b: other], expected: [
                "plan-deleted plan/01-a.md | plan/01-a.md: agenten kan ikke slette plan-filer.",
            ]),
        ])
        let binary = FileChange(path: a, kind: .modified(.binary))
        let plan = PlanSnapshot(files: [a: backlog])
        let input = GateInput(
            baseOID: Self.baseOID,
            headOID: Self.headOID,
            mainOID: Self.baseOID,
            basePlan: plan,
            headPlan: plan,
            mainPlan: plan,
            changes: [binary],
            commits: [CommitDiff(oid: Self.headOID, changes: [binary])]
        )
        #expect(Self.listed(GateEngine.evaluate(input)) == [
            "protect-approved plan/01-a.md | plan/01-a.md: binær plan-fil kan ikke verifiseres – feiler lukket.",
        ])
    }
}
