import Foundation

// Typemodell for grensekontroll på git-diff (`fate gate` og `fate merge`, ADR-005 / FOM-16).
// Ingen prosesskall her; `FateCore` vurderer rene dataøyeblikksbilder og differ.

/// En oppløst git commit-OID: nøyaktig 40 (SHA-1) eller 64 (SHA-256) små heksadesimale tegn.
/// Ref-navn (f.eks. `main` eller `feat/x`) avvises her og må oppløses i CLI-et før `GateInput` bygges.
public struct CommitOID: RawRepresentable, Sendable, Hashable, Codable, CustomStringConvertible {
    public let rawValue: String

    public init?(rawValue: String) {
        let count = rawValue.count
        guard count == 40 || count == 64 else { return nil }
        guard rawValue.utf8.allSatisfy({ b in
            (b >= 0x30 && b <= 0x39) || (b >= 0x61 && b <= 0x66)
        }) else {
            return nil
        }
        self.rawValue = rawValue
    }

    public init?(_ rawValue: String) {
        self.init(rawValue: rawValue)
    }

    public var short: String { String(rawValue.prefix(7)) }
    public var description: String { rawValue }
}

/// Reglene `GateEngine` håndhever på en agent-gren. I JSON og tekst skrives regelen som `id`: navnet i
/// kebab-case for gate-reglene, og id-en i `docs/schema/content.md` for fate-innhold (`CB0`, `CL1`, `CT2` …).
public enum GateRule: Sendable, Hashable, Codable {
    case linearHistory
    case executableNode
    case protectApproved
    case protectDone
    case illegalAgentTransition
    case planDeleted
    case planInvalid
    case noMachinePaths
    /// Deklarasjonen av fate-innhold er lik på `base` og `head` (`docs/schema/content.md`).
    case cb0
    /// Loggen på `base` er et prefiks av loggen på `head` for hver id med logg på `base`.
    case cb1
    /// Hver ny hendelse har `actor: agent` og er av en type agenten kan skrive.
    case cb2
    /// En innholdsfil som er ny på grenen, har en logg som starter med `create` i `create.states`.
    case cb3
    /// En ny hendelse som setter et felt av slaget `control`, avvises når `fate_text` er endret.
    case cb4
    /// `text_hash` i hver ny hendelse er avtrykket av `fate_text` på `head`.
    case cb5
    /// Et brudd på CL1–CP i kontrollen av et øyeblikksbilde på `head`, med regelen som verdi.
    case content(ContentRule)

    /// Reglene uten verdi, i rekkefølgen over.
    public static let fixed: [GateRule] = [
        .linearHistory, .executableNode, .protectApproved, .protectDone, .illegalAgentTransition,
        .planDeleted, .planInvalid, .noMachinePaths, .cb0, .cb1, .cb2, .cb3, .cb4, .cb5,
    ]

    /// Regelen slik den skrives i JSON og tekst.
    public var id: String {
        switch self {
        case .linearHistory: "linear-history"
        case .executableNode: "executable-node"
        case .protectApproved: "protect-approved"
        case .protectDone: "protect-done"
        case .illegalAgentTransition: "illegal-agent-transition"
        case .planDeleted: "plan-deleted"
        case .planInvalid: "plan-invalid"
        case .noMachinePaths: "no-machine-paths"
        case .cb0: "CB0"
        case .cb1: "CB1"
        case .cb2: "CB2"
        case .cb3: "CB3"
        case .cb4: "CB4"
        case .cb5: "CB5"
        case .content(let rule): rule.rawValue
        }
    }

    /// Regelen med `id`, eller `nil` når ingen regel har den.
    public init?(id: String) {
        if let rule = Self.fixed.first(where: { $0.id == id }) {
            self = rule
        } else if let rule = ContentRule(rawValue: id) {
            self = .content(rule)
        } else {
            return nil
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let id = try container.decode(String.self)
        guard let rule = GateRule(id: id) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "ukjent regel `\(id)`")
        }
        self = rule
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(id)
    }
}

/// Modusen til en oppføring i et git-tre.
public enum GitTreeMode: String, Sendable, Hashable {
    case regular = "100644"
    case executable = "100755"
    case symlink = "120000"
    case tree = "040000"
    case gitlink = "160000"

    /// En vanlig fil, kjørbar eller ikke. Symlenker, kataloger og undermoduler er det ikke.
    public var isFile: Bool { self == .regular || self == .executable }
}

