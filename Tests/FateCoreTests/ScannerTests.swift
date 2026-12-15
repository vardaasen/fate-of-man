import Foundation
import Testing
@testable import FateCore

/// Syntetisk repo i en midlertidig katalog. Fjernes når objektet forsvinner.
final class TempRepo {
    let root: URL
    var path: String { root.path(percentEncoded: false) }

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "fate-scan-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func write(_ relative: String, _ text: String, executable: Bool = false) throws {
        let url = root.appending(path: relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
        // Eksplisitt: en atomisk overskriving beholder ellers rettighetene til filen den erstatter.
        try FileManager.default.setAttributes([.posixPermissions: executable ? 0o755 : 0o644],
                                              ofItemAtPath: url.path(percentEncoded: false))
    }

    func remove(_ relative: String) throws {
        try FileManager.default.removeItem(at: root.appending(path: relative))
    }

    /// Et sunt repo: kontrakt, pekerfiler, domenespråk, gyldig plan og koblede, kjørbare hooks.
    static func healthy() throws -> TempRepo {
        let repo = try TempRepo()
        try repo.write("AGENTS.md", """
        # AGENTS.md — Demo

        ## 2. Stopp-port
        1. Ingen filendringer uten menneske-godkjenning i samme tur som en observasjon.

        ## 3. Invarianter
        - Ingen maskinstier eller hemmeligheter i versjonskontrollerte filer.
        """)
        try repo.write("CLAUDE.md", "# CLAUDE.md — Demo\n\nLes og følg [`AGENTS.md`](./AGENTS.md) som eneste gjeldende prosjektkontrakt.\n")
        try repo.write(".github/copilot-instructions.md", "# Copilot — Demo\n\nLes og følg [`AGENTS.md`](../AGENTS.md).\n")
        try repo.write("docs/begreper.md", readText(repoRoot.appending(path: "docs/begreper.md")))
        try repo.write("plan/01-start.md", planFile("DEMO-1", approved: true))
        try repo.write(".claude/settings.json", readText(repoRoot.appending(path: "pool/hooks/settings.fate-guard.example.json")))
        try repo.write(".claude/hooks/fate-guard-claude.sh", "#!/bin/sh\nexit 0\n", executable: true)
        return repo
    }

    func scan(_ options: ScanOptions = ScanOptions()) throws -> ScanReport {
        try Scanner.scan(root: path, options: options)
    }
}

func layer(_ r: ScanReport, _ l: ControlLayer) -> LayerReport { r.layers.first { $0.layer == l }! }

@Suite("Skanner: 5 kontroll-lag")
struct ScannerTests {
    @Test func suntRepoErOK() throws {
        let repo = try TempRepo.healthy()
        let r = try repo.scan()
        #expect(r.ok, "\(r.findings) \(r.contractDrift) \(r.avoidTerms)")
        #expect(r.layers.map(\.enforcement) == [.mykRegel, .mykRegel, .mykRegel, .mykRegel, .mangler])
        #expect(harness(r, .claudeCode).wired)
        #expect(enforcement(harness(r, .claudeCode)) == ["L2 hard_port", "L3 hard_port", "L4 hard_port"])
        #expect(r.planDiagnostics == [])
        #expect(r.notes.contains { $0.contains("profilsjekk hoppet over") })
        #expect(r.profile == nil)
    }

    @Test func manglendeKontraktGirFunn() throws {
        let repo = try TempRepo()
        try repo.write("README.md", "# Tomt\n")
        let r = try repo.scan()
        #expect(!r.ok)
        #expect(layer(r, .l1).findings.map(\.code) == [.agentsMissing, .begreperMissing])
        #expect(r.contractDrift.map(\.kind) == [.agentsMissing])
        #expect(r.layers.dropFirst().allSatisfy { $0.enforcement == .mangler })
    }

    @Test func myeRegelUtenStoppPortOgInvarianter() throws {
        let repo = try TempRepo.healthy()
        try repo.write("AGENTS.md", "# AGENTS.md\n\n## Formål\nNoe.\n")
        let r = try repo.scan()
        #expect(layer(r, .l1).findings.map(\.code) == [.invariantsMissing])
        #expect(layer(r, .l2).findings.map(\.code) == [.stopPortMissing])
    }

