import CryptoKit
import Foundation

/// Øyeblikksbilde tatt i `PreToolUse` før en skallkommando kjører.
///
/// - **`planFiles`:** fullt innhold av `plan/*.md` (direkte under `plan/`). Bare filer i `plan/`
///   rulles tilbake ved avvik.
/// - **`worktreeHashes`:** SHA-256-sjekksummer for resten av arbeidstreet. Brudd der nektes og
///   rapporteres, men rulles aldri tilbake, slik at parallelle skallkall eller bakgrunnsprosesser
///   ikke mister lovlig arbeid.
public struct ShellSnapshot: Sendable, Codable, Hashable {
    public let root: String
    public let hadExecutableNode: Bool
    public let planFiles: [String: String]
    public let worktreeHashes: [String: String]

    public init(root: String, hadExecutableNode: Bool, planFiles: [String: String], worktreeHashes: [String: String]) {
        self.root = root
        self.hadExecutableNode = hadExecutableNode
        self.planFiles = planFiles
        self.worktreeHashes = worktreeHashes
    }
}

/// En faktisk filendring i arbeidstreet (utenfor `plan/*.md`), oppdaget via SHA-256-sjekksum.
/// Utformet slik at FOM-14 kan hekte på vern for forfatterens tekst på samme etterkontroll.
public struct ShellWorktreeChange: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        case created, modified, deleted
    }

    public let rel: String
    public let kind: Kind

    public init(rel: String, kind: Kind) {
        self.rel = rel
        self.kind = kind
    }
}

/// Resultatet av etterkontrollen i `PostToolUse`.
public struct ShellAuditResult: Sendable, Hashable {
    public let decision: GuardDecision
    /// Filer i `plan/*.md` som ble rullet tilbake (eller slettet hvis de ble opprettet ulovlig).
    public let revertedPlanFiles: [String]
    /// Endrede/nye/slettede filer i resten av arbeidstreet (oppdaget via sjekksum, aldri rullet tilbake).
    public let changedWorktreeFiles: [ShellWorktreeChange]

    public init(decision: GuardDecision, revertedPlanFiles: [String] = [], changedWorktreeFiles: [ShellWorktreeChange] = []) {
        self.decision = decision
        self.revertedPlanFiles = revertedPlanFiles
        self.changedWorktreeFiles = changedWorktreeFiles
    }
}

/// Før/etter-kontroll for skallkommandoer (`PreToolUse` → `PostToolUse`).
///
/// Dette er det deterministiske hovedvernet for `approved` i `plan/*.md` og maskinstier i endrede
/// filer når en skallkommando har kjørt.
///
/// **Kjente grenser:** parallelle skallkall og bakgrunnsprosesser som endrer filer samtidig kan
/// blande seg inn i sjekksum-differansen. Derfor rulles bare `plan/*.md` tilbake, mens brudd i
/// resten av arbeidstreet bare nektes og rapporteres.
public enum ShellAudit {
    /// Kataloger som hoppes over ved sjekksum-skanning av arbeidstreet.
    static let ignoredDirectories: Set<String> = [".git", ".build", ".swiftpm"]

    /// Tar øyeblikksbilde før en skallkommando kjører og lagrer det utenfor git-sporing.
    @discardableResult
    public static func capture(root: String, callID: String?, reader: some RepoReader = FileSystemReader()) throws(GuardFailure) -> ShellSnapshot {
        let repo = RootedReader(root: root, base: reader)
        let hadExecutable: Bool
        if repo.kind(of: "plan") == .directory,
           let report = try? PlanChecker.check(at: "plan", reader: repo),
           let graph = report.graph {
            hadExecutable = !graph.executable.isEmpty
        } else {
            hadExecutable = false
        }

        let planFiles = readPlanFiles(root: root)
        let worktreeHashes = hashWorktree(root: root)
        let snapshot = ShellSnapshot(root: root, hadExecutableNode: hadExecutable,
                                     planFiles: planFiles, worktreeHashes: worktreeHashes)
        try save(snapshot, root: root, callID: callID)
        return snapshot
    }

