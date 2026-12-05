import Foundation

/// Resultatet av `fate detect`: den skrivebeskyttede detektoren globale harness-oppsett kan kjøre
/// ved øktstart (AGENTS.md §3). Bare to tilfeller varsler. Alt annet er stille, så detektoren aldri
/// gir varselslitasje i mapper som ikke er prosjekter.
public enum DetectResult: Sendable, Hashable {
    /// Ingen `.git` i katalogen eller over den.
    case notARepo
    case healthy(repo: String)
    /// Git-repoet har ingen `AGENTS.md` i roten.
    case missingControlFlow(repo: String)
    /// Pekerfilene har eget regelinnhold eller peker ikke til `AGENTS.md`.
    case contractDrift(repo: String, [ContractDrift])
    /// `AGENTS.md` finnes, men kan ikke leses. Stille: detektoren skal aldri forstyrre øktstart.
    case unreadable(repo: String)

    public var code: String {
        switch self {
        case .notARepo: "not_a_repo"
        case .healthy: "healthy"
        case .missingControlFlow: "missing_control_flow"
        case .contractDrift: "contract_drift"
        case .unreadable: "unreadable"
        }
    }

    /// Navnet på repoet (siste del av stien til roten). Aldri hele stien, så varselet ikke lekker
    /// maskinstier inn i en agentkontekst.
    public var repo: String? {
        switch self {
        case .notARepo: nil
        case .healthy(let r), .missingControlFlow(let r), .contractDrift(let r, _), .unreadable(let r): r
        }
    }

    public var drift: [ContractDrift] {
        if case .contractDrift(_, let d) = self { return d }
        return []
    }

    /// Én nøktern varsellinje, eller `nil` når detektoren skal være stille.
    public var warning: String? {
        switch self {
        case .notARepo, .healthy, .unreadable:
            return nil
        case .missingControlFlow(let repo):
            return "fate: \(repo) mangler lokal kontrollflyt (ingen AGENTS.md) – se `fate init --profile lett`"
        case .contractDrift(let repo, let drift):
            var kinds: [String: [String]] = [:]
            for d in drift { kinds[d.file, default: []].append(d.kind.rawValue) }
            let files = kinds.keys.sorted().map { "\($0) (\(kinds[$0]!.joined(separator: ", ")))" }
            return "fate: \(repo) har kontraktsdrift i \(files.joined(separator: ", ")) – kjør `fate scan`"
        }
    }
}

public enum Detector {
    /// Driftstyper som ikke varsler. En manglende pekerfil betyr bare at harnessen ikke brukes i
    /// repoet, og en manglende AGENTS.md er allerede `missingControlFlow`.
    static let silentDrift: Set<DriftKind> = [.missingPointer, .agentsMissing]

    /// Leser bare `.git`, `AGENTS.md` og pekerfilene, så detektoren er rask nok for øktstart.
    /// `start` må være en absolutt sti.
    public static func detect(start: String, reader: some RepoReader = FileSystemReader()) -> DetectResult {
        guard let root = gitRoot(from: start, reader: reader) else { return .notARepo }
        let name = root == "/" ? "/" : URL(fileURLWithPath: root).lastPathComponent
        let repo = RootedReader(root: root, base: reader)

        guard repo.kind(of: "AGENTS.md") == .file else { return .missingControlFlow(repo: name) }
        guard repo.text("AGENTS.md") != nil else { return .unreadable(repo: name) }
        let drift = ContractDriftCheck.check(repo).filter { !silentDrift.contains($0.kind) }
        return drift.isEmpty ? .healthy(repo: name) : .contractDrift(repo: name, drift)
    }

    /// Nærmeste katalog fra `start` og oppover som har `.git`. `.git` kan være en katalog eller en
    /// fil (worktrees og submoduler).
    public static func gitRoot(from start: String, reader: some RepoReader) -> String? {
        var dir = URL(fileURLWithPath: start).standardizedFileURL.path(percentEncoded: false)
        if dir.count > 1, dir.hasSuffix("/") { dir.removeLast() }
        while true {
            let git = dir == "/" ? "/.git" : "\(dir)/.git"
            if reader.kind(of: git) != .missing { return dir }
            guard dir != "/", !dir.isEmpty else { return nil }
            let parent = (dir as NSString).deletingLastPathComponent
            dir = parent.isEmpty ? "/" : parent
        }
    }
}

/// Hvordan `fate detect --harness` leser hook-input og svarer ved øktstart. Formatene er
/// verifisert empirisk (se `## Notat` i FOM-06):
/// - **Claude Code** (`SessionStart`): ren tekst på stdout legges i modellens kontekst.
/// - **Copilot CLI** (`sessionStart`): ren tekst ignoreres. `{"additionalContext": …}` når
///   modellen, selv om dokumentasjonen bare nevner feltet for andre hendelser.
/// - **agy** (`SessionStart`): `{"injectSteps":[{"systemMessage":{"systemMessage": …}}]}`, og
///   `{}` når den er stille.
public enum DetectHarness: String, CaseIterable, Sendable {
    case claude, copilot, agy

    /// Katalogen økten starter i: `cwd`, ellers `workspacePaths[0]` (agy kjører hooken i
    /// `.agents/`, så arbeidskatalogen er ikke repo-roten). `nil` ved ugyldig eller tom input.
    public static func directory(fromHookInput data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let cwd = object["cwd"] as? String, !cwd.isEmpty { return cwd }
        if let paths = object["workspacePaths"] as? [String], let first = paths.first, !first.isEmpty { return first }
        return nil
    }

    /// Svaret på stdout, eller `nil` når ingenting skal skrives.
    public func render(_ warning: String?) -> String? {
        switch self {
        case .claude:
            return warning
        case .copilot:
            return warning.map { Self.json(["additionalContext": $0]) }
        case .agy:
            guard let warning else { return "{}" }
            return Self.json(["injectSteps": [["systemMessage": ["systemMessage": warning]]]])
        }
    }

    private static func json(_ object: Any) -> String {
        // Kan ikke feile for ordbøker med strenger.
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }
}
