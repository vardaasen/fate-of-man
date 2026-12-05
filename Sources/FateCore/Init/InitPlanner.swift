import Foundation

/// En fil `fate init` vil skrive: ferdig rendret innhold og om den skal være kjørbar.
public struct InitFile: Sendable, Hashable {
    /// Sti i målrepoet.
    public let path: String
    /// Kilde i poolen.
    public let source: String
    public let content: String
    public let executable: Bool
}

/// Hvorfor en eksisterende fil ikke overskrives.
public enum SkipReason: String, Sendable, Hashable, Codable {
    /// Filen finnes med annet innhold.
    case differs
    /// Innholdet er likt, men filen er ikke kjørbar slik kilden er.
    case notExecutable = "not_executable"
    /// Det finnes en katalog der filen skal ligge (overskrives aldri, heller ikke med `--force`).
    case isDirectory = "is_directory"
    /// En foreldresti er en fil, så filen kan ikke opprettes (heller ikke med `--force`).
    case parentNotDirectory = "parent_not_directory"
}

/// Hva `fate init` gjør med én fil. Planen bygges helt før noe skrives.
public enum InitAction: Sendable, Hashable {
    case create(InitFile)
    case unchanged(path: String)
    case skip(InitFile, reason: SkipReason)
    /// Bare med `force`.
    case overwrite(InitFile, reason: SkipReason)

    public var path: String {
        switch self {
        case .create(let f), .skip(let f, _), .overwrite(let f, _): f.path
        case .unchanged(let p): p
        }
    }

    /// Filen som skal skrives, eller `nil` når ingenting skrives.
    public var write: InitFile? {
        switch self {
        case .create(let f), .overwrite(let f, _): f
        case .unchanged, .skip: nil
        }
    }
}

/// `{{…}}`-felt som står igjen i en fil etter rendering.
public struct UnfilledFields: Sendable, Hashable {
    public let path: String
    public let fields: [String]
}

public struct InitPlan: Sendable, Hashable {
    public let profile: String
    /// I tabellens rekkefølge; katalograder er utvidet til filer.
    public let actions: [InitAction]
    public let unfilled: [UnfilledFields]
    /// Katalogen git-gulvet (`git-hooks/pre-commit` i poolen) kopieres til, hvis profilen har det.
    public let gitHooksDirectory: String?

    public var skipped: [InitAction] { actions.filter { if case .skip = $0 { true } else { false } } }
    public var writes: [InitFile] { actions.compactMap(\.write) }
}

public enum InitError: Error, Sendable, Hashable {
    case unknownProfile(String, available: [String])
    case sourceMissing(String)
    /// Målstien er absolutt, inneholder `..` eller er tom.
    case unsafeTarget(String)
    case duplicateTarget(String)
    case render(path: String, RenderError)

    public var message: String {
        switch self {
        case .unknownProfile(let n, let a): "ukjent profil `\(n)`; finnes: \(a.joined(separator: ", "))"
        case .sourceMissing(let s): "kilden `\(s)` finnes ikke i poolen"
        case .unsafeTarget(let t): "målstien `\(t)` er ikke en relativ sti i repoet"
        case .duplicateTarget(let t): "målstien `\(t)` står flere ganger i kopieringstabellen"
        case .render(let p, let e): "\(p): \(e.message)"
        }
    }
}

/// Bygger planen for `fate init` ut fra kopieringstabellen i `<pool>/profiles/<navn>/PROFILE.md`.
/// Leser bare; skrivingen gjøres av CLI-en.
public enum InitPlanner {
    /// Malene som rendres. Alt annet kopieres uendret.
    static let templatePrefix = "templates/"
    /// Git-gulvet i poolen. Når profilen kopierer det, peker `fate init` lokal `core.hooksPath` dit.
    static let gitFloorSource = "git-hooks/pre-commit"

    public static func profileNames(pool: some RepoReader) -> [String] {
        ProfileCheck.profiles(pool: pool).map(\.name)
    }