/// En oppføring i et git-tre ved en commit: modusen og bytene. For en symlenke er bytene
/// lenkemålet; en katalog og en undermodul har ingen bytes.
public struct TreeEntry: Sendable, Hashable {
    public let mode: GitTreeMode
    public let bytes: Data

    public init(mode: GitTreeMode, bytes: Data) {
        self.mode = mode
        self.bytes = bytes
    }
}

/// En sti fra git som rå bytes.
public enum GitPath {
    /// Stien som tekst, eller `nil` når den ikke er gyldig UTF-8. Ugyldige bytes byttes aldri ut.
    public static func text(_ path: some Collection<UInt8>) -> String? {
        String(bytes: path, encoding: .utf8)
    }

    /// Stien med hver byte utenfor ASCII (og `\`) som `\xff`, så et navn som ikke er gyldig UTF-8,
    /// kan skrives i en melding.
    public static func escaped(_ path: some Collection<UInt8>) -> String {
        path.map { byte in
            (0x20..<0x7F).contains(byte) && byte != 0x5C ? String(UnicodeScalar(byte)) : String(format: "\\x%02x", byte)
        }.joined()
    }
}

/// Innholdet i en ny eller endret fil. Binærfiler skannes ikke for maskinstier.
public enum FileContent: Sendable, Hashable {
    case text(String)
    case binary
}

/// Én filendring i en diff (nettodiff eller enkeltcommit), uten rename-gjetting (`--no-renames`).
public struct FileChange: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        case added(FileContent)
        case modified(FileContent)
        case deleted
    }

    /// Relativ sti fra repo-roten (f.eks. `plan/16-git-grensekontroll.md` eller `Sources/A.swift`).
    public let path: String
    public let kind: Kind

    public init(path: String, kind: Kind) {
        self.path = path
        self.kind = kind
    }
}

/// Endringene innført av én enkelt commit i `base..head`.
public struct CommitDiff: Sendable, Hashable {
    public let oid: CommitOID
    /// Antall foreldre (mer enn 1 betyr en merge-commit, som avvises av `linear-history`).
    public let parentCount: Int
    public let changes: [FileChange]

    public var isMerge: Bool { parentCount > 1 }

    public init(oid: CommitOID, parentCount: Int = 1, changes: [FileChange]) {
        self.oid = oid
        self.parentCount = parentCount
        self.changes = changes
    }
}

/// Øyeblikksbilde av `plan/*.md`-filene ved én git-revisjon.
/// Nøklene er relative stier på formen `plan/<filnavn>.md`.
public struct PlanSnapshot: Sendable, Hashable {
    public let files: [String: String]

    public init(files: [String: String]) {
        self.files = files
    }

    /// Skrivebeskyttet `RepoReader` over dette øyeblikksbildet for `PlanChecker` og `GuardEngine`.
    public var reader: some RepoReader {
        PlanSnapshotReader(files: files)
    }
}

/// Intern `RepoReader` som bare eksponerer `plan/` fra et `PlanSnapshot`.
struct PlanSnapshotReader: RepoReader {
    let files: [String: String]

    private func normalize(_ path: String) -> String {
        path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    func kind(of path: String) -> PathKind {
        let p = normalize(path)
        if p == "plan" {
            return files.isEmpty ? .missing : .directory
        }
        return files[p] != nil ? .file : .missing
    }

    func read(_ path: String) throws(ReadError) -> String {
        let p = normalize(path)
        guard let content = files[p] else {
            throw ReadError(path: path, message: "finnes ikke i øyeblikksbildet")
        }
        return content
    }

    func list(_ directory: String) throws(ReadError) -> [String] {
        let d = normalize(directory)
        guard d == "plan", !files.isEmpty else {
            throw ReadError(path: directory, message: "katalogen finnes ikke i øyeblikksbildet")
        }
        return files.keys
            .compactMap { $0.hasPrefix("plan/") ? String($0.dropFirst(5)) : nil }
            .filter { !$0.contains("/") }
            .sorted()
    }

    func isExecutable(_ path: String) -> Bool {
        false
    }
}

/// Loggene direkte i `log_dir` ved en commit (`<log_dir>/<id>.jsonl`). Filnavnet er nøkkelen som
/// rå bytes, så navnene sammenlignes byte for byte. En `log_dir` som ikke er en katalog i treet
/// (mangler, er en fil eller en symlenke), har ingen logger.
public struct LogTree: Sendable, Hashable {
    public let entries: [Data: TreeEntry]

