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
    case notAGitRepo(path: String, stderr: String)
    case commandFailed(args: [String], exitCode: Int32, stderr: String)
    case invalidOID(ref: String, output: String)
    case invalidDiffOutput(String)
    case unreadablePlanFile(oid: CommitOID, path: String)
    case invalidTreeOutput(oid: CommitOID, path: String, output: String)
    case invalidDeclaration(oid: CommitOID, path: String, reasons: [String])
    case unreadableContent(oid: CommitOID, path: String, reason: String)
    case rejectedIndex(path: String, reason: String)

    var message: String {
        switch self {
        case .launchFailed(let detail):
            return "kunne ikke starte git (\(detail))"
        case .notAGitRepo(let path, let stderr):
            return stderr.isEmpty ? "fant ikke git-repo fra \(path)" : "fant ikke git-repo fra \(path) (git: \(stderr))"
        case .commandFailed(let args, let code, let stderr):
            let cmd = args.prefix(3).joined(separator: " ")
            return stderr.isEmpty
                ? "git \(cmd) feilet med exit \(code)"
                : "git \(cmd) feilet (exit \(code)): \(stderr)"
        case .invalidOID(let ref, let output):
            return "kunne ikke oppløse `\(ref)` til en gyldig commit-OID (fikk `\(output)`)"
        case .invalidTreeOutput(let oid, let path, let output):
            return "uventet utdata fra `git ls-tree` for \(path) ved \(oid.rawValue): `\(output)`"
        case .invalidDeclaration(let oid, let path, let reasons):
            return "\(path) ved \(oid.rawValue) kan ikke leses, så gaten vet ikke hvor loggene er: \(reasons.joined(separator: "; "))"
        case .unreadableContent(let oid, let path, let reason):
            return "\(path) ved \(oid.rawValue) kunne ikke leses fra git-treet for kontrollen av fate-innholdet (\(reason)) – feiler lukket"
        case .invalidDiffOutput(let detail):
            return "kunne ikke tolke git diff (\(detail))"
        case .unreadablePlanFile(let oid, let path):
            return "\(path) ved \(oid.short) er ikke gyldig UTF-8-tekst – feiler lukket"
        case .rejectedIndex(let path, let reason):
            return "GIT_INDEX_FILE=`\(path)` \(reason) – feiler lukket"
        }
    }
}

/// Enkel tråd-sikker boks for å lese stderr parallelt med stdout uten pipe-vranglås.
private final class DataBox: @unchecked Sendable {
    var data = Data()
}

/// Én commit fra `git rev-list --parents` med antall foreldre.
struct CommitEntry: Sendable, Equatable {
    let oid: CommitOID
    let parentCount: Int
}

/// Hvilket git-miljø en prosess får. Repoet velges alltid med `-C <repo>`, så variabler som peker
/// git til et annet repo, fjernes. Bare git-gulvet for staged filer trenger hookens index.
enum GitEnvironment: Sendable, Equatable {
    /// Fjerner `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` og `GIT_OBJECT_DIRECTORY`
    /// (`fate gate`, `fate merge`, `fate init` og `guard --git tracked`).
    case isolated
    /// Som `isolated`, men `GIT_INDEX_FILE` settes til denne absolutte stien. `git commit -a` og
    /// `git commit <sti>` gir pre-commit en egen index; uten den leser gulvet den gamle `.git/index`.
    case hookIndex(absolutePath: String)

    /// Variablene som fjernes fra arvet miljø i begge tilfeller.
    static let repoSelectors = ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY"]