    /// Sammenligner tilstanden på disk etter skallkommandoen med øyeblikksbildet.
    /// Ruller bare tilbake brudd i `plan/*.md`; brudd i resten av arbeidstreet nektes og rapporteres.
    public static func verify(
        root: String,
        callID: String?,
        extraWorktreeCheck: ((ShellWorktreeChange, String?) -> (GuardRule, String)?)? = nil
    ) -> ShellAuditResult {
        let fileURL = snapshotURL(root: root, callID: callID)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        guard let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(ShellSnapshot.self, from: data) else {
            return ShellAuditResult(decision: .deny(rule: nil, reason: "øyeblikksbilde før skallkommando mangler – feiler lukket"))
        }

        var violations: [(rule: GuardRule, reason: String)] = []
        var reverted: [String] = []

        // 1. plan/*.md: full sammenligning og tilbakerulling ved brudd.
        let currentPlan = readPlanFiles(root: root)
        let beforeReader = SnapshotPlanReader(planFiles: snapshot.planFiles)
        let allPlanKeys = Set(snapshot.planFiles.keys).union(currentPlan.keys).sorted()

        for rel in allPlanKeys {
            let before = snapshot.planFiles[rel]
            let after = currentPlan[rel]
            if before == after { continue }

            switch (before, after) {
            case (let oldText?, nil):
                // Slettet plan-fil: alltid forbudt gjennom skallet, rulles tilbake.
                if let err = restorePlanFile(root: root, rel: rel, content: oldText) {
                    violations.append((.protectApproved, "\(rel): slettet gjennom skallet – tilbakerulling av \(rel) feilet (\(err))"))
                } else {
                    reverted.append(rel)
                    violations.append((.protectApproved, "\(rel): slettet gjennom skallet – rullet tilbake"))
                }

            case (nil, let newText?):
                if let reason = checkPlanText(rel: rel, after: newText, beforeReader: beforeReader) {
                    if let err = removePlanFile(root: root, rel: rel) {
                        violations.append((reason.rule, "\(reason.message) – tilbakerulling (fjerning av \(rel)) feilet (\(err))"))
                    } else {
                        reverted.append(rel)
                        violations.append((reason.rule, "\(reason.message) – rullet tilbake (filen ble fjernet)"))
                    }
                }

            case (let oldText?, let newText?):
                if let reason = checkPlanText(rel: rel, after: newText, beforeReader: beforeReader) {
                    if let err = restorePlanFile(root: root, rel: rel, content: oldText) {
                        violations.append((reason.rule, "\(reason.message) – tilbakerulling av \(rel) feilet (\(err))"))
                    } else {
                        reverted.append(rel)
                        violations.append((reason.rule, "\(reason.message) – rullet tilbake"))
                    }
                }

            case (nil, nil):
                break
            }
        }

        // 2. Resten av arbeidstreet: bare SHA-256-sjekksummer. Nekt og rapporter, ALDRI rull tilbake.
        let currentHashes = hashWorktree(root: root)
        let allWorktreeKeys = Set(snapshot.worktreeHashes.keys).union(currentHashes.keys).sorted()
        var changes: [ShellWorktreeChange] = []

        for rel in allWorktreeKeys {
            let beforeHash = snapshot.worktreeHashes[rel]
            let afterHash = currentHashes[rel]
            if beforeHash == afterHash { continue }

            let kind: ShellWorktreeChange.Kind
            switch (beforeHash, afterHash) {
            case (nil, _?): kind = .created
            case (_?, _?): kind = .modified
            case (_?, nil): kind = .deleted
            case (nil, nil): continue
            }
            let change = ShellWorktreeChange(rel: rel, kind: kind)
            changes.append(change)

            if kind == .created || kind == .modified {
                let fullPath = root + "/" + rel
                let text = readUTF8TextFile(at: fullPath)
                if !snapshot.hadExecutableNode {
                    violations.append((.executableNode, "\(rel): endret gjennom skallet uten Executable node i plan/ (ikke rullet tilbake)"))
                }
                if let text, let hit = GuardEngine.firstMachinePath(in: text) {
                    violations.append((.noMachinePaths, "\(rel): inneholder maskinsti (\(hit)) skrevet gjennom skallet (ikke rullet tilbake)"))
                }
                if let extra = extraWorktreeCheck?(change, text) {
                    violations.append(extra)
                }
            } else if kind == .deleted, !snapshot.hadExecutableNode {
                violations.append((.executableNode, "\(rel): slettet gjennom skallet uten Executable node i plan/ (ikke rullet tilbake)"))
            }
        }

        guard !violations.isEmpty else {
            return ShellAuditResult(decision: .allow, revertedPlanFiles: [], changedWorktreeFiles: changes)
        }

        // Velg tydeligste primærregel (protect-approved > executable-node > no-machine-paths).
        let priority: [GuardRule] = [.protectApproved, .executableNode, .noMachinePaths]
        let primary = priority.first { r in violations.contains { $0.rule == r } } ?? violations[0].rule
        let summary = violations.map(\.reason).joined(separator: "; ")
        return ShellAuditResult(decision: .deny(rule: primary, reason: summary),
                                revertedPlanFiles: reverted,
                                changedWorktreeFiles: changes)
    }

    // MARK: - Hjelpere for plan/*.md

    private static func checkPlanText(rel: String, after: String, beforeReader: SnapshotPlanReader) -> (rule: GuardRule, message: String)? {
        let op = FileOperation.write(content: after, append: false)
        if let reason = GuardEngine.protectApproved(rel, op, beforeReader) {
            return (.protectApproved, reason)
        }
        if let reason = GuardEngine.noMachinePaths(rel, op) {
            return (.noMachinePaths, reason)
        }
        return nil
    }