    @Test func hookSomManglerEllerIkkeErKjørbarErIngenPort() throws {
        let repo = try TempRepo.healthy()
        try repo.remove(".claude/hooks/fate-guard-claude.sh")
        let missing = try repo.scan()
        #expect(layer(missing, .l4).enforcement == .mangler)
        #expect(layer(missing, .l2).findings.contains { $0.code == .hookMissing })
        #expect(!missing.ok)

        try repo.write(".claude/hooks/fate-guard-claude.sh", "#!/bin/sh\nexit 0\n", executable: false)
        let notExec = try repo.scan()
        #expect(layer(notExec, .l4).enforcement == .mangler)
        #expect(layer(notExec, .l2).findings.contains { $0.code == .hookNotExecutable })
        #expect(!notExec.ok)
    }

    @Test func ugyldigSettingsJSON() throws {
        let repo = try TempRepo.healthy()
        try repo.write(".claude/settings.json", "{ ikke json")
        let r = try repo.scan()
        #expect(layer(r, .l4).findings.map(\.code) == [.settingsInvalid])
        #expect(layer(r, .l2).evidence.allSatisfy { $0.enforcement == .mykRegel })
    }

    /// FOM-18: En kobling fra før FOM-18 sender `Bash` til `fate guard`, som nå nekter alle `Bash`-kall.
    /// Skanneren skal si det samme som vakten: et funn på Claude Code-raden, og skanningen blir rød.
    /// Filverktøyene er fortsatt koblet, så raden beholder `hard_port`.
    @Test func gammelKoblingMedBashOgPostToolUseGirFunn() throws {
        let hook = #"{"type":"command","command":"\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/fate-guard-claude.sh"}"#
        let old = try TempRepo.healthy()
        try old.write(".claude/settings.json", """
        {"hooks":{"PreToolUse":[{"matcher":"Edit|Write|MultiEdit|NotebookEdit|Bash","hooks":[\(hook)]}],"PostToolUse":[{"matcher":"Bash","hooks":[\(hook)]}]}}
        """)
        let r1 = try old.scan()
        #expect(!r1.ok)
        let c1 = harness(r1, .claudeCode)
        #expect(c1.findings.map(\.code) == [.legacyWiring, .legacyWiring], "\(c1.findings)")
        #expect(c1.findings.allSatisfy { $0.message.contains("fra før FOM-18") && $0.path == ".claude/settings.json" })
        #expect(c1.findings.contains { $0.message.contains("fjern Bash fra matcheren") })
        #expect(c1.findings.contains { $0.message.contains("fjern PostToolUse") })
        #expect(enforcement(c1) == ["L2 hard_port", "L3 hard_port", "L4 hard_port"])
        #expect(r1.layers.map(\.enforcement) == [.mykRegel, .mykRegel, .mykRegel, .mykRegel, .mangler])

        // Bare PostToolUse igjen: ett funn.
        let postOnly = try TempRepo.healthy()
        try postOnly.write(".claude/settings.json", """
        {"hooks":{"PreToolUse":[{"matcher":"Edit|Write|MultiEdit|NotebookEdit","hooks":[\(hook)]}],"PostToolUse":[{"matcher":"Bash","hooks":[\(hook)]}]}}
        """)
        let r2 = try postOnly.scan()
        #expect(!r2.ok)
        #expect(harness(r2, .claudeCode).findings.map(\.code) == [.legacyWiring])

        // PostToolUse til en annen hook enn fate-guard er ikke skannerens sak.
        let other = try TempRepo.healthy()
        try other.write(".claude/settings.json", """
        {"hooks":{"PreToolUse":[{"matcher":"Edit|Write|MultiEdit|NotebookEdit","hooks":[\(hook)]}],"PostToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"echo ferdig"}]}]}}
        """)
        let r3 = try other.scan()
        #expect(r3.ok, "\(r3.findings)")
    }