    public init(entries: [Data: TreeEntry]) {
        self.entries = entries
    }
}

/// Fate-innholdet i ett tre, lest med deklarasjonen på `base`: loggene i `log_dir` og innholdsfilene
/// (`.md` direkte i en katalog i `dirs`).
public struct ContentTree: Sendable, Hashable {
    public let logs: LogTree
    /// Innholdsfilene med hele stien som rå bytes (`tekster/TX-7.md`), så stiene sammenlignes byte for
    /// byte. En katalog i `dirs` som ikke er en katalog i treet, har ingen filer.
    public let files: [Data: TreeEntry]
    /// Oppføringene langs stiene: deklarasjonen, og hvert ledd i `log_dir` og i hver katalog i `dirs`
    /// (`sub` og `sub/tekster`), med stien som nøkkel. Et ledd som ikke finnes i treet, er ikke med.
    /// Kontrollen av `head` leser treet gjennom `ContentTreeReader` med disse.
    public let structure: [String: TreeEntry]

    public init(logs: LogTree, files: [Data: TreeEntry], structure: [String: TreeEntry]) {
        self.logs = logs
        self.files = files
        self.structure = structure
    }

    /// Stiene `structure` leses for: deklarasjonen, og hvert ledd i `log_dir` og i katalogene i `dirs`.
    public static func structurePaths(_ declaration: ContentDeclaration) -> [String] {
        var paths = [ContentChecker.declarationName]
        for dir in [declaration.logDir] + declaration.types.flatMap(\.dirs) {
            var prefix = ""
            for part in dir.split(separator: "/") {
                prefix = prefix.isEmpty ? String(part) : "\(prefix)/\(part)"
                if !paths.contains(prefix) { paths.append(prefix) }
            }
        }
        return paths
    }
}

extension ContentTree {
    /// `fate_text` for én id i et tre.
    public enum Text: Sendable, Hashable {
        /// Nøyaktig én innholdsfil har id-en, og `fate_text` kan leses: avtrykket av den normaliserte
        /// teksten. To tekster er like når avtrykkene er like.
        case readable(TextHash)
        /// Én innholdsfil har id-en, men `fate_text` kan ikke leses (CF3).
        case unreadable
        /// Flere innholdsfiler har id-en (CG1).
        case duplicate(count: Int)
    }

    /// `fate_text` for hver id i innholdsfilene, med overskriften til typen for katalogen etter
    /// deklarasjonen på `base`, som treet er lest med. Id-en tas fra frontmatter, ikke fra stien, fordi
    /// filnavnet er fritt. Oppføringer som ikke er vanlige filer, og filer uten gyldig id, har ingen id.
    public func texts(_ declaration: ContentDeclaration) -> [String: Text] {
        var texts: [String: Text] = [:]
        for (key, entry) in files where entry.mode.isFile {
            let path = String(decoding: key, as: UTF8.self)
            guard let type = declaration.type(forFileAt: path) else { continue }
            let file = ParsedContentFile.check(path: path, bytes: [UInt8](entry.bytes), type: type)
            guard let id = file.id else { continue }
            switch texts[id] {
            case nil: texts[id] = file.hash.map(Text.readable) ?? .unreadable
            case .duplicate(let count)?: texts[id] = .duplicate(count: count + 1)
            case .readable?, .unreadable?: texts[id] = .duplicate(count: 2)
            }
        }
        return texts
    }
}

/// Hvordan deklarasjonen er endret fra `base` til `head` når grenen bryter CB0.
public enum DeclarationChange: Sendable, Hashable {
    case created
    case deleted
    /// Begge sider har deklarasjonen, men minst én er ikke en vanlig fil.
    case notAFile(base: GitTreeMode, head: GitTreeMode)
    /// Begge sider har en vanlig fil, men bytene er ulike.
    case modified
}

/// Deklarasjonen på `base` og `head` sammenlignet etter CB0, før loggene leses.
public enum DeclarationComparison: Sendable, Hashable {
    /// Ingen deklarasjon på noen av sidene: ikke fate-innhold.
    case absent
    case changed(DeclarationChange)
    /// En vanlig fil med de samme bytene på begge sider: bytene på `base`.
    case same(Data)