    /// Hookens `GIT_INDEX_FILE` for `guard --git staged`. Uten variabelen gjelder `isolated`, slik at
    /// `.git/index` brukes som vanlig. En relativ sti løses mot `cwd` (hookens arbeidskatalog). Stien
    /// godtas bare når fila finnes og ligger under `gitDir` (fysisk sti til målrepoets git-katalog);
    /// ellers ville `git diff --cached` lest en tom eller fremmed index og sluppet alt gjennom.
    static func stagedIndex(from environment: [String: String], cwd: String, gitDir: String) throws(GitError) -> GitEnvironment {
        guard let raw = environment["GIT_INDEX_FILE"], !raw.isEmpty else {
            return .isolated
        }
        let absolute = raw.hasPrefix("/") ? raw : cwd + "/" + raw
        guard FileSystemReader().kind(of: absolute) == .file, let physical = try? PathResolution.physical(absolute) else {
            throw .rejectedIndex(path: raw, reason: "finnes ikke som fil")
        }
        guard physical.hasPrefix(gitDir + "/") else {
            throw .rejectedIndex(path: raw, reason: "hører ikke til repoet (\(gitDir))")
        }
        return .hookIndex(absolutePath: physical)
    }

    /// Miljøet prosessen får, bygd fra `inherited`.
    func apply(to inherited: [String: String]) -> [String: String] {
        var env = inherited
        for key in Self.repoSelectors {
            env.removeValue(forKey: key)
        }
        if case .hookIndex(let path) = self {
            env["GIT_INDEX_FILE"] = path
        }
        return env
    }
}

/// Felles git-prosesskaller for CLI-målet (`Foundation.Process`, ingen eksterne pakker).
/// `FateCore` starter aldri prosesser.
struct GitRunner: Sendable {
    let repo: String
    let environment: GitEnvironment

    init(repo: String, environment: GitEnvironment) {
        self.repo = repo
        self.environment = environment
    }

    /// Kjører `git` med vilkårlige argumenter og returnerer hele resultatet.
    static func execute(_ args: [String], environment: GitEnvironment) throws(GitError) -> GitResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["git"] + args
        p.environment = environment.apply(to: ProcessInfo.processInfo.environment)
        let outPipe = Pipe()
        let errPipe = Pipe()
        p.standardInput = FileHandle.nullDevice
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
    static func repoRoot(from start: String, environment: GitEnvironment) throws(GitError) -> String {
        let result = try execute(["-C", start, "rev-parse", "--show-toplevel"], environment: environment)
        guard result.exitCode == 0 else {
            throw .notAGitRepo(path: start, stderr: result.stderrText)
        }
        let top = result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !top.isEmpty, let physical = try? PathResolution.physical(top) else {
            throw .notAGitRepo(path: start, stderr: "")
        }
        return physical
    }

    /// Kjører `git -C <repo> <args>` og kaster `GitError.commandFailed` ved exit ≠ 0.
    func run(_ args: [String]) throws(GitError) -> GitResult {
        let result = try Self.execute(["-C", repo] + args, environment: environment)
        guard result.exitCode == 0 else {
            throw .commandFailed(args: args, exitCode: result.exitCode, stderr: result.stderrText)
        }
        return result
    }