    /// Et direkte kall til `fate guard --harness claude` gjenkjennes på samme måte som wrapperen.
    @Test func gammelKoblingMedDirekteFateGuardGirFunn() throws {
        let hook = #"{"type":"command","command":"fate guard --harness claude"}"#
        let repo = try TempRepo.healthy()
        try repo.write(".claude/settings.json", """
        {"hooks":{"PreToolUse":[{"matcher":"Edit|Write|MultiEdit|NotebookEdit|Bash","hooks":[\(hook)]}],"PostToolUse":[{"matcher":"Bash","hooks":[\(hook)]}]}}
        """)
        let r = try repo.scan()
        #expect(!r.ok)
        let c = harness(r, .claudeCode)
        #expect(c.findings.map(\.code) == [.legacyWiring, .legacyWiring], "\(c.findings)")
        #expect(c.findings.allSatisfy { $0.message.contains("fra før FOM-18") && $0.message.contains("fate guard --harness claude") })

        // Et direkte kall for en annen harness er ikke Claude Code-vakten.
        let other = try TempRepo.healthy()
        try other.write(".claude/settings.json", """
        {"hooks":{"PreToolUse":[{"matcher":"Edit|Write|MultiEdit|NotebookEdit","hooks":[\(hook)]}],"PostToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"fate guard --harness agy"}]}]}}
        """)
        #expect(harness(try other.scan(), .claudeCode).findings.map(\.code).contains(.legacyWiring) == false)
    }

    /// FOM-18 snitt 1: Claude Code vurderes som `agy` og Copilot. Filverktøy-matcherne i `PreToolUse`
    /// er nok for `hard_port` på raden; `Bash` og `PostToolUse` kreves ikke.
    static let claudeFileToolsOnly = """
    {"hooks":{"PreToolUse":[{"matcher":"Edit|Write|MultiEdit|NotebookEdit","hooks":[{"type":"command","command":"\\"$CLAUDE_PROJECT_DIR\\"/.claude/hooks/fate-guard-claude.sh"}]}]}}
    """

    @Test func claudeCodeMedBareFilverktoyGirHardPort() throws {
        let repo = try TempRepo.healthy()
        try repo.write(".claude/settings.json", Self.claudeFileToolsOnly)
        let r = try repo.scan()
        #expect(r.ok, "\(r.findings)")
        let c = harness(r, .claudeCode)
        #expect(c.wired)
        #expect(c.findings.isEmpty, "\(c.findings)")
        #expect(enforcement(c) == ["L2 hard_port", "L3 hard_port", "L4 hard_port"])
        #expect(c.evidence.allSatisfy { $0.coverage == .harness(.claudeCode, .fileTools) })
        // Raden alene løfter ikke kontroll-lagene (ADR-005).
        #expect(r.layers.map(\.enforcement) == [.mykRegel, .mykRegel, .mykRegel, .mykRegel, .mangler])
    }

    @Test func claudeCodePaSammeVilkarSomAgyOgCopilot() throws {
        let repo = try TempRepo()
        try repo.write(".claude/settings.json", Self.claudeFileToolsOnly)
        try repo.write(".claude/hooks/fate-guard-claude.sh", "#!/bin/sh\nexit 0\n", executable: true)
        try repo.write(".agents/hooks.json", readText(repoRoot.appending(path: "pool/hooks/hooks.example.json")))
        try repo.write(".agents/hooks/fate-guard-agy.sh", "#!/bin/sh\necho '{}'\n", executable: true)
        try repo.write(".github/hooks/fate-guard.json", readText(repoRoot.appending(path: "pool/hooks/copilot-hooks.example.json")))
        try repo.write(".github/hooks/fate-guard-copilot.sh", "#!/bin/sh\necho '{}'\n", executable: true)
        let r = try repo.scan()
        let rows = [HarnessID.claudeCode, .agy, .copilot].map { harness(r, $0) }
        #expect(rows.allSatisfy { $0.wired })
        #expect(rows.allSatisfy { $0.findings.isEmpty })
        #expect(Set(rows.map { enforcement($0) }).count == 1)
        #expect(enforcement(rows[0]) == ["L2 hard_port", "L3 hard_port", "L4 hard_port"])
    }