    public init(base: TreeEntry?, head: TreeEntry?) {
        switch (base, head) {
        case (nil, nil):
            self = .absent
        case (nil, .some):
            self = .changed(.created)
        case (.some, nil):
            self = .changed(.deleted)
        case (.some(let b), .some(let h)):
            if !b.mode.isFile || !h.mode.isFile {
                self = .changed(.notAFile(base: b.mode, head: h.mode))
            } else if b.bytes != h.bytes {
                self = .changed(.modified)
            } else {
                self = .same(b.bytes)
            }
        }
    }
}

/// Fate-innholdet på grenen, slik CB-reglene vurderer det. Loggene og innholdsfilene finnes bare når
/// deklarasjonen er lik på begge sider, og de er lest med `log_dir` og `dirs` fra deklarasjonen på `base`.
public enum GateContent: Sendable, Hashable {
    /// Ingen deklarasjon på noen av sidene. Ingen CB-regler gjelder.
    case none
    /// Grenen bryter CB0. Ingen andre CB-regler vurderes, fordi de leser deklarasjonen.
    case declarationChanged(DeclarationChange)
    /// Deklarasjonen på `base`, fate-innholdet på `base` og `head`, og kontrollen av `head`.
    case declared(ContentDeclaration, base: ContentTree, head: ContentTree, headCheck: HeadCheck)
}

/// Samlet inndata til `GateEngine.evaluate(_:)`. Alle revisjoner er oppløste commit-OID-er.
public struct GateInput: Sendable, Hashable {
    public let baseOID: CommitOID
    public let headOID: CommitOID
    public let mainOID: CommitOID
    public let basePlan: PlanSnapshot
    public let headPlan: PlanSnapshot
    public let mainPlan: PlanSnapshot
    /// Nettodiff fra `baseOID` til `headOID`.
    public let changes: [FileChange]
    /// Hver commit i `baseOID..headOID` (for per-commit-kontroll av `no-machine-paths`,
    /// `protect-approved` og statusoverganger).
    public let commits: [CommitDiff]
    /// Fate-innholdet for CB-reglene.
    public let content: GateContent

    public init(
        baseOID: CommitOID,
        headOID: CommitOID,
        mainOID: CommitOID,
        basePlan: PlanSnapshot,
        headPlan: PlanSnapshot,
        mainPlan: PlanSnapshot,
        changes: [FileChange],
        commits: [CommitDiff],
        content: GateContent = .none
    ) {
        self.baseOID = baseOID
        self.headOID = headOID
        self.mainOID = mainOID
        self.basePlan = basePlan
        self.headPlan = headPlan
        self.mainPlan = mainPlan
        self.changes = changes
        self.commits = commits
        self.content = content
    }
}

/// Ett konkret regelbrudd funnet av `GateEngine`.
public struct GateViolation: Sendable, Hashable, Codable {
    public let rule: GateRule
    public let path: String?
    /// Satt når bruddet ble funnet på en enkelt commit i historikken.
    public let commit: CommitOID?
    public let message: String

    public init(rule: GateRule, path: String? = nil, commit: CommitOID? = nil, message: String) {
        self.rule = rule
        self.path = path
        self.commit = commit
        self.message = message
    }
}

/// Typestate-bevis utstedt bare av `GateEngine.evaluate(_:)` når diffen består alle reglene.
/// Bundet til eksakte oppløste commit-OID-er; `fate merge` krever dette beviset før fast-forward.
public struct GatePassWitness: Sendable, Hashable {
    public let baseOID: CommitOID
    public let headOID: CommitOID
    public let mainOID: CommitOID

    init(baseOID: CommitOID, headOID: CommitOID, mainOID: CommitOID) {
        self.baseOID = baseOID
        self.headOID = headOID
        self.mainOID = mainOID
    }
}

/// Utfallet av grensekontrollen: enten bestått med typestate-bevis, eller avvist med alle brudd.
public enum GateDecision: Sendable, Hashable {
    case pass(GatePassWitness)
    case reject([GateViolation])

    public var passed: Bool {
        if case .pass = self { true } else { false }
    }

    public var witness: GatePassWitness? {
        if case .pass(let witness) = self { witness } else { nil }
    }

    public var violations: [GateViolation] {
        if case .reject(let violations) = self { violations } else { [] }
    }
}

/// Komplett rapport fra `GateEngine.evaluate(_:)`.
public struct GateReport: Sendable, Hashable {
    public let baseOID: CommitOID
    public let headOID: CommitOID
    public let mainOID: CommitOID
    public let commitsChecked: Int
    public let filesChanged: Int
    public let decision: GateDecision

    public var passed: Bool { decision.passed }
    public var witness: GatePassWitness? { decision.witness }
    public var violations: [GateViolation] { decision.violations }
}