    /// Kjører `git -C <repo> <args>` uten å kaste ved exit ≠ 0.
    func runAllowingFailure(_ args: [String]) throws(GitError) -> GitResult {
        try Self.execute(["-C", repo] + args, environment: environment)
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

    /// Alle commits i `base..head` i kronologisk rekkefølge (`--reverse`), med antall foreldre.
    func revListWithParents(base: CommitOID, head: CommitOID) throws(GitError) -> [CommitEntry] {
        let result = try run(["rev-list", "--reverse", "--parents", "\(base.rawValue)..\(head.rawValue)"])
        let lines = result.stdoutText.split(whereSeparator: \.isNewline)
        var out: [CommitEntry] = []
        out.reserveCapacity(lines.count)
        for line in lines {
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard let first = parts.first else { continue }
            let raw = String(first)
            guard let oid = CommitOID(raw) else {
                throw .invalidOID(ref: "\(base.short)..\(head.short)", output: raw)
            }
            out.append(CommitEntry(oid: oid, parentCount: max(0, parts.count - 1)))
        }
        return out
    }

    /// Nåværende sjekket-ut gren (kort navn), eller `nil` ved detached HEAD.
    func currentBranch() throws(GitError) -> String? {
        let result = try runAllowingFailure(["symbolic-ref", "--quiet", "HEAD"])
        if result.exitCode == 1 {
            return nil
        }
        guard result.exitCode == 0 else {
            throw .commandFailed(args: ["symbolic-ref", "--quiet", "HEAD"], exitCode: result.exitCode, stderr: result.stderrText)
        }
        let ref = result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "refs/heads/"
        guard ref.hasPrefix(prefix) else {
            return nil
        }
        return String(ref.dropFirst(prefix.count))
    }

    /// Fysisk sti til repoets git-katalog (`.git`, eller `.git/worktrees/<navn>` i en worktree).
    func gitDir() throws(GitError) -> String {
        let raw = try run(["rev-parse", "--absolute-git-dir"]).stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, let physical = try? PathResolution.physical(raw) else {
            throw .commandFailed(args: ["rev-parse", "--absolute-git-dir"], exitCode: 0, stderr: "ugyldig sti `\(raw)`")
        }
        return physical
    }

    /// Verdien av `key` i repoets lokale config, eller `nil` når den ikke er satt (exit 1).
    /// Andre feil, som en ødelagt config-fil, kastes i stedet for å tolkes som «ikke satt».
    func localConfig(_ key: String) throws(GitError) -> String? {
        let args = ["config", "--local", "--get", key]
        let result = try runAllowingFailure(args)
        switch result.exitCode {
        case 0: return result.stdoutText.trimmingCharacters(in: .whitespacesAndNewlines)
        case 1: return nil
        default: throw .commandFailed(args: args, exitCode: result.exitCode, stderr: result.stderrText)
        }
    }

    /// Sann når index og arbeidstre ikke har ucommittete eller usporede endringer.
    func isWorkingTreeClean() throws(GitError) -> Bool {
        try run(["status", "--porcelain"]).stdout.isEmpty
    }

    /// Henter `branch` fra `source` (lokal klone eller remote) til `refs/fate/incoming/<branch>`
    /// uten tagger, og returnerer den oppløste commit-OID-en.
    func fetchBranch(from source: String, branch: String) throws(GitError) -> CommitOID {
        _ = try run(["check-ref-format", "--branch", branch])
        let incomingRef = "refs/fate/incoming/\(branch)"
        _ = try run(["fetch", "--no-tags", "--", source, "+refs/heads/\(branch):\(incomingRef)"])
        return try resolveCommit(incomingRef)
    }

    /// Sann når `ancestor` er en forfar til `descendant` (dvs. fast-forward er mulig).
    func isAncestor(_ ancestor: CommitOID, of descendant: CommitOID) throws(GitError) -> Bool {
        let result = try runAllowingFailure(["merge-base", "--is-ancestor", ancestor.rawValue, descendant.rawValue])
        switch result.exitCode {
        case 0: return true
        case 1: return false
        default:
            throw .commandFailed(
                args: ["merge-base", "--is-ancestor", ancestor.short, descendant.short],
                exitCode: result.exitCode,
                stderr: result.stderrText
            )
        }
    }

    /// Utfører `git merge --ff-only <targetOID>`.
    func mergeFastForward(_ targetOID: CommitOID) throws(GitError) {
        _ = try run(["merge", "--ff-only", targetOID.rawValue])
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

    /// Leser modus og bytes for `path` i treet ved `oid` med `git ls-tree` og `git cat-file blob`, eller
    /// `nil` når stien ikke finnes. Navnet sammenlignes byte for byte. Kataloger og undermoduler
    /// får tomme bytes; for en symlenke er bytene lenkemålet.
    func treeEntry(at oid: CommitOID, path: String) throws(GitError) -> TreeEntry? {
        let output = try run(["ls-tree", "-z", "--full-tree", oid.rawValue, "--", path]).stdout
        let records = output.split(separator: 0, omittingEmptySubsequences: true)
        let matches = records.filter { record in
            guard let tab = record.firstIndex(of: 0x09) else { return false }
            return Data(record[record.index(after: tab)...]) == Data(path.utf8)
        }
        guard let record = matches.first else { return nil }
        let invalid = GitError.invalidTreeOutput(oid: oid, path: path, output: String(decoding: record, as: UTF8.self))
        guard matches.count == 1, let tab = record.firstIndex(of: 0x09) else { throw invalid }
        let fields = record[record.startIndex..<tab].split(separator: 0x20)
        guard fields.count == 3,
              let mode = GitTreeMode(rawValue: String(decoding: fields[0], as: UTF8.self)) else {
            throw invalid
        }
        guard mode == .regular || mode == .executable || mode == .symlink else {
            return TreeEntry(mode: mode, bytes: Data())
        }
        let object = String(decoding: fields[2], as: UTF8.self)
        return TreeEntry(mode: mode, bytes: try run(["cat-file", "blob", object]).stdout)
    }

    /// Leser loggene direkte i `dir` ved `oid` (`<dir>/<navn>.jsonl`) med modus og bytes. Er `dir` ikke en
    /// katalog i treet, gir `git ls-tree` ingen oppføringer, og treet har ingen logger. En post uten
    /// tabulator eller med ukjent modus gir `invalidTreeOutput`.
    func logTree(at oid: CommitOID, dir: String) throws(GitError) -> LogTree {
        LogTree(entries: try directoryEntries(at: oid, dir: dir, suffix: ".jsonl"))
    }

    /// Innholdsfilene (`.md` direkte i hver katalog i `dirs`) ved `oid`, med hele stien som nøkkel.
    func contentFiles(at oid: CommitOID, dirs: [String]) throws(GitError) -> [Data: TreeEntry] {
        var files: [Data: TreeEntry] = [:]
        for dir in dirs {
            for (name, entry) in try directoryEntries(at: oid, dir: dir, suffix: ".md") {
                files[Data("\(dir)/".utf8) + name] = entry
            }
        }
        return files
    }

    /// Oppføringene direkte i `dir` ved `oid` med navn som slutter på `suffix` (og er lengre enn det),
    /// med modus og bytes, og navnet som rå bytes. Er `dir` ikke en katalog i treet, gir
    /// `git ls-tree` ingen oppføringer. En post uten tabulator eller med ukjent modus gir
    /// `invalidTreeOutput`.
    private func directoryEntries(at oid: CommitOID, dir: String, suffix: String) throws(GitError) -> [Data: TreeEntry] {
        let prefix = Data("\(dir)/".utf8)
        let suffix = Data(suffix.utf8)
        let output = try run(["ls-tree", "-z", "--full-tree", oid.rawValue, "--", "\(dir)/"]).stdout
        var entries: [Data: TreeEntry] = [:]
        for record in output.split(separator: 0, omittingEmptySubsequences: true) {
            let invalid = GitError.invalidTreeOutput(oid: oid, path: dir, output: String(decoding: record, as: UTF8.self))
            guard let tab = record.firstIndex(of: 0x09) else { throw invalid }
            let path = Data(record[record.index(after: tab)...])
            guard path.starts(with: prefix) else { throw invalid }
            let name = Data(path.dropFirst(prefix.count))
            guard !name.contains(0x2F), name.count > suffix.count, name.suffix(suffix.count) == suffix else { continue }
            let fields = record[record.startIndex..<tab].split(separator: 0x20)
            guard fields.count == 3,
                  let mode = GitTreeMode(rawValue: String(decoding: fields[0], as: UTF8.self)) else {
                throw invalid
            }
            let bytes: Data
            switch mode {
            case .regular, .executable, .symlink:
                bytes = try run(["cat-file", "blob", String(decoding: fields[2], as: UTF8.self)]).stdout
            case .tree, .gitlink:
                bytes = Data()
            }
            entries[name] = TreeEntry(mode: mode, bytes: bytes)
        }
        return entries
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

    /// Filendringer innført av én enkelt (ikke-merge) commit `oid`.
    func commitChanges(at oid: CommitOID) throws(GitError) -> [FileChange] {
        let result = try run([
            "diff-tree", "--no-commit-id", "-r", "--no-renames",
            "--root", "-z", "--name-status", oid.rawValue,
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
