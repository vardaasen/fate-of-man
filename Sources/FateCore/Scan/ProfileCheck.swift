/// Profilsjekk: kopieringstabellen i `<pool>/profiles/<navn>/PROFILE.md` leses ved kjøring, så
/// poolen forblir eneste kilde (ingen kopi av tabellene i Swift-koden).
/// Én rad i kopieringstabellen: kilde i poolen → mål i repoet. Stier som slutter på `/` er kataloger.
public struct CopyRow: Sendable, Hashable {
    public let source: String
    public let target: String
    public var isDirectory: Bool { target.hasSuffix("/") }
}

enum ProfileCheck {
    struct Profile: Sendable, Hashable {
        let name: String
        /// Målstier i repoet. Stier som slutter på `/` er kataloger.
        let targets: [String]
    }

    static func profiles(pool: some RepoReader) -> [Profile] {
        guard let names = try? pool.list("profiles") else { return [] }
        return names.sorted().compactMap { name in
            guard let text = pool.text("profiles/\(name)/PROFILE.md") else { return nil }
            let targets = copyTargets(text)
            return targets.isEmpty ? nil : Profile(name: name, targets: targets)
        }
    }

    /// Andre kolonne i kopieringstabellen.
    static func copyTargets(_ text: String) -> [String] {
        copyRows(text).map(\.target)
    }

    /// Rader av formen `| \`kilde\` | \`mål\` |` i en `PROFILE.md`. Dette er den eneste tolkningen av
    /// kopieringstabellen; både `fate scan` og `fate init` bruker den.
    static func copyRows(_ text: String) -> [CopyRow] {
        text.split(separator: "\n").compactMap { line in
            let cells = line.split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells.count >= 4, cells[1].hasPrefix("`"), cells[1].hasSuffix("`"), cells[1].count > 2,
                  cells[2].hasPrefix("`"), cells[2].hasSuffix("`") else { return nil }
            return CopyRow(source: String(cells[1].dropFirst().dropLast()), target: String(cells[2].dropFirst().dropLast()))
        }
    }

    static func report(_ profile: Profile, repo: some RepoReader, detected: Bool) -> ProfileReport {
        let missing = profile.targets.filter { target in
            target.hasSuffix("/")
                ? repo.kind(of: String(target.dropLast())) != .directory
                : repo.kind(of: target) != .file
        }
        return ProfileReport(name: profile.name, detected: detected, present: profile.targets.count - missing.count,
                             total: profile.targets.count, missing: missing)
    }

    /// Profilen med høyest dekning; ved likhet den største.
    static func detect(_ profiles: [Profile], repo: some RepoReader) -> ProfileReport? {
        let reports = profiles.map { report($0, repo: repo, detected: true) }.filter { $0.present > 0 }
        return reports.max { a, b in
            let (x, y) = (a.present * b.total, b.present * a.total)
            return x != y ? x < y : a.total < b.total
        }
    }
}
