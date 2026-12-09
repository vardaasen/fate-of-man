import FateCore
import Foundation

/// Rått resultat fra ett git-prosesskall.
struct GitResult: Sendable, Equatable {
    let stdout: Data
    let stderr: Data
    let exitCode: Int32

    var stdoutText: String {
        String(decoding: stdout, as: UTF8.self)
    }

    var stderrText: String {
        String(decoding: stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Feil ved kjøring eller tolking av git-kommandoer.
enum GitError: Error, Sendable, Equatable {
    case launchFailed(String)
    case notAGitRepo(String)
    case commandFailed(args: [String], exitCode: Int32, stderr: String)
    case invalidOID(ref: String, output: String)
    case invalidDiffOutput(String)
    case unreadablePlanFile(oid: CommitOID, path: String)

    var message: String {
        switch self {
        case .launchFailed(let detail):
            return "kunne ikke starte git (\(detail))"
        case .notAGitRepo(let path):
            return "fant ikke git-repo fra \(path)"
        case .commandFailed(let args, let code, let stderr):
            let cmd = args.prefix(3).joined(separator: " ")
            return stderr.isEmpty
                ? "git \(cmd) feilet med exit \(code)"
                : "git \(cmd) feilet (exit \(code)): \(stderr)"
        case .invalidOID(let ref, let output):
            return "kunne ikke oppløse `\(ref)` til en gyldig commit-OID (fikk `\(output)`)"
        case .invalidDiffOutput(let detail):
            return "kunne ikke tolke git diff (\(detail))"
        case .unreadablePlanFile(let oid, let path):
            return "\(path) ved \(oid.short) er ikke gyldig UTF-8-tekst – feiler lukket"
        }
    }
}

/// Enkel tråd-sikker boks for å lese stderr parallelt med stdout uten pipe-vranglås.
private final class DataBox: @unchecked Sendable {
    var data = Data()
}

/// Felles git-prosesskaller for CLI-målet (`Foundation.Process`, ingen eksterne pakker).
/// `FateCore` starter aldri prosesser.
struct GitRunner: Sendable {
    let repo: String

    init(repo: String) {
        self.repo = repo
    }

    /// Kjører `git` med vilkårlige argumenter og returnerer hele resultatet.
    static func execute(_ args: [String]) throws(GitError) -> GitResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["git"] + args
        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardOutput = outPipe
        p.standardError = errPipe
        do {
            try p.run()
        } catch {
            throw .launchFailed(error.localizedDescription)
        }

        let errBox = DataBox()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            errBox.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        p.waitUntilExit()

        return GitResult(stdout: outData, stderr: errBox.data, exitCode: p.terminationStatus)
    }

    /// Finner fysisk repo-rot fra `start`.
    static func repoRoot(from start: String) throws(GitError) -> String {
        let result = try execute(["-C", start, "rev-parse", "--show-toplevel"])
        guard result.exitCode == 0 else {
            throw .notAGitRepo(start)
        }
        let top = result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !top.isEmpty, let physical = try? PathResolution.physical(top) else {
            throw .notAGitRepo(start)
        }
        return physical
    }

    /// Kjører `git -C <repo> <args>` og kaster `GitError.commandFailed` ved exit ≠ 0.
    func run(_ args: [String]) throws(GitError) -> GitResult {
        let result = try Self.execute(["-C", repo] + args)
        guard result.exitCode == 0 else {
            throw .commandFailed(args: args, exitCode: result.exitCode, stderr: result.stderrText)
        }
        return result
    }

    /// Kjører `git -C <repo> <args>` uten å kaste ved exit ≠ 0.
    func runAllowingFailure(_ args: [String]) throws(GitError) -> GitResult {
        try Self.execute(["-C", repo] + args)
    }

    /// Oppløser et ref-navn eller en hash til en validert `CommitOID`.
    func resolveCommit(_ ref: String) throws(GitError) -> CommitOID {
        let result = try run(["rev-parse", "--verify", "--end-of-options", "\(ref)^{commit}"])
        let trimmed = result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let oid = CommitOID(trimmed) else {
            throw .invalidOID(ref: ref, output: trimmed)
        }
        return oid
    }

    /// Finner `git merge-base` mellom to oppløste commits.
    func mergeBase(_ a: CommitOID, _ b: CommitOID) throws(GitError) -> CommitOID {
        let result = try run(["merge-base", a.rawValue, b.rawValue])
        let trimmed = result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let oid = CommitOID(trimmed) else {
            throw .invalidOID(ref: "merge-base \(a.short) \(b.short)", output: trimmed)
        }
        return oid
    }

    /// Alle commits i `base..head` i kronologisk rekkefølge (`--reverse`).
    func revList(base: CommitOID, head: CommitOID) throws(GitError) -> [CommitOID] {
        let result = try run(["rev-list", "--reverse", "\(base.rawValue)..\(head.rawValue)"])
        let lines = result.stdoutText.split(whereSeparator: \.isNewline)
        var out: [CommitOID] = []
        out.reserveCapacity(lines.count)
        for line in lines {
            let s = String(line).trimmingCharacters(in: .whitespaces)
            guard !s.isEmpty else { continue }
            guard let oid = CommitOID(s) else {
                throw .invalidOID(ref: "\(base.short)..\(head.short)", output: s)
            }
            out.append(oid)
        }
        return out
    }

    /// Leser rå blob-bytes for `<oid>:<path>`.
    func blob(at oid: CommitOID, path: String) throws(GitError) -> Data {
        try run(["cat-file", "blob", "\(oid.rawValue):\(path)"]).stdout
    }

    /// Leser en fil ved `<oid>` som `.text` eller `.binary` (samme NUL-sjekk som git-gulvet).
    func fileContent(at oid: CommitOID, path: String) throws(GitError) -> FileContent {
        let data = try blob(at: oid, path: path)
        if data.contains(0) {
            return .binary
        }
        guard let text = String(data: data, encoding: .utf8) else {
            return .binary
        }
        return .text(text)
    }

    /// Bygger et `PlanSnapshot` av alle `plan/*.md`-filer direkte under `plan/` ved `oid`.
    func planSnapshot(at oid: CommitOID) throws(GitError) -> PlanSnapshot {
        let result = try run(["ls-tree", "-z", "--name-only", oid.rawValue, "--", "plan/"])
        let paths = result.stdout
            .split(separator: 0)
            .map { String(decoding: $0, as: UTF8.self) }
            .filter { $0.hasPrefix("plan/") && $0.hasSuffix(".md") && !$0.dropFirst(5).contains("/") }
            .sorted()

        var files: [String: String] = [:]
        for path in paths {
            let data = try blob(at: oid, path: path)
            guard !data.contains(0), let text = String(data: data, encoding: .utf8) else {
                throw .unreadablePlanFile(oid: oid, path: path)
            }
            files[path] = text
        }
        return PlanSnapshot(files: files)
    }

    /// Nettodiff (`base..head`) uten rename-gjetting.
    func diffChanges(base: CommitOID, head: CommitOID) throws(GitError) -> [FileChange] {
        let result = try run(["diff", "--name-status", "--no-renames", "-z", base.rawValue, head.rawValue])
        return try parseNameStatus(result.stdout, at: head)
    }

    /// Filendringer innført av én enkelt commit `oid`.
    func commitChanges(at oid: CommitOID) throws(GitError) -> [FileChange] {
        let result = try run([
            "diff-tree", "--no-commit-id", "-r", "--no-renames",
            "-m", "--first-parent", "--root", "-z", "--name-status", oid.rawValue,
        ])
        return try parseNameStatus(result.stdout, at: oid)
    }

    private func parseNameStatus(_ data: Data, at oid: CommitOID) throws(GitError) -> [FileChange] {
        let tokens = data.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
        guard tokens.count.isMultiple(of: 2) else {
            throw .invalidDiffOutput("oddetall antall felter (\(tokens.count)) ved \(oid.short)")
        }
        var changes: [FileChange] = []
        changes.reserveCapacity(tokens.count / 2)
        var i = 0
        while i < tokens.count {
            let status = tokens[i]
            let path = tokens[i + 1]
            i += 2
            switch status {
            case "A":
                changes.append(FileChange(path: path, kind: .added(try fileContent(at: oid, path: path))))
            case "M", "T":
                changes.append(FileChange(path: path, kind: .modified(try fileContent(at: oid, path: path))))
            case "D":
                changes.append(FileChange(path: path, kind: .deleted))
            default:
                throw .invalidDiffOutput("uventet diff-status `\(status)` for `\(path)` ved \(oid.short)")
            }
        }
        return changes
    }
}
