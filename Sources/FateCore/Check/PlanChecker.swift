import Foundation

/// Lesetilgang til et repo. Bare lesing, så skanneren og sjekken er skrivebeskyttet per konstruksjon.
public protocol RepoReader: Sendable {
    func kind(of path: String) -> PathKind
    func read(_ path: String) throws(ReadError) -> String
    /// Navnene på oppføringene i en katalog (ikke rekursivt).
    func list(_ directory: String) throws(ReadError) -> [String]
    /// Om filen finnes og er kjørbar (hooks).
    func isExecutable(_ path: String) -> Bool
    /// Om stien selv er en symbolsk lenke (uten å følge den). `walk` går ikke inn i lenkede kataloger.
    func isSymbolicLink(_ path: String) -> Bool
    /// Filens bytes uten dekoding, for regler som gjelder ugyldig UTF-8, BOM og linjeskift
    /// (fate-innhold, `docs/schema/content.md`).
    func data(_ path: String) throws(ReadError) -> [UInt8]
}

extension RepoReader {
    /// Lesere uten symlenker (git-snapshot, minne) har ingen.
    public func isSymbolicLink(_ path: String) -> Bool { false }

    /// Lesere som bare har tekst (git-snapshot, minne), gir tekstens UTF-8.
    public func data(_ path: String) throws(ReadError) -> [UInt8] { Array(try read(path).utf8) }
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

    public func data(_ path: String) throws(ReadError) -> [UInt8] {
        guard let data = FileManager.default.contents(atPath: path) else {
            throw ReadError(path: path, message: "kan ikke lese filen")
        }
        return Array(data)
    }

    public func isExecutable(_ path: String) -> Bool {
        kind(of: path) == .file && FileManager.default.isExecutableFile(atPath: path)
    }

    /// `attributesOfItem` bruker `lstat`, så lenken selv undersøkes, ikke målet.
    public func isSymbolicLink(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeSymbolicLink
    }
}

/// Leser relative stier under en rot, slik at stier i rapporter blir relative til repoet.
public struct RootedReader<Base: RepoReader>: RepoReader {
    public let root: String
    public let base: Base

    public init(root: String, base: Base) {
        self.root = root.count > 1 && root.hasSuffix("/") ? String(root.dropLast()) : root
        self.base = base
    }

    public func full(_ path: String) -> String {
        path.isEmpty || path == "." ? root : "\(root)/\(path)"
    }

    public func kind(of path: String) -> PathKind { base.kind(of: full(path)) }

    public func read(_ path: String) throws(ReadError) -> String {
        do { return try base.read(full(path)) }
        catch { throw ReadError(path: path, message: error.message) }
    }

    public func list(_ directory: String) throws(ReadError) -> [String] {
        do { return try base.list(full(directory)) }
        catch { throw ReadError(path: directory, message: error.message) }
    }

    public func isExecutable(_ path: String) -> Bool { base.isExecutable(full(path)) }

    public func data(_ path: String) throws(ReadError) -> [UInt8] {
        do { return try base.data(full(path)) }
        catch { throw ReadError(path: path, message: error.message) }
    }

    public func isSymbolicLink(_ path: String) -> Bool { base.isSymbolicLink(full(path)) }
}

extension RepoReader {
    /// Leser en fil, eller `nil` hvis den mangler eller ikke kan leses.
    func text(_ path: String) -> String? {
        guard kind(of: path) == .file else { return nil }
        return try? read(path)
    }

    /// Alle filer under en katalog (rekursivt, uten skjulte oppføringer), sortert. Stiene er
    /// relative som `directory`. Symlenker til kataloger følges ikke: de kan peke ut av repoet
    /// eller oppover i en ring. Det gjelder også `directory` selv og hvert ledd i stien dit
    /// (`.github` i `.github/workflows`). Symlenker til filer tas med.
    func walk(_ directory: String, where include: (String) -> Bool = { _ in true }) -> [String] {
        guard !hasLinkedComponent(directory) else { return [] }
        return walkTree(directory, where: include)
    }

    /// Sann når et ledd i den relative stien (`a`, `a/b`, `a/b/c`) er en symlenke. Roten selv
    /// (`""` eller `"."`) regnes ikke med.
    private func hasLinkedComponent(_ directory: String) -> Bool {
        var prefix = ""
        for part in directory.split(separator: "/") where part != "." {
            prefix = prefix.isEmpty ? String(part) : "\(prefix)/\(part)"
            if isSymbolicLink(prefix) { return true }
        }
        return false
    }