    @Test func claudeCodeUtenAlleFilverktoyGirIkkeHardPort() throws {
        let repo = try TempRepo.healthy()
        try repo.write(".claude/settings.json", """
        {"hooks":{"PreToolUse":[{"matcher":"Edit|Write","hooks":[{"type":"command","command":"\\"$CLAUDE_PROJECT_DIR\\"/.claude/hooks/fate-guard-claude.sh"}]}]}}
        """)
        let r = try repo.scan()
        let c = harness(r, .claudeCode)
        #expect(!c.wired)
        #expect(!c.layers.contains { $0.enforcement == .hardPort })
        #expect(c.findings.map(\.code) == [.matcherIncomplete])
        #expect(c.findings.first?.message.contains("MultiEdit") == true)
        #expect(c.findings.first?.message.contains("PostToolUse") == false)
    }

    @Test func bareEnHarnessKobletLofterIkkeKontrollLagene() throws {
        let repo = try TempRepo.healthy()
        let r = try repo.scan()
        #expect(harness(r, .claudeCode).wired)
        #expect(enforcement(harness(r, .claudeCode)) == ["L2 hard_port", "L3 hard_port", "L4 hard_port"])
        #expect(!harness(r, .agy).wired)
        #expect(!harness(r, .copilot).wired)
        #expect(!harness(r, .git).wired)
        #expect(layer(r, .l2).enforcement == .mykRegel)
        #expect(layer(r, .l3).enforcement == .mykRegel)
        #expect(layer(r, .l4).enforcement == .mykRegel)
    }

    @Test func alleHarnesserOgGitHooksGirFortsattMykRegelPaKontrollLagene() throws {
        let repo = try TempRepo.healthy()
        try repo.write(".agents/hooks.json", readText(repoRoot.appending(path: "pool/hooks/hooks.example.json")))
        try repo.write(".agents/hooks/fate-guard-agy.sh", "#!/bin/sh\necho '{}'\n", executable: true)
        try repo.write(".github/hooks/fate-guard.json", readText(repoRoot.appending(path: "pool/hooks/copilot-hooks.example.json")))
        try repo.write(".github/hooks/fate-guard-copilot.sh", "#!/bin/sh\necho '{}'\n", executable: true)
        try repo.write(".git/HEAD", "ref: refs/heads/main\n")
        try repo.write(".git/hooks/pre-commit", readText(repoRoot.appending(path: "pool/git-hooks/pre-commit")), executable: true)
        try repo.write(".git/hooks/pre-merge-commit", readText(repoRoot.appending(path: "pool/git-hooks/pre-merge-commit")), executable: true)

        let r = try repo.scan()
        #expect(r.ok, "\(r.findings)")
        #expect(harness(r, .claudeCode).wired)
        #expect(harness(r, .agy).wired)
        #expect(harness(r, .copilot).wired)
        #expect(harness(r, .git).wired)
        #expect(enforcement(harness(r, .git)) == ["L2 myk_regel", "L3 myk_regel", "L4 myk_regel"])
        // Uten verifiserbar OS-isolasjon forblir L2–L4 myk_regel i sammendraget.
        #expect(r.layers.map(\.enforcement) == [.mykRegel, .mykRegel, .mykRegel, .mykRegel, .mangler])
    }

    @Test func skills() throws {
        let repo = try TempRepo.healthy()
        try repo.write(".claude/skills/execute-node/SKILL.md", readText(repoRoot.appending(path: "pool/skills/execute-node/SKILL.md")))
        try repo.write(".claude/skills/verify-node/SKILL.md", readText(repoRoot.appending(path: "pool/skills/verify-node/SKILL.md")))
        try repo.write(".agents/skills/execute-node/SKILL.md", readText(repoRoot.appending(path: "pool/skills/execute-node/SKILL.md")))
        let r = try repo.scan()
        let l2 = layer(r, .l2).evidence.filter { $0.path.contains("execute-node") }
        #expect(l2.map(\.enforcement) == [.hardPort, .mykRegel]) // .claude (hard), .agents (myk)
        #expect(layer(r, .l5).evidence.map(\.enforcement) == [.mykRegel])
        #expect(layer(r, .l5).enforcement == .mykRegel)
    }

