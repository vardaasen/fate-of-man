import Foundation

/// Ett øyeblikksbilde av et repo: plan-sjekk, skanning og fingeravtrykk per plan-fil. Flatene
/// (FateMonitor og `fate tui`) bruker avtrykkene, så en handling på en utdatert visning avvises
/// (`stale`).
public struct RepoSnapshot: Sendable {
    public let planDir: String
    public let report: CheckReport
    public let scan: Result<ScanReport, ScanError>
    public let fingerprints: [String: FileFingerprint]

    public var graph: PlanGraph? { report.graph }

    public static func load(root: URL, reader: some RepoReader = FileSystemReader()) -> Result<RepoSnapshot, RepoLoadFailure> {
        let planDir = root.appending(path: "plan").path(percentEncoded: false)
        let report: CheckReport
        do throws(ReadError) { report = try PlanChecker.check(at: planDir, reader: reader) }
        catch { return .failure(RepoLoadFailure(message: "\(error.path): \(error.message)")) }

        // Avtrykkene kommer fra de samme bytene som ble validert og vises, ikke fra en ny lesing.
        let fingerprints = Dictionary(report.files.map { ($0.path, $0.fingerprint) }, uniquingKeysWith: { first, _ in first })
        let scan: Result<ScanReport, ScanError>
        do throws(ScanError) { scan = .success(try Scanner.scan(root: root.path(percentEncoded: false))) }
        catch { scan = .failure(error) }
        return .success(RepoSnapshot(planDir: planDir, report: report, scan: scan, fingerprints: fingerprints))
    }

    /// Alle funn som gjør `fate scan` eller `fate check` rød, som tekstlinjer.
    public var problems: [String] {
        var lines = report.diagnostics.map { "\($0.rule.rawValue): \($0.message)" }
        if case .success(let scan) = scan {
            // plan_invalid er allerede med som regelbrudd fra plan-sjekken over.
            lines += scan.findings.filter { $0.code != .planInvalid || report.diagnostics.isEmpty }.map(\.message)
            lines += scan.contractDrift.map { "Kontraktsdrift i \($0.file): \($0.detail)" }
            lines += scan.avoidTerms.map { "\($0.file):\($0.line): «\($0.term)» – bruk «\($0.useInstead)»" }
        }
        return lines
    }

    public var isHealthy: Bool {
        guard report.ok, case .success(let scan) = scan else { return false }
        return scan.ok
    }
}

public struct RepoLoadFailure: Error, Sendable {
    public let message: String
}
