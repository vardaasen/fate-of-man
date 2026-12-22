import Foundation
import Testing
@testable import FateCore

/// Om stdout fra `fate` sier `ok: true`, uansett hvordan JSON-en er formatert. Stdout leses som en
/// konvolutt med `ok`; kan den ikke leses slik, regnes den ikke som ok.
func stdoutSaysOK(_ stdout: String) -> Bool {
    struct Envelope: Decodable { let ok: Bool }
    do {
        return try JSONDecoder().decode(Envelope.self, from: Data(stdout.utf8)).ok
    } catch {
        return false
    }
}

/// Lesingen av git-trærne i `fate gate` (FOM-21 snitt 8): stier som ikke er gyldig UTF-8.
@Suite("fate gate: lesingen av git-trærne")
struct GateReadingTests {
    static func invalidName(_ prefix: String, _ suffix: String) -> Data {
        Data(prefix.utf8) + Data([0xFF]) + Data(suffix.utf8)
    }

    static let note = GateExampleRepo.RawEntry(mode: "100644", path: invalidName("notat", ".md"), bytes: Data("Et notat.\n".utf8))

    /// `valid/gate-agent-control` med `base` og `head` fra eksempelet, og `onBase` og `onHead` i
    /// indeksen på hver side.
    static func repo(onBase: [GateExampleRepo.RawEntry], onHead: [GateExampleRepo.RawEntry]) throws -> GateExampleRepo {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        try repo.place(source.appending(path: "base"), ownOnly: false)
        try repo.commit("base", raw: onBase)
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: false)
        try repo.commit("head", raw: onHead)
        return repo
    }

    /// En plan-fil med et navn som ikke er gyldig UTF-8, kan ikke leses. Gaten feiler lukket med exit 2.
    @Test func planFilMedUgyldigNavnGirExit2() throws {
        let plan = GateExampleRepo.RawEntry(mode: "100644", path: Self.invalidName("plan/", ".md"), bytes: Data("Tekst.\n".utf8))
        let result = try Self.repo(onBase: [plan], onHead: [plan]).runGate()
        #expect(result.exitCode == 2, "\(result.stdout)\(result.stderr)")
        #expect(!stdoutSaysOK(result.stdout), "\(result.stdout)")
        #expect(result.stderr.contains("navnet er ikke gyldig UTF-8"), "\(result.stderr)")
    }

    /// En ny fil utenfor `plan/` og fate-innholdet med et navn som ikke er gyldig UTF-8, i diffen og i
    /// commiten. Gaten feiler lukket med exit 2.
    @Test func nyFilMedUgyldigNavnIDiffenGirExit2() throws {
        let result = try Self.repo(onBase: [], onHead: [Self.note]).runGate()
        #expect(result.exitCode == 2, "\(result.stdout)\(result.stderr)")
        #expect(!stdoutSaysOK(result.stdout), "\(result.stdout)")
        #expect(result.stderr.contains("navnet er ikke gyldig UTF-8"), "\(result.stderr)")
    }

    /// En endret fil med et navn som ikke er gyldig UTF-8. Gaten feiler lukket med exit 2.
    @Test func endretFilMedUgyldigNavnIDiffenGirExit2() throws {
        let changed = GateExampleRepo.RawEntry(mode: "100644", path: Self.note.path, bytes: Data("Et annet notat.\n".utf8))
        let result = try Self.repo(onBase: [Self.note], onHead: [changed]).runGate()
        #expect(result.exitCode == 2, "\(result.stdout)\(result.stderr)")
        #expect(!stdoutSaysOK(result.stdout), "\(result.stdout)")
        #expect(result.stderr.contains("navnet er ikke gyldig UTF-8"), "\(result.stderr)")
    }

    /// Commiter en undermodul (gitlink til `commit`) på `path` på grenen, med `git update-index`.
    static func commitGitlink(_ commit: CommitOID, at path: Data, in repo: GateExampleRepo) throws {
        let info = repo.temp.url.appending(path: "gitlink-info")
        try (Data("160000 \(commit.rawValue)\t".utf8) + path + Data([0])).write(to: info)
        let res = try runProcess("/bin/sh", ["-c", "git -C \"$1\" update-index -z --index-info < \"$2\"", "sh", repo.path, info.path(percentEncoded: false)])
        #expect(res.exitCode == 0, "\(res.stderr)")
        try repo.git(["commit", "-q", "-m", "undermodul"])
    }

    /// En commit som ikke finnes i `repo`, med samme lengde som id-en til `main` (40 tegn med SHA-1,
    /// 64 med SHA-256), så indeksen tar den i begge formatene.
    static func absentCommit(in repo: GateExampleRepo) throws -> CommitOID {
        let length = try repo.git(["rev-parse", "main"]).count
        return try #require(CommitOID(String(String(repeating: "0123456789abcdef", count: 4).prefix(length))))
    }

    /// En ny undermodul der commiten ikke finnes i repoet: `git cat-file --batch` svarer `<oid> missing`,
    /// og gaten feiler lukket med exit 2 og svaret i meldingen (#58 gjelder at dette er exit 2).
    @Test func nyUndermodulUtenCommitenGirExit2() throws {
        let repo = try Self.repo(onBase: [], onHead: [])
        let absent = try Self.absentCommit(in: repo)
        try Self.commitGitlink(absent, at: Data("modul".utf8), in: repo)
        let result = try repo.runGate()
        let oid = absent.rawValue
        #expect(result.exitCode == 2, "\(result.stdout)")
        #expect(result.stderr == "fate gate: objektet \(oid) kunne ikke leses med `git cat-file --batch`: uventet svar `\(oid) missing` – feiler lukket\n")
    }

    /// En undermodul som peker på en commit i repoet: svaret har typen `commit`, ikke `blob`.
    @Test func undermodulTilEnCommitIRepoetGirExit2() throws {
        let repo = try Self.repo(onBase: [], onHead: [])
        let main = try #require(CommitOID(try repo.git(["rev-parse", "main"])))
        try Self.commitGitlink(main, at: Data("modul".utf8), in: repo)
        let result = try repo.runGate()
        #expect(result.exitCode == 2, "\(result.stdout)")
        #expect(result.stderr == "fate gate: objektet \(main.rawValue) kunne ikke leses med `git cat-file --batch`: er ikke en blob (`commit`) – feiler lukket\n")
    }

    /// Navnet kontrolleres før objektet leses: en undermodul uten commiten, med et navn som ikke er
    /// gyldig UTF-8, gir feilen for navnet, med stien escapet og commiten den kom inn i.
    @Test func ugyldigNavnKontrolleresFørObjektetLeses() throws {
        let repo = try Self.repo(onBase: [], onHead: [])
        try Self.commitGitlink(try Self.absentCommit(in: repo), at: Self.invalidName("modul", ""), in: repo)
        let head = try repo.git(["rev-parse", GateExampleRepo.branch])
        let result = try repo.runGate()
        #expect(result.exitCode == 2, "\(result.stdout)")
        #expect(result.stderr == "fate gate: modul\\xff ved \(head): navnet er ikke gyldig UTF-8, så filen kan ikke kontrolleres – feiler lukket\n")
    }

    /// En slettet plan-fil leses ikke som en endring: den gir `plan-deleted` (og `plan-invalid`, fordi
    /// `plan/` blir tom), ikke `protect-approved` for innholdet, selv om noden er godkjent på base.
    @Test func slettetGodkjentPlanFilGirBarePlanDeleted() throws {
        let repo = try GateExampleRepo.make("valid/gate-agent-control") { repo in
            try FileManager.default.removeItem(at: repo.root.appending(path: "plan/01-a.md"))
        }
        let result = try repo.gate()
        #expect(result.exitCode == 1, "\(result.stdout)")
        #expect(result.rules == ["plan-deleted", "plan-invalid"], "\(result.stdout)")
    }

    /// En slettet fil med et navn som ikke er gyldig UTF-8, leses ikke, og gaten består som i dag.
    @Test func slettetFilMedUgyldigNavnBestår() throws {
        let result = try Self.repo(onBase: [Self.note], onHead: []).runGate()
        #expect(result.exitCode == 0, "\(result.stdout)\(result.stderr)")
    }
}