    @Test func ciOgTesterPåL5() throws {
        let repo = try TempRepo.healthy()
        try repo.write(".github/workflows/ci.yml", "on: push\n")
        try repo.write("Tests/A/a.swift", "")
        let r = try repo.scan()
        #expect(layer(r, .l5).evidence.map(\.path) == [".github/workflows/ci.yml", "Tests"])
        #expect(layer(r, .l5).enforcement == .hardPort)
    }

    @Test func ugyldigPlanGirFunnOgDiagnostikk() throws {
        let repo = try TempRepo.healthy()
        try repo.write("plan/02-neste.md", planFile("DEMO-2", status: "active", approved: true, deps: ["DEMO-1"]))
        let r = try repo.scan()
        #expect(layer(r, .l3).findings.map(\.code) == [.planInvalid])
        #expect(r.planDiagnostics.map(\.rule) == [.g4])
        #expect(r.planDiagnostics.first?.file == "plan/02-neste.md") // relativ sti
    }

    @Test func skannerenSkriverIkkeNoe() throws {
        let repo = try TempRepo.healthy()
        func snapshot() throws -> [String: Date] {
            var out: [String: Date] = [:]
            let e = FileManager.default.enumerator(at: repo.root, includingPropertiesForKeys: [.contentModificationDateKey])!
            for case let url as URL in e {
                out[url.path(percentEncoded: false)] = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            }
            return out
        }
        let before = try snapshot()
        _ = try repo.scan()
        #expect(try snapshot() == before)
    }

    // MARK: - Rekkefølgen og funnene som Scanner.scan setter sammen (FOM-30 snitt 4)

    /// Et sunt repo der L2 har bevis fra alle kildene: Stopp-port i AGENTS.md, Claude Code, agy, Copilot,
    /// git-gulvet og en skill.
    static func allL2Sources() throws -> TempRepo {
        let repo = try TempRepo.healthy()
        try repo.write(".agents/hooks.json", readText(repoRoot.appending(path: "pool/hooks/hooks.example.json")))
        try repo.write(".agents/hooks/fate-guard-agy.sh", "#!/bin/sh\necho '{}'\n", executable: true)
        try repo.write(".github/hooks/fate-guard.json", readText(repoRoot.appending(path: "pool/hooks/copilot-hooks.example.json")))
        try repo.write(".github/hooks/fate-guard-copilot.sh", "#!/bin/sh\necho '{}'\n", executable: true)
        try repo.write(".git/HEAD", "ref: refs/heads/main\n")
        try repo.write(".git/hooks/pre-commit", readText(repoRoot.appending(path: "pool/git-hooks/pre-commit")), executable: true)
        try repo.write(".git/hooks/pre-merge-commit", readText(repoRoot.appending(path: "pool/git-hooks/pre-merge-commit")), executable: true)
        try repo.write(".claude/skills/execute-node/SKILL.md", readText(repoRoot.appending(path: "pool/skills/execute-node/SKILL.md")))
        return repo
    }

