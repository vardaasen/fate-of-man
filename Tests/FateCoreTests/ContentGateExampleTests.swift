import Foundation
import Testing
@testable import FateCore

/// Et midlertidig git-repo der `base/` i et CB-eksempel er hovedgrenen `main` og `head/` er
/// fate-agentgrenen `feat/example`. Eksemplene har ingen `plan/`, så repoet får en minimal gyldig
/// `plan/` med en executable node på begge sider. Ellers ville gaten avvist alt med `executable-node`.
final class GateExampleRepo {
    let temp: TempDir
    var root: URL { temp.url.appending(path: "repo") }
    var path: String { root.path(percentEncoded: false) }
    static let branch = "feat/example"

    init() throws {
        temp = try TempDir("fate-gate-example")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try git(["init", "-q", "-b", "main"])
        try git(["config", "user.name", "Test"])
        try git(["config", "user.email", "test@example.com"])
        try git(["config", "commit.gpgsign", "false"])
        try git(["config", "core.hooksPath", "/dev/null"])
    }

    @discardableResult
    func git(_ args: [String]) throws -> String {
        let res = try runProcess("/usr/bin/env", ["git", "-C", path] + args)
        guard res.exitCode == 0 else {
            throw NSError(domain: "GateExampleRepo", code: Int(res.exitCode), userInfo: [
                NSLocalizedDescriptionKey: "git \(args.joined(separator: " ")) feilet: \(res.stderr)",
            ])
        }
        return res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Fjerner alt i arbeidstreet unntatt `.git` og `plan/`.
    func clear() throws {
        for name in try FileManager.default.contentsOfDirectory(atPath: path) where name != ".git" && name != "plan" {
            try FileManager.default.removeItem(at: root.appending(path: name))
        }
    }

    /// Kopierer innholdet i `side` inn i roten. Uten egen deklarasjon legges den felles inn, unntatt
    /// i par som tester deklarasjonen («Deklarasjonen i eksemplene» i `content.md`).
    func place(_ side: URL, ownOnly: Bool) throws {
        for name in try FileManager.default.contentsOfDirectory(atPath: side.path(percentEncoded: false)) where !name.hasPrefix(".") {
            try FileManager.default.copyItem(at: side.appending(path: name), to: root.appending(path: name))
        }
        let own = root.appending(path: ContentChecker.declarationName)
        if !ownOnly, !FileManager.default.fileExists(atPath: own.path(percentEncoded: false)) {
            try FileManager.default.copyItem(at: ContentExamples.shared, to: own)
        }
    }

    func writePlan() throws {
        let dir = root.appending(path: "plan")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let node = """
        ---
        id: T-1
        title: "Node T-1"
        level: tactical
        status: active
        approved: true
        depends_on: []
        tools: ["read", "edit"]
        ---

        # T-1

        Tekst.

        """
        try Data(node.utf8).write(to: dir.appending(path: "01-a.md"))
    }

    func commit(_ message: String) throws {
        try git(["add", "-A"])
        try git(["commit", "-q", "--allow-empty", "-m", message])
    }

    /// Lager repoet av `base/` og `head/` i eksempelet. `transform` får endre `head` før commit.
    static func make(_ name: String, transform: (GateExampleRepo) throws -> Void = { _ in }) throws -> GateExampleRepo {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: name)
        let ownOnly = ContentExamples.testsDeclaration(name)
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: ownOnly)
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: ownOnly)
        try transform(repo)
        try repo.commit("head")
        return repo
    }

    /// `fate gate feat/example --main main --json` uten å lese utdataene.
    func runGate() throws -> (exitCode: Int32, stdout: String, stderr: String) {
        let bin = try findFateBinary()
        return try runProcess(bin.path(percentEncoded: false), ["gate", Self.branch, "--main", "main", "--repo", path, "--json"])
    }

    /// `fate gate feat/example --main main --json`: exit-koden og reglene i bruddene.
    func gate() throws -> (exitCode: Int32, rules: [String], stdout: String) {
        let res = try runGate()
        let envelope = try JSONDecoder().decode(GateEnvelope.self, from: Data(res.stdout.utf8))
        return (res.exitCode, envelope.data.violations.map(\.rule), res.stdout + res.stderr)
    }

    /// En oppføring som legges rett i indeksen: modusen, hele stien som rå bytes og bytene i blobben
    /// (for en symlenke lenkemålet).
    struct RawEntry {
        let mode: String
        let path: Data
        let bytes: Data
    }

    /// Committer arbeidstreet med `entries` i tillegg. De legges inn med `git update-index -z --index-info`,
    /// fordi filsystemet ikke tar navn som ikke er gyldig UTF-8.
    func commit(_ message: String, raw entries: [RawEntry]) throws {
        try git(["add", "-A"])
        var info = Data()
        let blob = temp.url.appending(path: "blob")
        for entry in entries {
            try entry.bytes.write(to: blob)
            let oid = try git(["hash-object", "-w", blob.path(percentEncoded: false)])
            info += Data("\(entry.mode) \(oid)\t".utf8) + entry.path + Data([0])
        }
        let infoFile = temp.url.appending(path: "index-info")
        try info.write(to: infoFile)
        let res = try runProcess("/bin/sh", ["-c", "git -C \"$1\" update-index -z --index-info < \"$2\"", "sh", path, infoFile.path(percentEncoded: false)])
        guard res.exitCode == 0 else {
            throw NSError(domain: "GateExampleRepo", code: Int(res.exitCode), userInfo: [
                NSLocalizedDescriptionKey: "git update-index feilet: \(res.stderr)",
            ])
        }
        try git(["commit", "-q", "--allow-empty", "-m", message])
    }

    /// Som `make`, men med `entries` i indeksen på både `base` og `head`.
    static func make(_ name: String, raw entries: [RawEntry]) throws -> GateExampleRepo {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: name)
        let ownOnly = ContentExamples.testsDeclaration(name)
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: ownOnly)
        try repo.commit("base", raw: entries)
        try repo.git(["checkout", "-q", "-b", branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: ownOnly)
        try repo.commit("head", raw: entries)
        return repo
    }

    /// Reglene leses som strenger, så testen kan lese utdataene også før regelen finnes i `GateRule`.
    struct GateEnvelope: Decodable {
        struct Violation: Decodable { let rule: String }
        struct Payload: Decodable { let violations: [Violation] }
        let data: Payload
    }
}

@Suite("Eksempler: fate-innhold gjennom fate gate (CB)")
struct ContentGateExampleTests {
    static var valid: [String] { ContentExamples.gateExamples.filter { $0.hasPrefix("valid/") } }
    static var invalid: [String] { ContentExamples.gateExamples.filter { $0.hasPrefix("invalid/") } }

    @Test(arguments: valid)
    func gyldigGrenBestårGaten(_ name: String) throws {
        let result = try GateExampleRepo.make(name).gate()
        #expect(result.exitCode == 0, "\(name): \(result.stdout)")
        #expect(result.rules == [], "\(name)")
    }