/// Antallet git-prosesser i én kjøring av `fate gate`. `git` på `PATH` er et skript som skriver
/// underkommandoen i en logg og starter den ekte git. Utdataene fra `fate gate` er de samme.
@Suite("fate gate: antallet git-prosesser")
struct GateProcessCountTests {
    /// Ett kall til git, med underkommandoen etter `-C <repo>`.
    struct GitCall: Hashable {
        let subcommand: String
    }

    /// Kallene i loggen, ett per linje.
    static func calls(in log: URL) throws -> [GitCall] {
        try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map { GitCall(subcommand: String($0)) }
    }

    /// `valid/gate-agent-control` med `count` plan-filer og `count` innholdsfiler på begge sider, og
    /// `count` nye notater på grenen.
    static func repo(count: Int) throws -> GateExampleRepo {
        let repo = try GateExampleRepo()
        let source = contentExamplesDir.appending(path: "valid/gate-agent-control")
        try repo.writePlan()
        for i in 0..<count {
            let node = """
            ---
            id: T-\(i + 10)
            title: "Node T-\(i + 10)"
            level: tactical
            status: backlog
            approved: false
            depends_on: []
            tools: ["read"]
            ---

            # T-\(i + 10)

            Tekst.

            """
            try Data(node.utf8).write(to: repo.root.appending(path: "plan/\(i + 10)-n.md"))
        }
        func extras() throws {
            for i in 0..<count {
                try FileManager.default.copyItem(at: repo.root.appending(path: "tekster/TX-6.md"), to: repo.root.appending(path: "tekster/k\(i).md"))
            }
        }
        try repo.place(source.appending(path: "base"), ownOnly: false)
        try extras()
        try repo.commit("base")
        try repo.git(["checkout", "-q", "-b", GateExampleRepo.branch])
        try repo.clear()
        try repo.place(source.appending(path: "head"), ownOnly: false)
        try extras()
        for i in 0..<count {
            try Data("Notat \(i).\n".utf8).write(to: repo.root.appending(path: "notat-\(i).md"))
        }
        try repo.commit("head")
        return repo
    }