    /// L2 får bevis i fast rekkefølge etter kilde: Stopp-port, Claude Code, agy, Copilot, git-gulvet og skills.
    @Test func bevisenePåL2KommerIRekkefølgeEtterKilde() throws {
        let r = try Self.allL2Sources().scan()
        #expect(layer(r, .l2).evidence.map(\.path) == [
            "AGENTS.md",
            ".claude/settings.json",
            ".agents/hooks.json",
            ".github/hooks/fate-guard.json",
            ".git/hooks/pre-merge-commit",
            ".claude/skills/execute-node/SKILL.md",
        ])
    }

    /// Notatene kommer i rekkefølgen Copilot, git, _Avoid_-tabellen og profilen, både uten pool og med en
    /// pool der ingen profil gjenkjennes.
    @Test func notateneKommerIRekkefølgenCopilotGitAvoidOgProfil() throws {
        let repo = try TempRepo.healthy()
        try repo.write(".git/HEAD", "ref: refs/heads/main\n")
        try repo.write(".git/hooks/pre-commit", readText(repoRoot.appending(path: "pool/git-hooks/pre-commit")), executable: true)
        try repo.write("docs/begreper.md", "# Begreper\n\nIngen tabell.\n")
        let pool = try TempRepo()
        try pool.write("profiles/tom/README.md", "Ingen kopieringstabell.\n")
        let start = ["Copilot CLI kjører også PreToolUse-hookene", "pre-merge-commit mangler", "docs/begreper.md har ingen _Avoid_-tabell"]
        for (options, profileNote) in [
            (ScanOptions(), "profilsjekk hoppet over"),
            (ScanOptions(pool: pool.path), "ingen profil fra poolen er gjenkjent"),
        ] {
            let notes = try repo.scan(options).notes
            let expected = start + [profileNote]
            #expect(notes.count == expected.count, "\(notes)")
            #expect(zip(notes, expected).allSatisfy { $0.hasPrefix($1) }, "\(notes)")
        }
    }

    /// En hook som mangler, ikke er kjørbar eller har en matcher som ikke dekker alle filverktøyene, gir det
    /// samme funnet i laget (L2 for fate-guard-claude.sh) og hos Claude Code, og ingen andre funn.
    @Test func funnForEnHookStårBådeILagetOgHosClaudeCode() throws {
        let repo = try TempRepo.healthy()
        try repo.remove(".claude/hooks/fate-guard-claude.sh")
        let missing = try repo.scan()
        try repo.write(".claude/hooks/fate-guard-claude.sh", "#!/bin/sh\nexit 0\n", executable: false)
        let notExecutable = try repo.scan()
        try repo.write(".claude/hooks/fate-guard-claude.sh", "#!/bin/sh\nexit 0\n", executable: true)
        try repo.write(".claude/settings.json", """
        {"hooks":{"PreToolUse":[{"matcher":"Edit|Write","hooks":[{"type":"command","command":"\\"$CLAUDE_PROJECT_DIR\\"/.claude/hooks/fate-guard-claude.sh"}]}]}}
        """)
        let incomplete = try repo.scan()
        for (r, code) in [(missing, FindingCode.hookMissing), (notExecutable, .hookNotExecutable), (incomplete, .matcherIncomplete)] {
            #expect(r.layers.map { $0.findings.map(\.code) } == [[], [code], [], [], []], "\(code)")
            #expect(harness(r, .claudeCode).findings == layer(r, .l2).findings, "\(code)")
        }
    }

    /// Uten Stopp-port faller L2 tilbake til `mangler` for en harness uten eget bevis; L3 følger den gyldige
    /// planen, og git gir alltid `mangler`.
    @Test func utenStoppPortFallerL2TilbakeTilMangler() throws {
        let repo = try TempRepo.healthy()
        try repo.write("AGENTS.md", "# AGENTS.md\n\n## Invarianter\nIngen.\n")
        let r = try repo.scan()
        #expect(r.harnesses.map { enforcement($0) } == [
            ["L2 hard_port", "L3 hard_port", "L4 hard_port"],
            ["L2 mangler", "L3 myk_regel", "L4 mangler"],
            ["L2 mangler", "L3 myk_regel", "L4 mangler"],
            ["L2 mangler", "L3 mangler", "L4 mangler"],
        ])
    }

    /// Workflow-filer kan slutte på `.yml` og `.yaml`. Testkatalogene må hete nøyaktig `Tests`, `tests`,
    /// `test` eller `src/test`.
    @Test func workflowsMedYmlOgYamlOgTestkatalogerMedNøyaktigNavn() throws {
        let repo = try TempRepo.healthy()
        try repo.write(".github/workflows/a.yaml", "on: push\n")
        try repo.write(".github/workflows/b.yml", "on: push\n")
        try repo.write(".github/workflows/c.txt", "x\n")
        try repo.write("tests/x.swift", "")
        try repo.write("src/test/x.swift", "")
        #expect(layer(try repo.scan(), .l5).evidence.map(\.path) == [".github/workflows/a.yaml", ".github/workflows/b.yml", "tests", "src/test"])
    }
}

