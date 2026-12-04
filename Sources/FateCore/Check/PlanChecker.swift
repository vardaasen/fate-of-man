import Foundation

/// Lesetilgang til et repo. Bare lesing, så skanneren og sjekken er skrivebeskyttet per konstruksjon.
public protocol RepoReader: Sendable {
    func kind(of path: String) -> PathKind
    func read(_ path: String) throws(ReadError) -> String
    /// Navnene på oppføringene i en katalog (ikke rekursivt).
    func list(_ directory: String) throws(ReadError) -> [String]
}

public enum PathKind: Sendable, Hashable { case file, directory, missing }

public struct ReadError: Error, Sendable, Hashable {
    public let path: String
    public let message: String
}

/// Standard `RepoReader` mot filsystemet.
public struct FileSystemReader: RepoReader {
    public init() {}

    public func kind(of path: String) -> PathKind {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { return .missing }
        return isDir.boolValue ? .directory : .file
    }

    public func read(_ path: String) throws(ReadError) -> String {
        guard let data = FileManager.default.contents(atPath: path) else {
            throw ReadError(path: path, message: "kan ikke lese filen")
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw ReadError(path: path, message: "filen er ikke gyldig UTF-8")
        }
        return text
    }

    public func list(_ directory: String) throws(ReadError) -> [String] {
        do { return try FileManager.default.contentsOfDirectory(atPath: directory) }
        catch { throw ReadError(path: directory, message: "kan ikke liste katalogen") }
    }
}

/// Resultatet for én fil.
public struct FileCheck: Sendable, Hashable {
    public let path: String
    public let node: PlanNode?
    public let diagnostics: [Diagnostic]
    public var ok: Bool { diagnostics.isEmpty }
}

/// Resultatet av `fate check`.
public struct CheckReport: Sendable, Hashable {
    public let files: [FileCheck]
    public let rulesChecked: [Rule]
    public var diagnostics: [Diagnostic] { files.flatMap(\.diagnostics) }
    public var ok: Bool { diagnostics.isEmpty }
}

public enum PlanChecker {
    /// Sjekker en plan-fil eller alle `*.md` direkte i en katalog mot filreglene (F, I1).
    /// Grafreglene (G1–G5) kommer i snitt 2.
    public static func checkFiles(at path: String, reader: some RepoReader = FileSystemReader()) throws(ReadError) -> CheckReport {
        let paths: [String]
        switch reader.kind(of: path) {
        case .missing:
            throw ReadError(path: path, message: "finnes ikke")
        case .file:
            paths = [path]
        case .directory:
            let base = path.hasSuffix("/") ? String(path.dropLast()) : path
            paths = try reader.list(path)
                .filter { $0.hasSuffix(".md") && !$0.hasPrefix(".") }
                .sorted()
                .map { "\(base)/\($0)" }
                .filter { reader.kind(of: $0) == .file }
            if paths.isEmpty { throw ReadError(path: path, message: "ingen *.md-filer i katalogen") }
        }

        var files: [FileCheck] = []
        for p in paths {
            let validation = NodeValidator.validate(text: try reader.read(p), file: p)
            files.append(FileCheck(path: p, node: validation.node, diagnostics: validation.diagnostics))
        }
        return CheckReport(files: files, rulesChecked: Rule.fileRules)
    }
}