    public static func plan(pool: some RepoReader, repo: some RepoReader, profile: String,
                            variables: [String: String], force: Bool = false) throws(InitError) -> InitPlan {
        let names = profileNames(pool: pool)
        guard names.contains(profile), let table = pool.text("profiles/\(profile)/PROFILE.md") else {
            throw InitError.unknownProfile(profile, available: names)
        }

        var files: [InitFile] = []
        for row in ProfileCheck.copyRows(table) {
            if row.isDirectory {
                var dir = row.source
                while dir.hasSuffix("/") { dir.removeLast() }
                let sources = pool.walk(dir)
                guard pool.kind(of: dir) == .directory, !sources.isEmpty else { throw InitError.sourceMissing(row.source) }
                for source in sources {
                    files.append(try file(source: source, target: row.target + source.dropFirst(dir.count + 1),
                                          pool: pool, profile: profile, variables: variables))
                }
            } else {
                files.append(try file(source: row.source, target: row.target, pool: pool, profile: profile, variables: variables))
            }
        }

        var seen = Set<String>()
        for f in files where !seen.insert(f.path).inserted { throw InitError.duplicateTarget(f.path) }

        let actions = files.map { action(for: $0, repo: repo, force: force) }
        let unfilled = files.filter { $0.source.hasPrefix(templatePrefix) }.compactMap { f -> UnfilledFields? in
            if case .skip = actions.first(where: { $0.path == f.path }) { return nil }
            let fields = TemplateRenderer.unfilled(f.content)
            return fields.isEmpty ? nil : UnfilledFields(path: f.path, fields: fields)
        }
        let preCommit = files.first { $0.source == gitFloorSource }?.path
        let hooksDir = preCommit.map { p in p.contains("/") ? String(p[..<p.lastIndex(of: "/")!]) : "." }
        return InitPlan(profile: profile, actions: actions, unfilled: unfilled, gitHooksDirectory: hooksDir)
    }

    private static func file(source: String, target: String, pool: some RepoReader, profile: String,
                             variables: [String: String]) throws(InitError) -> InitFile {
        let parts = target.split(separator: "/", omittingEmptySubsequences: false)
        guard !target.isEmpty, !target.hasPrefix("/"), !target.hasPrefix("~"),
              !parts.contains(where: { $0 == ".." || $0 == "." || $0.isEmpty }) else {
            throw InitError.unsafeTarget(target)
        }
        guard let raw = pool.text(source) else { throw InitError.sourceMissing(source) }
        var content = raw
        if source.hasPrefix(templatePrefix) {
            do throws(RenderError) {
                content = try TemplateRenderer.render(raw, profile: profile, variables: variables)
            } catch {
                throw InitError.render(path: source, error)
            }
        }
        return InitFile(path: target, source: source, content: content, executable: pool.isExecutable(source))
    }

    private static func action(for file: InitFile, repo: some RepoReader, force: Bool) -> InitAction {
        // En foreldresti som er en fil, kan ikke bli en katalog uten å slette noe.
        var parent = ""
        for part in file.path.split(separator: "/").dropLast() {
            parent = parent.isEmpty ? String(part) : "\(parent)/\(part)"
            if repo.kind(of: parent) == .file { return .skip(file, reason: .parentNotDirectory) }
        }
        switch repo.kind(of: file.path) {
        case .missing:
            return .create(file)
        case .directory:
            return .skip(file, reason: .isDirectory)
        case .file:
            let reason: SkipReason
            if repo.text(file.path) != file.content {
                reason = .differs
            } else if file.executable && !repo.isExecutable(file.path) {
                reason = .notExecutable
            } else {
                return .unchanged(path: file.path)
            }
            return force ? .overwrite(file, reason: reason) : .skip(file, reason: reason)
        }
    }
}

/// Hva `fate init` gjør med lokal `core.hooksPath` (bare `git config --local`, aldri globalt).
public enum HooksPathStep: Sendable, Hashable {
    /// Profilen har ikke git-gulvet.
    case notNeeded
    /// Lokal `core.hooksPath` er ikke satt og settes til katalogen.
    case set(String)
    /// Lokal `core.hooksPath` peker allerede dit.
    case unchanged(String)
    /// Lokal `core.hooksPath` peker et annet sted; den endres ikke.
    case conflict(current: String, wanted: String)
    /// `pre-commit` ble hoppet over, så en ukjent hook ville blitt aktivert; hooksPath settes ikke.
    case hookSkipped(wanted: String)

    public var isConflict: Bool {
        switch self {
        case .conflict, .hookSkipped: true
        case .notNeeded, .set, .unchanged: false
        }
    }

    /// `current` er verdien fra `git config --local --get core.hooksPath`, eller `nil` når den ikke er satt.
    public static func decide(plan: InitPlan, current: String?) -> HooksPathStep {
        guard let wanted = plan.gitHooksDirectory else { return .notNeeded }
        let hook = wanted == "." ? "pre-commit" : "\(wanted)/pre-commit"
        if plan.skipped.contains(where: { $0.path == hook }) {
            return .hookSkipped(wanted: wanted)
        }
        guard let current, !current.trimmingCharacters(in: .whitespaces).isEmpty else { return .set(wanted) }
        return normalize(current) == normalize(wanted) ? .unchanged(wanted) : .conflict(current: current, wanted: wanted)
    }

    private static func normalize(_ path: String) -> String {
        var p = path.trimmingCharacters(in: .whitespaces)
        while p.hasPrefix("./") { p.removeFirst(2) }
        while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
        return p
    }
}