    /// Et svar fra `git cat-file --batch` som ikke har formen lesingen venter.
    enum BatchFault: String, CaseIterable {
        /// `<oid> missing`.
        case missing
        /// En annen type enn blob.
        case tree
        /// Færre bytes enn størrelsen i svaret, og så avslutter prosessen.
        case short
        /// Prosessen avslutter uten å svare.
        case silent
        /// En linje som ikke er et svar.
        case garbage
    }

    /// En post fra `git ls-tree -z` som ikke har formen lesingen venter.
    enum LsTreeFault: String, CaseIterable {
        /// En modus git ikke har.
        case mode
        /// En objekt-id som ikke er 40 eller 64 små heksadesimale tegn.
        case object
        /// En post uten tabulator mellom feltene og stien.
        case tab
    }

    /// `fate gate feat/example --main main --json` med `git` på `PATH` som et skript som skriver
    /// underkommandoen i en logg. Med `fault` svarer `cat-file --batch` feil på første forespørsel. Med
    /// `lsTree` svarer hver `ls-tree` med én post med feil form.
    static func runGate(on repo: GateExampleRepo, fault: BatchFault? = nil, lsTree: LsTreeFault? = nil) throws -> (exitCode: Int32, stdout: String, stderr: String, calls: [GitCall]) {
        let real = try runProcess("/bin/sh", ["-c", "command -v git"]).stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let bin = repo.temp.url.appending(path: "bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let wrapper = bin.appending(path: "git")
        let script = """
        #!/bin/sh
        printf '%s\\n' "$3" >> "$GATE_TEST_LOG"
        if [ "$3" = "cat-file" ] && [ -n "$GATE_TEST_BATCH" ]; then
          read oid
          case "$GATE_TEST_BATCH" in
            missing) printf '%s missing\\n' "$oid" ;;
            tree) printf '%s tree 0\\n\\n' "$oid" ;;
            short) printf '%s blob 1000\\nabc' "$oid" ;;
            silent) ;;
            garbage) printf 'ikke et svar\\n' ;;
          esac
          exit 0
        fi
        if [ "$3" = "ls-tree" ] && [ -n "$GATE_TEST_LSTREE" ]; then
          oid=0123456789abcdef0123456789abcdef01234567
          case "$GATE_TEST_LSTREE" in
            mode) printf '100999 blob %s\\tplan/01-a.md\\000' "$oid" ;;
            object) printf '100644 blob ikke-en-id\\tplan/01-a.md\\000' ;;
            tab) printf '100644 blob %s plan/01-a.md\\000' "$oid" ;;
          esac
          exit 0
        fi
        exec "$GATE_TEST_GIT" "$@"

        """
        try Data(script.utf8).write(to: wrapper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: wrapper.path(percentEncoded: false))
        let log = repo.temp.url.appending(path: "git-calls.log")
        try Data().write(to: log)
        let path = bin.path(percentEncoded: false) + ":" + (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")
        let fate = try findFateBinary()
        let result = try runProcess(fate.path(percentEncoded: false), ["gate", GateExampleRepo.branch, "--main", "main", "--repo", repo.path, "--json"],
                                    extraEnv: ["PATH": path, "GATE_TEST_LOG": log.path(percentEncoded: false), "GATE_TEST_GIT": real,
                                               "GATE_TEST_BATCH": fault?.rawValue ?? "", "GATE_TEST_LSTREE": lsTree?.rawValue ?? ""])
        return (result.exitCode, result.stdout, result.stderr, try calls(in: log))
    }

    /// Kallene til git i `fate gate` på et repo med `count` filer av hvert slag.
    static func gitCalls(count: Int) throws -> [GitCall] {
        let result = try runGate(on: repo(count: count))
        #expect(result.exitCode == 1, "\(result.stdout)\(result.stderr)")
        return result.calls
    }

    /// Antallet git-prosesser vokser ikke med antallet plan-filer, innholdsfiler og endrede filer.
    @Test func antalletGitProsesserVokserIkkeMedAntalletFiler() throws {
        let few = try Self.gitCalls(count: 1)
        let many = try Self.gitCalls(count: 12)
        #expect(!few.isEmpty)
        #expect(few.filter { $0.subcommand == "cat-file" }.count == 1, "\(few)")
        #expect(many.count == few.count, "få filer: \(few.count) kall, mange filer: \(many.count) kall")
    }

    /// Et svar fra `--batch` som ikke har formen, gir exit 2 og aldri tomme bytes. Gaten venter ikke
    /// på en prosess som henger.
    @Test(arguments: BatchFault.allCases)
    func feilSvarFraBatchGirExit2(_ fault: BatchFault) throws {
        let result = try Self.runGate(on: Self.repo(count: 1), fault: fault)
        #expect(result.exitCode == 2, "\(fault): \(result.stdout)\(result.stderr)")
        #expect(!stdoutSaysOK(result.stdout), "\(fault): \(result.stdout)")
        #expect(result.stderr.contains("cat-file --batch"), "\(fault): \(result.stderr)")
    }

    /// En post fra `git ls-tree` som ikke har formen, gir exit 2 og aldri et tomt treff, som for `--batch`.
    @Test(arguments: LsTreeFault.allCases)
    func feilSvarFraLsTreeGirExit2(_ fault: LsTreeFault) throws {
        let result = try Self.runGate(on: Self.repo(count: 1), lsTree: fault)
        #expect(result.exitCode == 2, "\(fault): \(result.stdout)\(result.stderr)")
        #expect(!stdoutSaysOK(result.stdout), "\(fault): \(result.stdout)")
        #expect(result.stderr.contains("uventet utdata fra `git ls-tree`"), "\(fault): \(result.stderr)")
    }
}