@Suite("Skanner: kontraktsdrift")
struct ContractDriftTests {
    @Test func pekerfilMedEgetInnhold() throws {
        let repo = try TempRepo.healthy()
        try repo.write("CLAUDE.md", """
        # CLAUDE.md

        Se AGENTS.md.

        ## Skills
        - clarify-intent
        - verify-node
        - Ingen maskinstier eller hemmeligheter i versjonskontrollerte filer.
        """)
        try repo.remove(".github/copilot-instructions.md")
        let r = try repo.scan()
        #expect(r.contractDrift.map(\.kind) == [.missingAgentsLink, .hasSections, .hasList, .tooLong, .duplicatesAgents, .missingPointer])
        #expect(r.contractDrift.last?.file == ".github/copilot-instructions.md")
        #expect(!r.ok)
    }

    @Test(arguments: ["[`AGENTS.md`](./AGENTS.md)", "[x](AGENTS.md)", "[x](../../AGENTS.md#2-stopp-port)", "@AGENTS.md", "Se @./AGENTS.md"])
    func gyldigePekere(_ text: String) {
        #expect(ContractDriftCheck.pointsToAgents(text))
    }

    @Test(arguments: ["Se AGENTS.md", "[x](NOT-AGENTS.md)", "foo@AGENTS.md"])
    func ugyldigePekere(_ text: String) {
        #expect(!ContractDriftCheck.pointsToAgents(text))
    }
}

@Suite("Skanner: _Avoid_-termer")
struct AvoidTermTests {
    static let begreper = readText(repoRoot.appending(path: "docs/begreper.md"))

    @Test func tabellenIDetteRepoet() throws {
        let table = try #require(AvoidTerms.parseTable(Self.begreper))
        #expect(table.rules.map(\.term) == ["lag", "delvis hard", "halvhard", "myk port",
                                             "fixture", "fixtures", "fixturen", "fixturene"])
        #expect(table.unchecked == ["sak", "ticket", "oppgave", "godkjent", "front", "fingeravtrykk", "node", "overgang"])
        #expect(table.rules.first?.useInstead == "kontroll-lag eller plannivå")
    }

    /// Eksemplene har ett navn (`examples`), og den lagrede utdataen fra CLI-en et annet (`golden`).
    @Test func examplesOgGoldenErDefinert() {
        for heading in ["### `examples`", "### `golden`"] {
            #expect(Self.begreper.split(separator: "\n").contains { $0 == heading }, "\(heading)")
        }
    }

    /// Skanneren leser bare `docs/` og `plan/`. Kontrakten og README i dette repoet skal heller
    /// ikke kalle eksemplene «fixture». (Raden for «lag» brukes ikke her: `AGENTS.md` har verbet
    /// «lag», som raden ikke kan skille fra substantivet.)
    @Test func kontraktenOgReadmeBrukerExamples() throws {
        let rules = try #require(AvoidTerms.parseTable(Self.begreper)).rules.filter { $0.useInstead == "examples" }
        #expect(rules.count == 4)
        for file in ["AGENTS.md", "README.md"] {
            let hits = AvoidTerms.scan(text: readText(repoRoot.appending(path: file)), file: file, rules: rules)
            #expect(hits.isEmpty, "\(hits.map { "\($0.file):\($0.line):\($0.term)" })")
        }
    }

    @Test func halvferdigTabellKrasjerIkke() {
        #expect(AvoidTerms.parseTable("## Unngå (_Avoid_)\n| Unngå | Bruk i stedet |") == nil)
        #expect(AvoidTerms.parseTable("## Unngå (_Avoid_)\n| Unngå | Bruk i stedet |\nTekst etter.") == nil)
        #expect(AvoidTerms.parseTable("## Unngå (_Avoid_)\n| Unngå | Bruk |\n| :--- | :--- |")?.rules == [])
    }

    @Test func treffOgIkkeTreff() throws {
        let table = try #require(AvoidTerms.parseTable(Self.begreper))
        let text = """
        Dette lag er tvetydig.
        kontroll-lag og 5-lags modell er greit.
        Ordet «lag» omtales bare her.
        Kode: `lag` og [lenke](docs/lag.md) og https://x.no/lag teller ikke.
        <!-- lag i kommentar -->
        ```
        lag i kodeblokk
        ```
        En Myk  Port er ikke lov, heller ikke HALVHARD.
        Delvis hard.
        """
        let hits = AvoidTerms.scan(text: text, file: "docs/x.md", rules: table.rules)
        #expect(hits.map { "\($0.line):\($0.term)" } == ["1:lag", "9:halvhard", "9:myk port", "10:delvis hard"])
    }

    @Test func researchUtelatesOgPlanSkannes() throws {
        let repo = try TempRepo.healthy()
        try repo.write("docs/research/kilde.md", "Lag 1–5 er historisk ordlyd.\n")
        try repo.write("docs/notat.md", "Hvert lag har sin port.\n")
        try repo.write("plan/02-x.md", planFile("DEMO-2") + "\nDette er en halvhard regel.\n")
        let r = try repo.scan()
        #expect(r.avoidTerms.map { "\($0.file):\($0.line):\($0.term)" } == ["docs/notat.md:1:lag", "plan/02-x.md:10:halvhard"])
        #expect(r.avoidUnchecked == ["sak", "ticket", "oppgave", "godkjent", "front", "fingeravtrykk", "node", "overgang"])
        #expect(!r.ok)
    }

    @Test func detteRepoetErRent() throws {
        let r = try Scanner.scan(root: repoRoot.path(percentEncoded: false))
        #expect(r.avoidTerms == [])
        // docs/research/ inneholder historiske formuleringer som ellers ville truffet.
        let research = AvoidTerms.scan(text: readText(repoRoot.appending(path: "docs/research/miljoer-og-standarder.md")),
                                       file: "r", rules: AvoidTerms.parseTable(Self.begreper)!.rules)
            + AvoidTerms.scan(text: readText(repoRoot.appending(path: "docs/research/triagering-3-agenter.md")),
                              file: "r", rules: AvoidTerms.parseTable(Self.begreper)!.rules)
        #expect(!research.isEmpty)
    }
}