    static func readPlanFiles(root: String) -> [String: String] {
        let planDir = root + "/plan"
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: planDir) else { return [:] }
        var out: [String: String] = [:]
        for name in entries.sorted() where name.hasSuffix(".md") && !name.hasPrefix(".") {
            let full = planDir + "/" + name
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: full, isDirectory: &isDir), !isDir.boolValue,
                  !isSymlink(full),
                  let data = FileManager.default.contents(atPath: full),
                  let text = String(data: data, encoding: .utf8) else { continue }
            out["plan/\(name)"] = text
        }
        return out
    }

    /// Returnerer `nil` ved vellykket tilbakerulling, ellers feilmeldingen.
    private static func restorePlanFile(root: String, rel: String, content: String) -> String? {
        let url = URL(fileURLWithPath: root).appending(path: rel)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(content.utf8).write(to: url, options: .atomic)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// Returnerer `nil` ved vellykket fjerning, ellers feilmeldingen.
    private static func removePlanFile(root: String, rel: String) -> String? {
        let url = URL(fileURLWithPath: root).appending(path: rel)
        do {
            try FileManager.default.removeItem(at: url)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: - Sjekksummer for resten av arbeidstreet

    static func hashWorktree(root: String) -> [String: String] {
        var hashes: [String: String] = [:]
        walkForHashes(base: root, relPrefix: "", into: &hashes)
        return hashes
    }

    private static func walkForHashes(base: String, relPrefix: String, into hashes: inout [String: String]) {
        let dir = relPrefix.isEmpty ? base : "\(base)/\(relPrefix)"
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return }
        for name in names.sorted() {
            if name == ".DS_Store" { continue }
            let rel = relPrefix.isEmpty ? name : "\(relPrefix)/\(name)"
            let full = "\(base)/\(rel)"
            if isSymlink(full) { continue }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: full, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                if relPrefix.isEmpty && ignoredDirectories.contains(name) { continue }
                walkForHashes(base: base, relPrefix: rel, into: &hashes)
            } else {
                // `plan/*.md` dekkes av fullt øyeblikksbilde, ikke sjekksum-listen.
                if GuardEngine.isPlanFile(rel) { continue }
                if let data = FileManager.default.contents(atPath: full) {
                    hashes[rel] = sha256Hex(data)
                }
            }
        }
    }

    private static func readUTF8TextFile(at path: String) -> String? {
        guard !isSymlink(path), let data = FileManager.default.contents(atPath: path), !data.contains(0) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func isSymlink(_ path: String) -> Bool {
        var s = stat()
        guard lstat(path, &s) == 0 else { return false }
        return (s.st_mode & S_IFMT) == S_IFLNK
    }

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Lagring av øyeblikksbilde under `.git/fate-guard/` (eller temp ved worktree)

    static func snapshotDirectory(root: String) -> URL {
        let dotGit = root + "/.git"
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: dotGit, isDirectory: &isDir), isDir.boolValue {
            return URL(fileURLWithPath: dotGit).appending(path: "fate-guard/snapshots")
        }
        let key = sha256Hex(Data(root.utf8)).prefix(16)
        return FileManager.default.temporaryDirectory.appending(path: "fate-guard-\(key)/snapshots")
    }

    static func snapshotURL(root: String, callID: String?) -> URL {
        let raw = (callID?.isEmpty == false ? callID! : "latest")
        let safe = String(raw.map { ($0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-")) ? $0 : "_" }.prefix(80))
        return snapshotDirectory(root: root).appending(path: "\(safe).json")
    }

    private static func save(_ snapshot: ShellSnapshot, root: String, callID: String?) throws(GuardFailure) {
        let dir = snapshotDirectory(root: root)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            pruneOldSnapshots(in: dir)
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: snapshotURL(root: root, callID: callID), options: .atomic)
        } catch {
            throw GuardFailure("kunne ikke lagre øyeblikksbilde før skallkommando (\(error.localizedDescription))")
        }
    }

    private static func pruneOldSnapshots(in dir: URL) {
        let cutoff = Date().addingTimeInterval(-3600)
        guard let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for url in urls where url.pathExtension == "json" {
            if let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, date < cutoff {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
}

/// Lettvekts `RepoReader` over før-tilstanden til `plan/*.md` fra et `ShellSnapshot`.
private struct SnapshotPlanReader: RepoReader {
    let planFiles: [String: String]

    func kind(of path: String) -> PathKind {
        if path == "plan" { return planFiles.isEmpty ? .missing : .directory }
        return planFiles[path] != nil ? .file : .missing
    }

    func read(_ path: String) throws(ReadError) -> String {
        guard let text = planFiles[path] else { throw ReadError(path: path, message: "finnes ikke i øyeblikksbildet") }
        return text
    }

    func list(_ directory: String) throws(ReadError) -> [String] {
        guard directory == "plan" else { throw ReadError(path: directory, message: "ikke i øyeblikksbildet") }
        return planFiles.keys.sorted().map { String($0.dropFirst(5)) }
    }

    func isExecutable(_ path: String) -> Bool { false }
}