    private func walkTree(_ directory: String, where include: (String) -> Bool) -> [String] {
        guard kind(of: directory) == .directory, let names = try? list(directory) else { return [] }
        var out: [String] = []
        for name in names.sorted() where !name.hasPrefix(".") {
            let path = directory.isEmpty ? name : "\(directory)/\(name)"
            switch kind(of: path) {
            case .directory where isSymbolicLink(path): break
            case .directory: out += walkTree(path, where: include)
            case .file where include(path): out.append(path)
            default: break
            }
        }
        return out
    }
}

/// Resultatet for én fil.
public struct FileCheck: Sendable, Hashable {
    public let path: String
    public let validation: NodeValidation
    /// Avtrykket av nøyaktig den teksten som ble validert. Flatene bruker det som stale-vern, så
    /// det må ikke regnes av en ny lesing av fila.
    public let fingerprint: FileFingerprint

    public var node: PlanNode? { validation.node }
    public var diagnostics: [Diagnostic] { validation.diagnostics }
    public var ok: Bool { node != nil }
}

/// Hvordan det gikk med grafreglene (G1–G5) i en `fate check`.
public enum GraphOutcome: Sendable, Hashable {
    /// Sjekken gjaldt én fil, ikke en katalog: grafreglene gjelder ikke.
    case notApplicable
    /// Minst én fil bryter filreglene, så grafen ble ikke bygd.
    case skipped
    /// Katalogen består alle reglene. Katalogen er den grafen er bygd av.
    case valid(PlanGraph, catalog: PlanCatalog)
    /// Grafreglene er brutt; aldri tom liste.
    case invalid([Diagnostic])
}

/// Resultatet av `fate check`.
public struct CheckReport: Sendable, Hashable {
    public let files: [FileCheck]
    public let outcome: GraphOutcome

    /// Satt når en katalog består alle reglene.
    public var graph: PlanGraph? {
        if case .valid(let graph, _) = outcome { graph } else { nil }
    }

    /// Brudd på G1–G5. Tom når grafreglene ikke ble sjekket eller er oppfylt.
    public var graphDiagnostics: [Diagnostic] {
        if case .invalid(let diagnostics) = outcome { diagnostics } else { [] }
    }

    public var rulesChecked: [Rule] {
        switch outcome {
        case .notApplicable, .skipped: Rule.fileRules
        case .valid, .invalid: Rule.allCases
        }
    }

    /// Regler som ikke ble sjekket, for eksempel grafreglene når en fil bryter filreglene.
    public var rulesSkipped: [Rule] {
        switch outcome {
        case .notApplicable, .skipped: Rule.graphRules
        case .valid, .invalid: []
        }
    }

    public var diagnostics: [Diagnostic] { files.flatMap(\.diagnostics) + graphDiagnostics }
    public var ok: Bool { diagnostics.isEmpty }
}

public enum PlanChecker {
    /// Sjekker en plan-katalog mot alle reglene, eller én fil mot filreglene (F, I1).
    /// Grafreglene (G1–G5) sjekkes bare når alle filene i katalogen består filreglene;
    /// ellers står de i `rulesSkipped`.
    public static func check(at path: String, reader: some RepoReader = FileSystemReader()) throws(ReadError) -> CheckReport {
        let isDirectory: Bool
        let paths: [String]
        switch reader.kind(of: path) {
        case .missing:
            throw ReadError(path: path, message: "finnes ikke")
        case .file:
            isDirectory = false
            paths = [path]
        case .directory:
            isDirectory = true
            let base = path.hasSuffix("/") ? String(path.dropLast()) : path
            paths = try reader.list(path)
                .filter { $0.hasSuffix(".md") && !$0.hasPrefix(".") }
                .sorted()
                .map { "\(base)/\($0)" }
                .filter { reader.kind(of: $0) == .file }
            if paths.isEmpty { throw ReadError(path: path, message: "ingen *.md-filer i katalogen") }
        }

        var files: [FileCheck] = []
        var entries: [PlanCatalog.Entry] = []
        for p in paths {
            let text = try reader.read(p)
            let validation = NodeValidator.validate(text: text, file: p)
            files.append(FileCheck(path: p, validation: validation, fingerprint: FileFingerprint(text: text)))
            if case .valid(let node) = validation {
                entries.append(PlanCatalog.Entry(path: p, node: node))
            }
        }

        guard isDirectory else { return CheckReport(files: files, outcome: .notApplicable) }
        guard entries.count == files.count else { return CheckReport(files: files, outcome: .skipped) }

        let catalog = PlanCatalog(entries: entries)
        do throws(GraphViolations) {
            return CheckReport(files: files, outcome: .valid(try PlanGraph(catalog), catalog: catalog))
        } catch {
            return CheckReport(files: files, outcome: .invalid(error.diagnostics))
        }
    }
}
