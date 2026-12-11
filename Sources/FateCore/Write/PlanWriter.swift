import CryptoKit
import Foundation

/// Fingeravtrykk av en plan-fils innhold (SHA-256). Den som viser en node, tar vare på avtrykket.
/// Skrivingen avvises hvis filen er endret på disk siden (optimistisk samtidighet).
public struct FileFingerprint: Sendable, Hashable, CustomStringConvertible {
    public let sha256: String

    public init(text: String) {
        sha256 = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public var description: String { String(sha256.prefix(12)) }
}

/// Den eneste skriveveien for plan-filer. Holdt adskilt fra ``RepoReader``, som er skrivebeskyttet.
public protocol PlanFileWriter: Sendable {
    /// Erstatter hele filen atomisk: enten står det gamle innholdet, eller det nye.
    func replace(_ path: String, with text: String) throws(PlanFileWriteFailure)
}

public struct PlanFileWriteFailure: Error, Sendable, Hashable {
    public let path: String
    public let message: String
}

/// Skriver til en skjult temp-fil i samme katalog, med samme filrettigheter, og gjør `rename(2)`.
/// Temp-filen begynner med `.`, så `PlanChecker` overser den hvis den skulle bli liggende.
public struct AtomicFileWriter: PlanFileWriter {
    public init() {}

    public func replace(_ path: String, with text: String) throws(PlanFileWriteFailure) {
        let url = URL(fileURLWithPath: path)
        let temp = url.deletingLastPathComponent()
            .appending(path: ".\(url.lastPathComponent).fate-\(UUID().uuidString).tmp")
        let fm = FileManager.default
        let permissions = (try? fm.attributesOfItem(atPath: path)[.posixPermissions]) ?? 0o644

        guard fm.createFile(atPath: temp.path, contents: Data(text.utf8),
                            attributes: [.posixPermissions: permissions]) else {
            throw PlanFileWriteFailure(path: path, message: "kan ikke lage temp-fil")
        }
        if let handle = try? FileHandle(forWritingTo: temp) {
            try? handle.synchronize()
            try? handle.close()
        }
        guard rename(temp.path, path) == 0 else {
            let reason = String(cString: strerror(errno))
            try? fm.removeItem(at: temp)
            throw PlanFileWriteFailure(path: path, message: "rename feilet: \(reason)")
        }
    }
}

public enum PlanWriteError: Error, Sendable, Hashable {
    case read(ReadError)
    /// Planen bryter fil- eller grafreglene allerede før endringen.
    case planInvalid([Diagnostic])
    case nodeMissing(NodeID)
    /// Filen er endret på disk siden avtrykket ble tatt.
    case stale(path: String)
    /// `resume` krever at noden er Eligible.
    case notEligible(NodeID)
    case transition(TransitionError)
    case patch(String)
    /// Grafen ville brutt G1–G5 etter endringen.
    case graph([Diagnostic])
    case write(PlanFileWriteFailure)
}

public struct PlanWriteResult: Sendable, Hashable {
    public let path: String
    public let node: PlanNode
    public let fingerprint: FileFingerprint
}

/// Utfører menneskehandlinger på `plan/` som én atomisk skriving per handling.
public enum PlanWriter {
    /// Leser planen, sjekker avtrykket, utfører overgangen med `Actor.human`, patcher bare
    /// `status:`/`approved:`, validerer filen og hele grafen på nytt, og skriver atomisk.
    @discardableResult
    public static func apply(_ action: HumanAction, to id: NodeID, planDir: String,
                             expecting fingerprint: FileFingerprint,
                             reader: some RepoReader = FileSystemReader(),
                             writer: some PlanFileWriter = AtomicFileWriter()) throws(PlanWriteError) -> PlanWriteResult {
        let report: CheckReport
        do { report = try PlanChecker.check(at: planDir, reader: reader) }
        catch { throw .read(error) }
        guard case .valid(let graph, let catalog) = report.outcome else { throw .planInvalid(report.diagnostics) }
        guard let node = graph.node(id), let path = graph.path(id) else { throw .nodeMissing(id) }

        let text = try read(path, reader)
        guard FileFingerprint(text: text) == fingerprint else { throw .stale(path: path) }

        guard let transition = graph.transition(for: action, on: id) else { throw .notEligible(id) }
        let next: PlanNode
        do { next = try node.applying(transition, by: .human) }
        catch { throw .transition(error) }

        let patched: String
        do { patched = try FrontmatterPatch.patch(text, status: next.state.status, approved: next.state.approved) }
        catch { throw .patch(error.message) }

        let validation = NodeValidator.validate(text: patched, file: path)
        guard case .valid(let patchedNode) = validation, patchedNode == next else {
            throw .patch("filen etter endringen gir ikke forventet node: "
                         + validation.diagnostics.map(\.message).joined(separator: "; "))
        }

        // Samme katalog som grafen ble bygd av, med den endrede noden byttet inn.
        let entries = catalog.entries.map { entry in
            entry.path == path ? PlanCatalog.Entry(path: path, node: next) : entry
        }
        do { _ = try PlanGraph(PlanCatalog(entries: entries)) }
        catch { throw .graph(error.diagnostics) }

        // Smalt vindu: sjekk avtrykket en gang til rett før skrivingen.
        guard FileFingerprint(text: try read(path, reader)) == fingerprint else { throw .stale(path: path) }
        do { try writer.replace(path, with: patched) }
        catch { throw .write(error) }

        return PlanWriteResult(path: path, node: next, fingerprint: FileFingerprint(text: patched))
    }

    private static func read(_ path: String, _ reader: some RepoReader) throws(PlanWriteError) -> String {
        do { return try reader.read(path) }
        catch { throw .read(error) }
    }
}
