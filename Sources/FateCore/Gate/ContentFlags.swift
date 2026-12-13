/// Det på grenen som har brudd på CB1–CB5: id-ene med loggen sin (`<log_dir>/<id>.jsonl`), og
/// innholdsfilene med brudd på CB3. `GateEngine.checkDeclared` bygger det opp regel for regel. En logg
/// her vurderes ikke mot de neste reglene, så den ikke gir to brudd.
public struct ContentFlags: Sendable, Hashable {
    public let logDir: String
    /// Id-ene med brudd på CB.
    public private(set) var ids: Set<String> = []
    /// Loggene til id-ene, med hele stien.
    public private(set) var logs: Set<String> = []
    /// Innholdsfilene med brudd på CB3, med hele stien. En ny fil uten gyldig id står bare her.
    public private(set) var files: Set<String> = []

    public init(logDir: String) {
        self.logDir = logDir
    }

    /// Stien til loggen for `id`.
    public func logPath(_ id: String) -> String { "\(logDir)/\(id).jsonl" }

    public func contains(log path: String) -> Bool { logs.contains(path) }

    /// Id-en og loggen dens har brudd.
    public mutating func flag(id: String) {
        ids.insert(id)
        logs.insert(logPath(id))
    }

    /// Loggen har brudd (CB1, CB2, CB4 og CB5 melder stien til loggen). Id-en er navnet uten `.jsonl`.
    public mutating func flag(log path: String) {
        let prefix = "\(logDir)/", suffix = ".jsonl"
        guard path.hasPrefix(prefix), path.hasSuffix(suffix) else {
            logs.insert(path)
            return
        }
        flag(id: String(path.dropFirst(prefix.count).dropLast(suffix.count)))
    }

    /// Loggene i bruddene har brudd.
    public mutating func flag(logsIn violations: [GateViolation]) {
        for path in violations.compactMap(\.path) { flag(log: path) }
    }

    /// Innholdsfilen har brudd på CB3.
    public mutating func flag(file path: String) {
        files.insert(path)
    }

    /// Et brudd fra kontrollen av `head` gjelder en id, en logg eller en innholdsfil med brudd på CB.
    public func covers(_ diagnostic: ContentDiagnostic) -> Bool {
        if let id = diagnostic.id, ids.contains(id) { return true }
        guard let file = diagnostic.file else { return false }
        return logs.contains(file) || files.contains(file)
    }
}