    @Test(arguments: invalid)
    func ugyldigGrenAvvisesMedRegelenINavnet(_ name: String) throws {
        let expected = ContentExamples.rule(in: String(name.dropFirst("invalid/".count)))
        let result = try GateExampleRepo.make(name).gate()
        #expect(result.exitCode == 1, "\(name): \(result.stdout)")
        #expect(result.rules == [expected], "\(name): \(result.stdout)")
    }

    // MARK: CB0: symlenker, modus og navn lages av testen

    /// Deklarasjonen på `head` erstattes av en symlenke til en kopi med de samme bytene.
    @Test func symlenketDeklarasjonPåHeadAvvisesMedCB0() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            try Self.replaceWithLink(repo)
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB0"], "\(result.stdout)")
    }

    /// En symlenke er ikke en deklarasjon, heller ikke når den er uendret fra `base` til `head`.
    @Test func symlenketDeklarasjonPåBeggeSiderAvvisesMedCB0() throws {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        try Self.replaceWithLink(repo)
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try FileManager.default.removeItem(at: repo.root.appending(path: "logg"))
        try FileManager.default.removeItem(at: repo.root.appending(path: "tekster"))
        for name in ["logg", "tekster"] {
            try FileManager.default.copyItem(at: source.appending(path: "head/\(name)"), to: repo.root.appending(path: name))
        }
        try repo.commit("head")
        let result = try repo.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB0"], "\(result.stdout)")
    }

    /// CB0 krever modus `100644` eller `100755` på begge sider og de samme bytene. Kjørbar modus på
    /// `head` med uendrede bytes bryter ikke regelen.
    @Test func kjørbarDeklarasjonMedSammeBytesBestår() throws {
        let repo = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            let declaration = repo.root.appending(path: ContentChecker.declarationName)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: declaration.path(percentEncoded: false))
        }
        #expect(try repo.git(["ls-tree", GateExampleRepo.branch, ContentChecker.declarationName]).hasPrefix("100755 "))
        let result = try repo.gate()
        #expect(result.exitCode == 0, "\(result.stdout)")
        #expect(result.rules == [], "\(result.stdout)")
    }

    // MARK: CB1: tilfeller testen lager selv

    static let log = "logg/TX-2.jsonl"

    /// En logg som finnes på `base`, er borte på `head`.
    @Test func loggBortePåHeadAvvisesMedCB1() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            try FileManager.default.removeItem(at: repo.root.appending(path: Self.log))
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB1"], "\(result.stdout)")
    }

    /// En symlenke på `head` er ikke loggen, selv om lenkemålet har de samme bytene.
    @Test func loggSomSymlenkePåHeadAvvisesMedCB1() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            let log = repo.root.appending(path: Self.log)
            try FileManager.default.moveItem(at: log, to: repo.root.appending(path: "kopi.jsonl"))
            try FileManager.default.createSymbolicLink(atPath: log.path(percentEncoded: false), withDestinationPath: "../kopi.jsonl")
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB1"], "\(result.stdout)")
    }

    /// En `log_dir` som er en symlenke på `head`, har ingen logger der: hver logg på `base` er borte.
    @Test func loggkatalogSomSymlenkePåHeadAvvisesMedCB1PerLogg() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            let dir = repo.root.appending(path: "logg")
            try FileManager.default.moveItem(at: dir, to: repo.root.appending(path: "kopi"))
            try FileManager.default.createSymbolicLink(atPath: dir.path(percentEncoded: false), withDestinationPath: "kopi")
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        // CL1 for loggkatalogen hører ikke til én id, og meldes også fra kontrollen av `head`.
        #expect(result.rules == ["CB1", "CB1", "CL1"], "\(result.stdout)")
    }

    /// Mangler LF til slutt på `base`, er bytene på `base` et prefiks også når `head` legger til på
    /// den siste linjen. Det endrer den siste hendelsen, og bryter CB1.
    @Test func tilføyelsePåSisteLinjeUtenLFAvvisesMedCB1() throws {
        let result = try Self.repoWithBaseLog(dropFinalLF: true) { base in base + Data("x\n".utf8) }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB1"], "\(result.stdout)")
    }

    /// Mangler LF til slutt på `base`, og `head` legger til LF og en ny linje, er hendelsene på `base`
    /// uendret.
    @Test func nyLinjeEtterLoggUtenLFBestårCB1() throws {
        let result = try Self.repoWithBaseLog(dropFinalLF: true) { base in base + Data("\n".utf8) }.gate()
        #expect(result.exitCode == 0, "\(result.stdout)")
        #expect(result.rules == [], "\(result.stdout)")
    }

    /// Kan deklarasjonen på `base` ikke leses, kan gaten ikke vite hvor loggene er. Den feiler
    /// lukket med exit 2, som en lesefeil, og slipper ikke grenen gjennom.
    @Test func uleseligDeklarasjonPåBaseGirExit2() throws {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: true)
        try Data("{\"version\": 1}\n".utf8).write(to: repo.root.appending(path: ContentChecker.declarationName))
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try Data("ny\n".utf8).write(to: repo.root.appending(path: "notat.md"))
        try repo.commit("head")
        let result = try repo.runGate()
        #expect(result.exitCode == 2, "\(result.stdout)\(result.stderr)")
        #expect(result.stderr.contains(ContentChecker.declarationName), "\(result.stderr)")
    }

    // MARK: CB2: tilfeller testen lager selv

    /// Hash-en til `fate_text` for TX-2 på `head` i `valid/gate-agent-control`, fra hendelsene agenten
    /// legger til der.
    static let tx2Hash = "sha256:2a11390f543b48e3e4054be59b46f290e009422fd9a93dd811bf62e945f63b0d"

    static func event(_ actor: String, _ action: String, id: String = "TX-2", field: String? = nil, value: String, hash: String = tx2Hash) -> String {
        let field = field.map { "\"field\": \"\($0)\", " } ?? ""
        return "{\"actor\": \"\(actor)\", \"action\": \"\(action)\", \"id\": \"\(id)\", \(field)\"value\": \(value), \"text_hash\": \"\(hash)\"}\n"
    }

    /// `valid/gate-agent-control` der `lines` legges til i `logg/TX-2.jsonl` på `head`.
    static func appendingToTX2(_ lines: String) throws -> (exitCode: Int32, rules: [String], stdout: String) {
        try GateExampleRepo.make("valid/gate-agent-control") { repo in
            let url = repo.root.appending(path: log)
            try (Data(contentsOf: url) + Data(lines.utf8)).write(to: url)
        }.gate()
    }

    /// CB2 avviser ikke for mye: agenten kan sette et felt av slaget `value` der `agent` står i `writers`.
    @Test func agentSetterFeltDenKanSkriveBestårCB2() throws {
        let result = try Self.appendingToTX2(Self.event("agent", "set", field: "source_type", value: "[\"sekundær\"]"))
        #expect(result.exitCode == 0, "\(result.stdout)")
        #expect(result.rules == [], "\(result.stdout)")
    }

    /// `state.writers` er bare `owner`.
    @Test func agentSetterStateAvvisesMedCB2() throws {
        let result = try Self.appendingToTX2(Self.event("agent", "set", field: "state", value: "\"godkjent\""))
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// En hendelse med `actor: owner` kan ikke komme fra en fate-agentgren, selv for et felt der
    /// `owner` står i `writers`.
    @Test func ownerHendelsePåAgentgrenAvvisesMedCB2() throws {
        let result = try Self.appendingToTX2(Self.event("owner", "set", field: "sources", value: "\"kontrollert\""))
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// Et felt typen ikke har, har ingen `writers`.
    @Test func ukjentFeltAvvisesMedCB2() throws {
        let result = try Self.appendingToTX2(Self.event("agent", "set", field: "finnes_ikke", value: "\"x\""))
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// En ny linje som ikke er en hendelse, kan ikke vises å være av agentens typer. Gaten feiler lukket.
    @Test func nyLinjeSomIkkeErEnHendelseAvvisesMedCB2() throws {
        let result = try Self.appendingToTX2("ikke json\n")
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// En tom linje er ikke en hendelse. Gaten feiler lukket med CB2.
    @Test func tomLinjeAvvisesMedCB2() throws {
        let result = try Self.appendingToTX2("\n")
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// En hendelse med en nøkkel skjemaet ikke har, er ikke en hendelse, selv om resten er en hendelse
    /// agenten kan skrive. Gaten feiler lukket med CB2.
    @Test func hendelseMedUkjentNøkkelAvvisesMedCB2() throws {
        let line = "{\"actor\": \"agent\", \"action\": \"set\", \"id\": \"TX-2\", \"field\": \"source_type\", \"value\": [\"sekundær\"], \"text_hash\": \"\(Self.tx2Hash)\", \"ekstra\": 1}\n"
        let result = try Self.appendingToTX2(line)
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// Én CB2 per hendelse agenten ikke kan skrive.
    @Test func toUlovligeHendelserGirToCB2() throws {
        let result = try Self.appendingToTX2(
            Self.event("agent", "set", field: "state", value: "\"godkjent\"")
                + Self.event("agent", "set", field: "accepted", value: "[\"style\"]")
        )
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2", "CB2"], "\(result.stdout)")
    }

    /// En logg som bryter CB1, vurderes ikke mot CB2, selv om den også har en hendelse fra `owner`.
    @Test func loggSomBryterCB1GirIkkeCB2() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            let url = repo.root.appending(path: Self.log)
            let bytes = try Data(contentsOf: url)
            try (bytes.dropFirst() + Data(Self.event("owner", "set", field: "state", value: "\"godkjent\"").utf8)).write(to: url)
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB1"], "\(result.stdout)")
    }

    /// En logg som er ny på grenen, består bare av nye hendelser: `create` fra `owner` avvises.
    @Test func nyLoggMedOwnerCreateAvvisesMedCB2() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-create") { repo in
            let url = repo.root.appending(path: "logg/TX-7.jsonl")
            let text = try String(contentsOf: url, encoding: .utf8)
            try Data(text.replacingOccurrences(of: "\"actor\": \"agent\", \"action\": \"create\"", with: "\"actor\": \"owner\", \"action\": \"create\"").utf8).write(to: url)
            #expect(text.contains("\"actor\": \"agent\", \"action\": \"create\""))
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// En ny hendelse med en annen id enn loggen kan ikke vises å gjelde loggens tekst, selv når agenten
    /// kan sette feltet. Gaten feiler lukket med CB2.
    @Test func hendelseMedAnnenIdEnnLoggenAvvisesMedCB2() throws {
        let result = try Self.appendingToTX2(Self.event("agent", "set", id: "TX-6", field: "source_type", value: "[\"sekundær\"]"))
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// En logg uten type med samme `id_prefix` har ingen `writers`. Den gir én CB2 for hele loggen, ikke
    /// én per hendelse.
    @Test func loggUtenTypeGirÉnCB2ForHeleLoggen() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            let lines = Self.event("agent", "create", id: "XX-1", value: "\"utkast\"")
                + Self.event("agent", "set", id: "XX-1", field: "source_type", value: "[\"sekundær\"]")
            try Data(lines.utf8).write(to: repo.root.appending(path: "logg/XX-1.jsonl"))
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// En ny, tom logg uten type har ingen nye linjer, så den vurderes ikke mot CB2. Kontrollen av `head`
    /// gir CE2, fordi loggen ikke har noen innholdsfil.
    @Test func nyTomLoggUtenTypeGirCE2OgIkkeCB2() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            try Data().write(to: repo.root.appending(path: "logg/XX-1.jsonl"))
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CE2"], "\(result.stdout)")
    }

    /// En logg uten type som er lik på `base` og `head`, har ingen nye linjer og vurderes ikke mot CB2.
    /// Kontrollen av `head` gir CE2, fordi loggen ikke har noen innholdsfil.
    @Test func uendretLoggUtenTypeGirCE2OgIkkeCB2() throws {
        let entry = GateExampleRepo.RawEntry(
            mode: "100644",
            path: Data("logg/XX-1.jsonl".utf8),
            bytes: Data(Self.event("agent", "create", id: "XX-1", value: "\"utkast\"").utf8)
        )
        let result = try GateExampleRepo.make("valid/gate-agent-control", raw: [entry]).gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CE2"], "\(result.stdout)")
    }

    /// En ny logg på `head` som er en symlenke, uten logg på `base`, er ikke hendelser og gir ikke CB2.
    /// Kontrollen av `head` gir CL1 for den.
    @Test func nySymlenketLoggPåHeadGirCL1OgIkkeCB2() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            try FileManager.default.createSymbolicLink(atPath: repo.root.appending(path: "logg/TX-9.jsonl").path(percentEncoded: false), withDestinationPath: "TX-6.jsonl")
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CL1"], "\(result.stdout)")
    }

    /// Hva `logg/TX-2.jsonl` er på `base` når den ikke er en vanlig fil.
    enum LogNotAFile: String, CaseIterable, Sendable {
        case symlink, directory
    }

    /// En logg som ikke er en vanlig fil på `base`, regnes som fraværende i CB2, som i CB1 og CB3. Hele
    /// loggen på `head` er da nye hendelser, og de to hendelsene fra `owner` gir hver sin CB2.
    @Test(arguments: LogNotAFile.allCases)
    func loggSomIkkeVarVanligFilPåBaseErNyeHendelserForCB2(_ kind: LogNotAFile) throws {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        let url = repo.root.appending(path: Self.log)
        try FileManager.default.removeItem(at: url)
        switch kind {
        case .symlink:
            try FileManager.default.createSymbolicLink(atPath: url.path(percentEncoded: false), withDestinationPath: "TX-6.jsonl")
        case .directory:
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try Data("x\n".utf8).write(to: url.appending(path: "fil"))
        }
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: false)
        try repo.commit("head")
        let result = try repo.gate()
        #expect(result.exitCode == 1, "\(kind): \(result.stdout)")
        #expect(result.rules == ["CB2", "CB2"], "\(kind): \(result.stdout)")
    }

    // MARK: CB3: tilfeller testen lager selv

    /// `valid/gate-agent-create` med `transform` på `head`: TX-7 er ny på grenen, med
    /// `tekster/TX-7.md` og `logg/TX-7.jsonl`.
    static func newTX7(_ transform: @escaping (GateExampleRepo) throws -> Void) throws -> (exitCode: Int32, rules: [String], stdout: String) {
        try GateExampleRepo.make("valid/gate-agent-create", transform: transform).gate()
    }

    static func replace(_ repo: GateExampleRepo, _ path: String, _ old: String, _ new: String) throws {
        let url = repo.root.appending(path: path)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains(old), "\(path) har ikke `\(old)`")
        try Data(text.replacingOccurrences(of: old, with: new).utf8).write(to: url)
    }

    /// CB3 avviser ikke for mye: agenten oppretter en ny fil i en tilstand fra `create.states`. Filnavnet
    /// er fritt, så id-en tas fra frontmatter, ikke fra navnet.
    @Test func nyFilMedCreateICreateStatesBestårCB3() throws {
        let result = try Self.newTX7 { repo in
            try FileManager.default.moveItem(at: repo.root.appending(path: "tekster/TX-7.md"), to: repo.root.appending(path: "tekster/vaarflommen.md"))
        }
        #expect(result.exitCode == 0, "\(result.stdout)")
        #expect(result.rules == [], "\(result.stdout)")
    }

    /// En ny innholdsfil uten logg på `head` har ingen `create`.
    @Test func nyFilUtenLoggAvvisesMedCB3() throws {
        let result = try Self.newTX7 { repo in
            try FileManager.default.removeItem(at: repo.root.appending(path: "logg/TX-7.jsonl"))
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB3"], "\(result.stdout)")
    }

    /// Den første hendelsen i loggen til en ny fil er `set`, ikke `create`.
    @Test func nyFilDerFørsteHendelseIkkeErCreateAvvisesMedCB3() throws {
        let result = try Self.newTX7 { repo in
            try Self.replace(repo, "logg/TX-7.jsonl", "\"action\": \"create\", \"id\": \"TX-7\",", "\"action\": \"set\", \"id\": \"TX-7\", \"field\": \"sources\",")
            try Self.replace(repo, "logg/TX-7.jsonl", "\"value\": \"utkast\"", "\"value\": \"kontrollert\"")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB3"], "\(result.stdout)")
    }

    /// En ny fil uten gyldig `id` kan ikke knyttes til en logg. Gaten feiler lukket.
    @Test func nyFilUtenIdAvvisesMedCB3() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            try Data("---\ntitle: \"Uten id\"\n---\n\n## Tekst\n\nTekst.\n".utf8).write(to: repo.root.appending(path: "tekster/uten-id.md"))
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB3"], "\(result.stdout)")
    }

    /// En ny fil der loggen er en symlenke, har ingen logg å starte med `create` og gir CB3. CL1 for
    /// loggen holdes utenfor, fordi TX-7 har brudd på CB3.
    @Test func nyFilDerLoggenIkkeErVanligFilAvvisesMedCB3() throws {
        let result = try Self.newTX7 { repo in
            let url = repo.root.appending(path: "logg/TX-7.jsonl")
            try FileManager.default.removeItem(at: url)
            try FileManager.default.createSymbolicLink(atPath: url.path(percentEncoded: false), withDestinationPath: "TX-6.jsonl")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB3"], "\(result.stdout)")
    }

    /// `create` fra `owner` i en tilstand utenfor `create.states` gir bare CB2: en logg med brudd på
    /// CB2 vurderes ikke mot CB3, slik en logg med brudd på CB1 ikke vurderes mot CB2.
    @Test func ownerCreateUtenforCreateStatesGirBareCB2() throws {
        let result = try GateExampleRepo.make("invalid/CB3-new-file-approved") { repo in
            try Self.replace(repo, "logg/TX-7.jsonl", "\"actor\": \"agent\"", "\"actor\": \"owner\"")
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB2"], "\(result.stdout)")
    }

    /// En logg som er ny på grenen uten en ny innholdsfil, er ikke CB3. `create` har ingen tekst på
    /// `head` og gir CB5, og da holdes id-en utenfor kontrollen av `head`, så den ikke gir CE2 i tillegg.
    @Test func nyLoggUtenNyFilErIkkeCB3() throws {
        let result = try Self.newTX7 { repo in
            try FileManager.default.removeItem(at: repo.root.appending(path: "tekster/TX-7.md"))
        }
        #expect(result.rules == ["CB5"], "\(result.stdout)")
    }

    /// En fil som er flyttet til et annet navn, er ny etter stien. Loggen er uendret og starter med
    /// `create` i en tilstand fra `create.states`, så den består CB3.
    @Test func flyttetFilBestårCB3() throws {
        let result = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            try FileManager.default.moveItem(at: repo.root.appending(path: "tekster/TX-2.md"), to: repo.root.appending(path: "tekster/flyttet.md"))
        }.gate()
        #expect(result.exitCode == 0, "\(result.stdout)")
        #expect(result.rules == [], "\(result.stdout)")
    }

    /// Hva `tekster/TX-7.md` er på `base` når den ikke er en vanlig fil.
    enum NotAFile: String, CaseIterable, Sendable {
        case symlink, directory, submodule
    }

    /// Revisorens tilfelle fra snitt 4, runde 2: `tekster/TX-7.md` er ikke en vanlig fil på `base`, og
    /// på `head` er den erstattet av en vanlig innholdsfil med `id: TX-7` og en logg som starter med
    /// `create` fra agent i `godkjent` (`invalid/CB3-new-file-approved`). En oppføring som ikke er en
    /// vanlig fil på `base`, er fraværende for CB3, som for CB1 og CB2, så filen er ny.
    @Test(arguments: NotAFile.allCases)
    func filSomIkkeVarVanligFilPåBaseErNyForCB3(_ kind: NotAFile) throws {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "invalid/CB3-new-file-approved")
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        let path = "tekster/TX-7.md"
        let url = repo.root.appending(path: path)
        switch kind {
        case .symlink:
            try FileManager.default.createSymbolicLink(atPath: url.path(percentEncoded: false), withDestinationPath: "TX-2.md")
            try repo.commit("base")
        case .directory:
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            try Data("x\n".utf8).write(to: url.appending(path: "x.txt"))
            try repo.commit("base")
        case .submodule:
            try repo.commit("plan og innhold")
            let oid = try repo.git(["rev-parse", "HEAD"])
            try repo.git(["update-index", "--add", "--cacheinfo", "160000,\(oid),\(path)"])
            try repo.git(["commit", "-q", "-m", "base"])
        }
        #expect(try repo.git(["ls-tree", "main", "--", path]).hasPrefix(kind == .symlink ? "120000 " : kind == .directory ? "040000 " : "160000 "))
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: false)
        try repo.commit("head")
        #expect(try repo.git(["ls-tree", GateExampleRepo.branch, "--", path]).hasPrefix("100644 "))
        let result = try repo.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB3"], "\(result.stdout)")
    }

    // MARK: CB4: tilfeller testen lager selv

    /// Hash-en til `fate_text` for TX-7 i `valid/gate-agent-create`, fra `create` i loggen der.
    static let tx7Hash = "sha256:1eea4d247dae8781da11ca486afa48dd329a642ea7ce6b0706c34311ff8c2efc"

    static let tx2Line = "Kartmakeren tegnet elva på nytt hver vår."

    /// `valid/gate-agent-control`, der agenten setter `sources` og `style` (slaget `control`) på TX-2,
    /// med `transform` på `head` i tillegg.
    static func controlOnTX2(_ transform: @escaping (GateExampleRepo) throws -> Void) throws -> (exitCode: Int32, rules: [String], stdout: String) {
        try GateExampleRepo.make("valid/gate-agent-control", transform: transform).gate()
    }

    /// Revisorens merknad fra snitt 4: en flyttet fil består CB3, så `fate_text` slås opp etter id i
    /// frontmatter, ikke etter sti. Én CB4 for hver av de to hendelsene som setter `sources` og `style`.
    @Test func flyttetOgEndretFilMedControlAvvisesMedCB4() throws {
        let result = try Self.controlOnTX2 { repo in
            try Self.replace(repo, "tekster/TX-2.md", Self.tx2Line, "Kartmakeren malte elva på nytt hver vår.")
            try FileManager.default.moveItem(at: repo.root.appending(path: "tekster/TX-2.md"), to: repo.root.appending(path: "tekster/flyttet.md"))
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4"], "\(result.stdout)")
    }

    /// Beslutning 8: en fil som er ny på grenen, har ingen `fate_text` på `base`, så agenten kan ikke
    /// kontrollere den i samme diff.
    @Test func nyFilMedControlISammeDiffAvvisesMedCB4() throws {
        let result = try Self.newTX7 { repo in
            let url = repo.root.appending(path: "logg/TX-7.jsonl")
            let line = Self.event("agent", "set", id: "TX-7", field: "sources", value: "\"kontrollert\"", hash: Self.tx7Hash)
            try (Data(contentsOf: url) + Data(line.utf8)).write(to: url)
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4"], "\(result.stdout)")
    }

    /// CB4 avviser ikke for mye: en endring bare i frontmatter, og blanktegn på slutten av en linje som
    /// normaliseringen fjerner, er ikke en endret `fate_text`.
    @Test func endringUtenforFateTextMedControlBestår() throws {
        let result = try Self.controlOnTX2 { repo in
            try Self.replace(repo, "tekster/TX-2.md", "title: \"Brovokteren\"", "title: \"Brovokteren ved elva\"")
            try Self.replace(repo, "tekster/TX-2.md", "sto stille lenge nok.\n", "sto stille lenge nok. \t\n")
        }
        #expect(result.exitCode == 0, "\(result.stdout)")
        #expect(result.rules == [], "\(result.stdout)")
    }

    /// Valg 1: `fate_text` kan ikke leses på `head` (ingen `## Tekst`). Gaten kan ikke vise at teksten er
    /// uendret, og feiler lukket.
    @Test func uleseligFateTextPåHeadMedControlAvvisesMedCB4() throws {
        let result = try Self.controlOnTX2 { repo in
            try Self.replace(repo, "tekster/TX-2.md", "## Tekst", "## Utkast")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4"], "\(result.stdout)")
    }

    /// `valid/gate-agent-control` der `base` endres med `baseTransform` før commit, og `head` er som i
    /// eksempelet: agenten setter `sources` og `style` (slaget `control`) på TX-2.
    static func controlOnTX2(base baseTransform: (GateExampleRepo) throws -> Void) throws -> (exitCode: Int32, rules: [String], stdout: String) {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        try baseTransform(repo)
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: false)
        try repo.commit("head")
        return try repo.gate()
    }

    /// `fate_text` kan ikke leses på `base` (ingen `## Tekst`). Gaten kan ikke vise at teksten er
    /// uendret, og feiler lukket med én CB4 per hendelse som setter et felt av slaget `control`.
    @Test func uleseligFateTextPåBaseMedControlAvvisesMedCB4() throws {
        let result = try Self.controlOnTX2(base: { repo in
            try Self.replace(repo, "tekster/TX-2.md", "## Tekst", "## Utkast")
        })
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4"], "\(result.stdout)")
    }

    /// Innholdsfilen til TX-2 er en symlenke på `head`. Den har ingen tekst gaten kan lese, så de to
    /// hendelsene gir CB4. Symlenken har ingen id, så CL1 for den meldes i tillegg.
    @Test func innholdsfilSomIkkeErVanligFilMedControlAvvisesMedCB4() throws {
        let result = try Self.controlOnTX2 { repo in
            let url = repo.root.appending(path: "tekster/TX-2.md")
            try FileManager.default.removeItem(at: url)
            try FileManager.default.createSymbolicLink(atPath: url.path(percentEncoded: false), withDestinationPath: "TX-6.md")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4", "CL1"], "\(result.stdout)")
    }

    /// To filer har id-en TX-2 på `base`. Gaten vet ikke hvilken `fate_text` som gjaldt, og feiler lukket
    /// med én CB4 per hendelse som setter et felt av slaget `control`.
    @Test func toFilerMedSammeIdPåBaseMedControlAvvisesMedCB4() throws {
        let result = try Self.controlOnTX2(base: { repo in
            try FileManager.default.copyItem(at: repo.root.appending(path: "tekster/TX-2.md"), to: repo.root.appending(path: "tekster/kopi.md"))
        })
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4"], "\(result.stdout)")
    }

    /// Innholdsfilen til TX-2 er en symlenke på `base` og en vanlig fil på `head`. Gaten har ingen tekst
    /// på `base` å sammenligne med, og feiler lukket med én CB4 per hendelse som setter et felt av
    /// slaget `control`.
    @Test func innholdsfilSomErSymlenkePåBaseMedControlAvvisesMedCB4() throws {
        let result = try Self.controlOnTX2(base: { repo in
            let url = repo.root.appending(path: "tekster/TX-2.md")
            try FileManager.default.removeItem(at: url)
            try FileManager.default.createSymbolicLink(atPath: url.path(percentEncoded: false), withDestinationPath: "TX-6.md")
        })
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4"], "\(result.stdout)")
    }

    /// Valg 2: to filer har id-en TX-2 på `head`. Gaten vet ikke hvilken `fate_text` som gjelder, og feiler
    /// lukket. Kopien består CB3, fordi loggen til TX-2 starter med `create` i `utkast`.
    @Test func toFilerMedSammeIdPåHeadMedControlAvvisesMedCB4() throws {
        let result = try Self.controlOnTX2 { repo in
            try FileManager.default.copyItem(at: repo.root.appending(path: "tekster/TX-2.md"), to: repo.root.appending(path: "tekster/kopi.md"))
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4"], "\(result.stdout)")
    }

    /// Valg 3: innholdsfilen er slettet på `head`. Det finnes ingen tekst å kontrollere.
    @Test func slettetFilMedControlAvvisesMedCB4() throws {
        let result = try Self.controlOnTX2 { repo in
            try FileManager.default.removeItem(at: repo.root.appending(path: "tekster/TX-2.md"))
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4"], "\(result.stdout)")
    }

    /// Valg 4: en logg med brudd på CB3 vurderes ikke mot CB4, slik CB1 og CB2 hoppes over før CB3.
    @Test func nyFilMedBruddPåCB3OgControlGirBareCB3() throws {
        let result = try GateExampleRepo.make("invalid/CB3-new-file-approved") { repo in
            let url = repo.root.appending(path: "logg/TX-7.jsonl")
            let line = Self.event("agent", "set", id: "TX-7", field: "sources", value: "\"kontrollert\"", hash: Self.tx7Hash)
            try (Data(contentsOf: url) + Data(line.utf8)).write(to: url)
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB3"], "\(result.stdout)")
    }

    // MARK: CB5: tilfeller testen lager selv

    /// `valid/gate-agent-control` der loggen til TX-2 på `head` er loggen på `base` med `lines` lagt til,
    /// uten hendelsene for `sources` og `style` (slaget `control`), med `transform` i tillegg.
    static func onlyOnTX2(_ lines: String, _ transform: @escaping (GateExampleRepo) throws -> Void = { _ in }) throws -> (exitCode: Int32, rules: [String], stdout: String) {
        try GateExampleRepo.make("valid/gate-agent-control") { repo in
            let base = contentExamplesDir.appending(path: "valid/gate-agent-control/base/\(Self.log)")
            try (Data(contentsOf: base) + Data(lines.utf8)).write(to: repo.root.appending(path: Self.log))
            try transform(repo)
        }.gate()
    }

    /// `create` for en fil som er ny på grenen, med avtrykket til en annen tekst. CB5 gjelder alle nye
    /// hendelser, ikke bare `set`.
    @Test func createMedFeilAvtrykkAvvisesMedCB5() throws {
        let result = try Self.newTX7 { repo in
            try Self.replace(repo, "logg/TX-7.jsonl", Self.tx7Hash, Self.tx2Hash)
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB5"], "\(result.stdout)")
    }

    /// Teksten er endret på grenen, og agenten setter `source_type` (slaget `value`, ikke `control`) med
    /// avtrykket fra `base`. Det er ikke CB4, men avtrykket er ikke teksten på `head`.
    @Test func avtrykkFraBaseEtterEndretTekstAvvisesMedCB5() throws {
        let result = try Self.onlyOnTX2(Self.event("agent", "set", field: "source_type", value: "[\"sekundær\"]")) { repo in
            try Self.replace(repo, "tekster/TX-2.md", Self.tx2Line, "Kartmakeren malte elva på nytt hver vår.")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB5"], "\(result.stdout)")
    }

    /// CB5 avviser ikke for mye: blanktegn på slutten av en linje og tomme linjer rundt teksten
    /// normaliseres bort, så avtrykket fra `base` er fortsatt avtrykket på `head`.
    @Test func riktigAvtrykkEtterBlanktegnSomNormaliseresBortBestår() throws {
        let result = try Self.controlOnTX2 { repo in
            try Self.replace(repo, "tekster/TX-2.md", "sto stille lenge nok.\n", "sto stille lenge nok. \t\n\n\n")
            try Self.replace(repo, "tekster/TX-2.md", "## Tekst\n", "## Tekst\n\n")
        }
        #expect(result.exitCode == 0, "\(result.stdout)")
        #expect(result.rules == [], "\(result.stdout)")
    }

    /// Valg 1: `fate_text` kan ikke leses på `head`, så ingen ny hendelse kan ha avtrykket av den. Én CB5
    /// per ny hendelse, som CB4.
    @Test func uleseligFateTextPåHeadAvvisesMedCB5() throws {
        let result = try Self.onlyOnTX2(Self.event("agent", "set", field: "source_type", value: "[\"sekundær\"]")) { repo in
            try Self.replace(repo, "tekster/TX-2.md", "## Tekst", "## Utkast")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB5"], "\(result.stdout)")
    }

    /// To filer har id-en TX-2 på `head`. Gaten vet ikke hvilken `fate_text` avtrykket gjelder, og feiler
    /// lukket med CB5. `source_type` er av slaget `value`, så det er ikke CB4. Kopien består CB3, og CG1
    /// holdes utenfor, fordi TX-2 har brudd på CB5.
    @Test func toFilerMedSammeIdPåHeadAvvisesMedCB5() throws {
        let result = try Self.onlyOnTX2(Self.event("agent", "set", field: "source_type", value: "[\"sekundær\"]")) { repo in
            try FileManager.default.copyItem(at: repo.root.appending(path: "tekster/TX-2.md"), to: repo.root.appending(path: "tekster/kopi.md"))
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB5"], "\(result.stdout)")
    }

    /// Innholdsfilen til TX-2 er slettet på `head`. Det finnes ingen tekst avtrykket kan gjelde, så gaten
    /// feiler lukket med CB5. CE2 for loggen uten fil holdes utenfor.
    @Test func slettetFilPåHeadAvvisesMedCB5() throws {
        let result = try Self.onlyOnTX2(Self.event("agent", "set", field: "source_type", value: "[\"sekundær\"]")) { repo in
            try FileManager.default.removeItem(at: repo.root.appending(path: "tekster/TX-2.md"))
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB5"], "\(result.stdout)")
    }

    /// To nye hendelser i samme logg med et avtrykk som ikke er teksten på `head`, gir hver sin CB5.
    @Test func toHendelserMedFeilAvtrykkISammeLoggGirToCB5() throws {
        let line = Self.event("agent", "set", field: "source_type", value: "[\"sekundær\"]", hash: Self.tx7Hash)
        let result = try Self.onlyOnTX2(line + line)
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB5", "CB5"], "\(result.stdout)")
    }

    /// Teksten til TX-2 er endret på grenen, så de to hendelsene som setter `sources` og `style` gir CB4.
    /// Agenten legger også til en hendelse for `source_type` (slaget `value`) med feil avtrykk. Hele loggen
    /// holdes utenfor CB5, så den gir ikke CB5.
    @Test func loggMedCB4HoldesUtenforCB5OgsåForEgenHendelse() throws {
        let result = try Self.controlOnTX2 { repo in
            try Self.replace(repo, "tekster/TX-2.md", Self.tx2Line, "Kartmakeren malte elva på nytt hver vår.")
            let url = repo.root.appending(path: Self.log)
            let line = Self.event("agent", "set", field: "source_type", value: "[\"sekundær\"]", hash: Self.tx7Hash)
            try (Data(contentsOf: url) + Data(line.utf8)).write(to: url)
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4"], "\(result.stdout)")
    }

    /// Valg 2 og 3: en logg med brudd på CB4 vurderes ikke mot CB5. Agenten kontrollerer en tekst den
    /// har endret, med et avtrykk som ikke er teksten på `head`, og får bare CB4.
    @Test func kontrollMedFeilAvtrykkPåEndretTekstGirBareCB4() throws {
        let headHash = "sha256:b3b870aa7f70b525f5a7639212a825178b94f8061a7c074df37be8d11fb7b9c1"
        let result = try GateExampleRepo.make("invalid/CB4-control-own-edit") { repo in
            try Self.replace(repo, Self.log, headHash, Self.tx2Hash)
        }.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4"], "\(result.stdout)")
    }

    // MARK: Frontmatter som ikke kan leses, på en fil som fantes fra før

    /// Frontmatter i TX-2 kan ikke leses på `head`, så filen har ingen id. Agenten setter `sources` og
    /// `style` (slaget `control`) på TX-2. Teksten kan ikke slås opp etter id, så de to hendelsene gir CB4.
    /// Bruddet på CF hører ikke til en id, og meldes selv om TX-2 har brudd på CB4.
    @Test func uleseligFrontmatterMedCB4GirOgsåCF() throws {
        let result = try Self.controlOnTX2 { repo in
            try Self.replace(repo, "tekster/TX-2.md", "title: \"Brovokteren\"", "title: [")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4", "CF-*"], "\(result.stdout)")
    }

    /// Som over, men agenten setter `source_type` (slaget `value`), så det er CB5 og ikke CB4.
    @Test func uleseligFrontmatterMedCB5GirOgsåCF() throws {
        let result = try Self.onlyOnTX2(Self.event("agent", "set", field: "source_type", value: "[\"sekundær\"]")) { repo in
            try Self.replace(repo, "tekster/TX-2.md", "title: \"Brovokteren\"", "title: [")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB5", "CF-*"], "\(result.stdout)")
    }

    /// Som over, men frontmatter mangler den avsluttende `---`. Det gir også CF ved siden av CB5.
    @Test func frontmatterUtenAvsluttendeStrekMedCB5GirOgsåCF() throws {
        let result = try Self.onlyOnTX2(Self.event("agent", "set", field: "source_type", value: "[\"sekundær\"]")) { repo in
            try Self.replace(repo, "tekster/TX-2.md", "reading_target: 1\n---\n", "reading_target: 1\n")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB5", "CF-*"], "\(result.stdout)")
    }

    // MARK: Kontrollen av head: grener som består CB0–CB5, men bryter CL1–CP på head

    /// En symlenket innholdsfil uten logg er CL1 (`content.md`). CB3 vurderer ikke filer som ikke er
    /// vanlige filer på `head`.
    @Test func symlenketInnholdsfilPåHeadAvvisesMedCL1() throws {
        let result = try Self.controlOnTX2 { repo in
            try FileManager.default.createSymbolicLink(atPath: repo.root.appending(path: "tekster/lenke.md").path(percentEncoded: false), withDestinationPath: "TX-6.md")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CL1"], "\(result.stdout)")
    }

    /// Et felt typen ikke har, i frontmatter til TX-6, som ingen ny hendelse gjelder.
    @Test func ukjentFeltIFrontmatterPåHeadAvvisesMedCF1() throws {
        let result = try Self.controlOnTX2 { repo in
            try Self.replace(repo, "tekster/TX-6.md", "chain: beta\n", "chain: beta\nukjent: x\n")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CF1"], "\(result.stdout)")
    }

    /// En kopi av TX-6 under et annet navn er en ny fil som består CB3, fordi loggen til TX-6 starter
    /// med `create` i `utkast`. To filer med samme id er CG1.
    @Test func toFilerMedSammeIdPåHeadAvvisesMedCG1() throws {
        let result = try Self.controlOnTX2 { repo in
            try FileManager.default.copyItem(at: repo.root.appending(path: "tekster/TX-6.md"), to: repo.root.appending(path: "tekster/kopi.md"))
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CG1"], "\(result.stdout)")
    }

    /// Frontmatter som ikke stemmer med loggen (CP1): `style` er `ren` i loggen, men `flagget` i filen.
    @Test func frontmatterUlikLoggenPåHeadAvvisesMedCP1() throws {
        let result = try Self.controlOnTX2 { repo in
            try Self.replace(repo, "tekster/TX-6.md", "style: ren", "style: flagget")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CP1"], "\(result.stdout)")
    }

    // MARK: Kontrollen av head gir de samme funnene som kontrollen på disk (FOM-30 snitt 5)

    /// Regelen og stien i hvert brudd fra gaten.
    struct PathEnvelope: Decodable {
        struct Violation: Decodable { let rule: String; let path: String? }
        struct Payload: Decodable { let violations: [Violation] }
        let data: Payload
    }

    /// `valid/gate-agent-control` med en symlenket innholdsfil, en innholdsfil uten frontmatter og en logg
    /// som ikke er JSON, likt på `base` og `head`, så CB0–CB5 ikke ser dem. Kontrollen av `head` leser
    /// git-treet gjennom `ContentTreeReader` og skal gi de samme funnene, i samme rekkefølge, som
    /// `ContentChecker.check` på arbeidstreet til `head`.
    @Test func kontrollenAvHeadGirSammeFunnSomKontrollenPåDisk() throws {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        func addBroken() throws {
            try FileManager.default.createSymbolicLink(atPath: repo.root.appending(path: "tekster/lenke.md").path(percentEncoded: false), withDestinationPath: "TX-6.md")
            try Data("ingen frontmatter\n".utf8).write(to: repo.root.appending(path: "tekster/a.md"))
            try Data("ikke json\n".utf8).write(to: repo.root.appending(path: "logg/TX-9.jsonl"))
        }
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        try addBroken()
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: false)
        try addBroken()
        try repo.commit("head")
        let result = try repo.runGate()
        let gate = try JSONDecoder().decode(PathEnvelope.self, from: Data(result.stdout.utf8)).data.violations.map { "\($0.rule) \($0.path ?? "-")" }
        let onDisk = try ContentChecker.check(root: repo.path).diagnostics.map { "\($0.rule.rawValue) \($0.file ?? "-")" }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(gate == ["CL1 tekster/lenke.md", "CF-* tekster/a.md", "CE-* logg/TX-9.jsonl", "CE2 logg/TX-9.jsonl"], "\(result.stdout)")
        #expect(gate == onDisk)
    }

    // MARK: Kontrollen av head: undermoduler og ledd i stien

    /// En undermodul `tekster/modul.md` i en katalog i `dirs`, på `base` og `head`, er ingen innholdsfil.
    /// Kontrollen av `head` finner ingen fil der, og grenen består.
    @Test func undermodulIKatalogIDirsGirIngenFiler() throws {
        let entry = GateExampleRepo.RawEntry(mode: "160000", path: Data("tekster/modul.md".utf8), bytes: Data("modul\n".utf8))
        let repo = try GateExampleRepo.make("valid/gate-agent-control", raw: [entry])
        #expect(try repo.git(["ls-tree", "HEAD", "--", "tekster/modul.md"]).hasPrefix("160000 commit"))
        let result = try repo.gate()
        #expect(result.exitCode == 0, "\(result.stdout)")
        #expect(result.rules == [], "\(result.stdout)")
    }

    /// `valid/gate-agent-control` med en deklarasjon der typen også har katalogen `sub/notater`, lik på
    /// `base` og `head`. På `head` er leddet `sub` en symlenke. Kontrollen av `head` gir CL1 for leddet.
    @Test func leddIStienIDirsSomErSymlenkeGirCL1() throws {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        let shared = try String(contentsOf: ContentExamples.shared, encoding: .utf8)
        #expect(shared.contains("\"tekster\"\n"), "den felles deklarasjonen har ikke `tekster` i dirs")
        let declaration = Data(shared.replacingOccurrences(of: "\"tekster\"\n", with: "\"tekster\",\n        \"sub/notater\"\n").utf8)
        func writeDeclaration() throws {
            try declaration.write(to: repo.root.appending(path: ContentChecker.declarationName))
        }
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        try writeDeclaration()
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: false)
        try writeDeclaration()
        try FileManager.default.createSymbolicLink(atPath: repo.root.appending(path: "sub").path(percentEncoded: false), withDestinationPath: "tekster")
        try repo.commit("head")
        let result = try repo.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CL1"], "\(result.stdout)")
        #expect(result.stdout.contains("`sub/notater` går gjennom en symlenke"), "\(result.stdout)")
    }

    /// Katalogen `tekster` i `dirs` er en symlenke på `head`, og agenten setter `sources` og `style` på
    /// TX-2 som i `valid/gate-agent-control`. Gaten finner ingen innholdsfil med id-en TX-2 på `head`, så
    /// de to hendelsene gir CB4. Kontrollen av `head` gir CL1 for katalogen, som ikke hører til én id,
    /// og CE2 for loggen til TX-6, som ikke har noen innholdsfil.
    @Test func katalogIDirsSomErSymlenkeMedControlGirCB4CL1OgCE2() throws {
        let result = try Self.controlOnTX2 { repo in
            let dir = repo.root.appending(path: "tekster")
            try FileManager.default.moveItem(at: dir, to: repo.root.appending(path: "kopi"))
            try FileManager.default.createSymbolicLink(atPath: dir.path(percentEncoded: false), withDestinationPath: "kopi")
        }
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CB4", "CB4", "CL1", "CE2"], "\(result.stdout)")
    }

    // MARK: Navn som ikke er gyldig UTF-8 på head (revisorens funn i runde 2)

    /// Byten `0xff` kan aldri stå i gyldig UTF-8.
    static func invalidName(_ prefix: String, _ suffix: String) -> Data {
        Data(prefix.utf8) + Data([0xFF]) + Data(suffix.utf8)
    }

    /// `valid/gate-agent-control` med `entry` på både `base` og `head`, så CB0–CB5 ikke ser den som ny.
    static func controlOnTX2(with entry: GateExampleRepo.RawEntry) throws -> (exitCode: Int32, rules: [String], stdout: String) {
        try GateExampleRepo.make("valid/gate-agent-control", raw: [entry]).gate()
    }

    /// En symlenket innholdsfil med et navn som ikke er gyldig UTF-8, er CL1. Kontrollen hoppet over den.
    @Test func symlenketInnholdsfilMedUgyldigNavnAvvisesMedCL1() throws {
        let result = try Self.controlOnTX2(with: .init(mode: "120000", path: Self.invalidName("tekster/lenke", ".md"), bytes: Data("TX-6.md".utf8)))
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CL1"], "\(result.stdout)")
        #expect(result.stdout.contains("ikke gyldig UTF-8"), "\(result.stdout)")
    }

    /// En symlenket logg med et navn som ikke er gyldig UTF-8, er CL1.
    @Test func symlenketLoggMedUgyldigNavnAvvisesMedCL1() throws {
        let result = try Self.controlOnTX2(with: .init(mode: "120000", path: Self.invalidName("logg/bad", ".jsonl"), bytes: Data("TX-6.jsonl".utf8)))
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CL1"], "\(result.stdout)")
        #expect(result.stdout.contains("ikke gyldig UTF-8"), "\(result.stdout)")
    }

    /// En vanlig innholdsfil med samme bytes som TX-6, men et navn som ikke er gyldig UTF-8. Navnet kan
    /// ikke leses, så filen gir CL1 for navnet, ikke CG1.
    @Test func vanligInnholdsfilMedUgyldigNavnAvvisesMedCL1() throws {
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control/head/tekster/TX-6.md")
        let result = try Self.controlOnTX2(with: .init(mode: "100644", path: Self.invalidName("tekster/kopi", ".md"), bytes: try Data(contentsOf: source)))
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["CL1"], "\(result.stdout)")
        #expect(result.stdout.contains("ikke gyldig UTF-8"), "\(result.stdout)")
    }

    // MARK: Valg 3 i runde 2: et ugyldig navn er et brudd, en annen lesefeil er exit 2

    /// Et navn som ikke er gyldig UTF-8, kaster ikke. Kontrollen gir det med hele stien, og gaten melder CL1.
    @Test func ugyldigNavnIGitTreetErEtBruddIkkeEnLesefeil() throws {
        let declaration = TreeEntry(mode: .regular, bytes: try Data(contentsOf: ContentExamples.shared))
        let log = TreeEntry(mode: .regular, bytes: Data())
        let tree = ContentTree(
            logs: LogTree(entries: [Self.invalidName("bad", ".jsonl"): log]),
            files: [:],
            structure: [ContentChecker.declarationName: declaration, "logg": TreeEntry(mode: .tree, bytes: Data())]
        )
        let check = try HeadCheck.read(tree, logDir: "logg")
        #expect(check.invalidNames == ["logg/bad\\xff.jsonl"])
        let violations = GateEngine.checkHead(check, flagged: ContentFlags(logDir: "logg"))
        #expect(violations.map(\.rule.id) == ["CL1"])
    }

    /// En lesefeil som ikke skyldes navnet, kaster, så CLI-en gir exit 2 og ikke et brudd. Her sier treet
    /// at deklarasjonen er en katalog, så bytene den skal leses fra, finnes ikke. Gaten slipper ikke grenen
    /// gjennom: `loadContent` kaster `unreadableContent`, og `fate gate` gir exit 2 som for en uleselig
    /// deklarasjon på `base`.
    @Test func annenLesefeilFraGitTreetKaster() throws {
        let tree = ContentTree(
            logs: LogTree(entries: [:]),
            files: [:],
            structure: [ContentChecker.declarationName: TreeEntry(mode: .tree, bytes: Data())]
        )
        #expect(throws: ReadError.self) { try HeadCheck.read(tree, logDir: "logg") }
    }

    /// Et repo der `logg/TX-2.jsonl` på `base` er loggen i eksempelet, eventuelt uten LF til slutt, og
    /// loggen på `head` er `head(base)`.
    static func repoWithBaseLog(dropFinalLF: Bool, head: (Data) -> Data) throws -> GateExampleRepo {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        let url = repo.root.appending(path: log)
        var bytes = try Data(contentsOf: url)
        if dropFinalLF, bytes.last == 0x0A { bytes.removeLast() }
        try bytes.write(to: url)
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try head(bytes).write(to: url)
        try repo.commit("head")
        return repo
    }

    static func replaceWithLink(_ repo: GateExampleRepo) throws {
        let declaration = repo.root.appending(path: ContentChecker.declarationName)
        try FileManager.default.removeItem(at: declaration)
        try FileManager.default.copyItem(at: ContentExamples.shared, to: repo.root.appending(path: "kopi.json"))
        try FileManager.default.createSymbolicLink(atPath: declaration.path(percentEncoded: false), withDestinationPath: "kopi.json")
    }
}
