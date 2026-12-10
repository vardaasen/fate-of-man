import FateCore
import Foundation

/// Én oppføring git-gulvet vurderer, med typen fra git-modusen.
enum FloorEntry: Equatable {
    /// Vanlig fil (modus 100644 eller 100755).
    case regular(path: String, blob: String)
    /// Symlenke (modus 120000); innholdet er lenkemålet.
    case symlink(path: String, blob: String)
    /// Undermodul (modus 160000); har ikke innhold i dette repoet og vurderes ikke.
    case gitlink(path: String)

    var path: String {
        switch self {
        case .regular(let path, _), .symlink(let path, _), .gitlink(let path): path
        }
    }

    init?(mode: Substring, blob: Substring, path: String) {
        switch mode {
        case "100644", "100755": self = .regular(path: path, blob: String(blob))
        case "120000": self = .symlink(path: path, blob: String(blob))
        case "160000": self = .gitlink(path: path)
        default: return nil
        }
    }

    /// Tolker `git diff --cached --raw -z --no-abbrev`: `:<gammel> <ny> <oid> <oid> <status>\0<sti>\0`.
    static func parseRaw(_ data: Data) throws(GitError) -> [FloorEntry] {
        let tokens = data.split(separator: 0, omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
        var entries: [FloorEntry] = []
        var i = 0
        while i < tokens.count {
            let header = tokens[i]
            if header.isEmpty, i == tokens.count - 1 { break }
            guard i + 1 < tokens.count, header.hasPrefix(":") else {
                throw .invalidDiffOutput("uventet raw-linje `\(header)`")
            }
            let fields = header.dropFirst().split(separator: " ")
            guard fields.count == 5, let entry = FloorEntry(mode: fields[1], blob: fields[3], path: tokens[i + 1]) else {
                throw .invalidDiffOutput("ukjent modus eller format i `\(header)` for `\(tokens[i + 1])`")
            }
            entries.append(entry)
            i += 2
        }
        return entries
    }

    /// Tolker `git ls-files -s -z`: `<modus> <oid> <steg>\t<sti>\0`. En sti i konflikt står én gang.
    static func parseStage(_ data: Data) throws(GitError) -> [FloorEntry] {
        var entries: [FloorEntry] = []
        var seen: Set<String> = []
        for record in data.split(separator: 0) {
            let line = String(decoding: record, as: UTF8.self)
            guard let tab = line.firstIndex(of: "\t") else {
                throw .invalidDiffOutput("uventet ls-files-linje `\(line)`")
            }
            let fields = line[..<tab].split(separator: " ")
            let path = String(line[line.index(after: tab)...])
            guard fields.count == 3, let entry = FloorEntry(mode: fields[0], blob: fields[1], path: path) else {
                throw .invalidDiffOutput("ukjent modus eller format i ls-files for `\(path)`")
            }
            if seen.insert(path).inserted {
                entries.append(entry)
            }
        }
        return entries
    }
}

/// `fate guard --git staged|tracked`: git-gulvet. Kjører bare regler med scope `.everyone`, så
/// mennesket kan committe `approved: true`. Git kalles her i CLI-målet; FateCore starter ingen prosesser.
/// Gulvet feiler lukket (exit 2) når git eller en fil ikke kan leses; bare undermoduler hoppes over.
enum GitFloorCommand {
    static func run(mode: GitMode, repo: String?) -> Int32 {
        let cwd = FileManager.default.currentDirectoryPath
        let start = repo ?? cwd
        let root: String
        do throws(GitError) {
            root = try GitRunner.repoRoot(from: start, environment: .isolated)
        } catch {
            printError("fate guard --git: \(error.message)")
            return 2
        }
        // I pre-commit peker GIT_INDEX_FILE på indexen commiten faktisk bygges fra.
        let environment: GitEnvironment
        do throws(GitError) {
            environment = mode == .staged
                ? try .stagedIndex(from: ProcessInfo.processInfo.environment, cwd: cwd,
                                   gitDir: GitRunner(repo: root, environment: .isolated).gitDir())
                : .isolated
        } catch {
            printError("fate guard --git: \(error.message)")
            return 2
        }
        let runner = GitRunner(repo: root, environment: environment)
        let entries: [FloorEntry]
        do throws(GitError) {
            entries = mode == .staged
                ? try FloorEntry.parseRaw(runner.run(["diff", "--cached", "--raw", "-z", "--no-abbrev", "--no-renames", "--diff-filter=ACMT"]).stdout)
                : try FloorEntry.parseStage(runner.run(["ls-files", "-s", "-z"]).stdout)
        } catch {
            printError("fate guard --git: kunne ikke liste filer (\(error.message))")
            return 2
        }
        let rules = GuardEngine.rules(for: .everyone)
        var denied = 0
        for entry in entries {
            let data: Data?
            do {
                data = try content(of: entry, mode: mode, runner: runner, root: root)
            } catch {
                printError("fate guard --git: kunne ikke lese \(entry.path) (\(error.localizedDescription)) – feiler lukket")
                return 2
            }
            // Binærfiler (NUL eller ikke UTF-8) vurderes ikke, som i fate gate.
            guard let data, !data.contains(0), let text = String(data: data, encoding: .utf8) else { continue }
            let request = GuardRequest(harness: .git, tool: "git \(mode.rawValue)", target: .inside(root: root, rel: entry.path),
                                       operation: .write(content: text, append: false))
            if case .deny(let rule, let reason) = GuardEngine.evaluate(request, rules: rules) {
                printError("BLOKKERT (fate guard/\(rule?.rawValue ?? "sti")): \(reason)")
                denied += 1
            }
        }
        if denied > 0 {
            printError("fate guard --git \(mode.rawValue): \(denied) fil(er) brøt regler som gjelder alle")
            return 1
        }
        return 0
    }

    /// Innholdet som skal vurderes, eller `nil` når det ikke finnes noe å vurdere: undermodul, eller
    /// (bare `tracked`) fil som er slettet i arbeidstreet. Alle andre lesefeil kastes.
    private static func content(of entry: FloorEntry, mode: GitMode, runner: GitRunner, root: String) throws -> Data? {
        switch (entry, mode) {
        case (.gitlink, _):
            return nil
        case (.regular(_, let blob), .staged), (.symlink(_, let blob), .staged):
            do throws(GitError) {
                return try runner.run(["cat-file", "blob", blob]).stdout
            } catch {
                throw FloorReadError(message: error.message)
            }
        case (.regular(let path, _), .tracked):
            do {
                return try Data(contentsOf: URL(fileURLWithPath: root).appending(path: path))
            } catch CocoaError.fileReadNoSuchFile {
                return nil
            }
        case (.symlink(let path, _), .tracked):
            let full = URL(fileURLWithPath: root).appending(path: path).path(percentEncoded: false)
            do {
                return Data(try FileManager.default.destinationOfSymbolicLink(atPath: full).utf8)
            } catch CocoaError.fileReadNoSuchFile {
                return nil
            }
        }
    }
}

private struct FloorReadError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