@Suite("Skanner: profiler fra pool/")
struct ProfileTests {
    let pool = repoRoot.appending(path: "pool").path(percentEncoded: false)

    @Test func profilTabelleneLesesFraPoolen() {
        let profiles = ProfileCheck.profiles(pool: RootedReader(root: pool, base: FileSystemReader()))
        #expect(profiles.map(\.name) == ["fler-agent", "lett", "solo-ux"])
        let lett = profiles.first { $0.name == "lett" }!
        #expect(lett.targets.contains("AGENTS.md"))
        #expect(lett.targets.contains(".claude/skills/verify-node/"))
    }

    @Test func eksplisittProfilGirFunn() throws {
        let repo = try TempRepo.healthy()
        let r = try repo.scan(ScanOptions(pool: pool, profile: "lett"))
        let p = try #require(r.profile)
        #expect(!p.detected)
        #expect(p.missing.contains(".claude/skills/clarify-intent/"))
        #expect(!r.ok)
    }

    @Test func komplettEksplisittProfilErOK() throws {
        let repo = try TempRepo.healthy()
        let lett = ProfileCheck.profiles(pool: RootedReader(root: pool, base: FileSystemReader())).first { $0.name == "lett" }!
        for target in lett.targets where target.hasSuffix("/") {
            try repo.write(target + "SKILL.md", "---\nname: x\n---\n")
        }
        for target in lett.targets where !target.hasSuffix("/") && !FileManager.default.fileExists(atPath: repo.path + "/" + target) {
            try repo.write(target, "#!/bin/sh\nexit 0\n", executable: true)
        }
        let r = try repo.scan(ScanOptions(pool: pool, profile: "lett"))
        #expect(r.profile?.missing == [])
        #expect(r.ok, "\(r.findings) \(r.contractDrift)")
    }

    @Test func gjenkjentProfilPåvirkerIkkeOK() throws {
        let repo = try TempRepo.healthy()
        let r = try repo.scan(ScanOptions(pool: pool))
        #expect(r.profile?.detected == true)
        #expect(r.ok)
    }

    @Test func ukjentProfilOgManglendePool() throws {
        let repo = try TempRepo.healthy()
        #expect(throws: ScanError.unknownProfile("tung", available: ["fler-agent", "lett", "solo-ux"])) {
            try repo.scan(ScanOptions(pool: pool, profile: "tung"))
        }
        #expect(throws: ScanError.noPool(profile: "lett")) {
            try repo.scan(ScanOptions(profile: "lett"))
        }
    }
}
