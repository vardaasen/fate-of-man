import Foundation

/// Kontrollen av et øyeblikksbilde av fate-innhold (CL1–CP i `docs/schema/content.md`).
public enum ContentChecker {
    /// Navnet på deklarasjonen i roten av prosjektet.
    public static let declarationName = "fate-content.json"

    /// Sjekker prosjektet med roten `root`. Kaster når deklarasjonen mangler, eller når en fil
    /// ikke kan leses (exit 2 i CLI-en).
    public static func check(root: String, reader: some RepoReader = FileSystemReader()) throws(ReadError) -> ContentReport {
        let project = RootedReader(root: root, base: reader)
        guard project.kind(of: "") == .directory else {
            throw ReadError(path: root, message: "er ikke en katalog")
        }
        // Navnene listes og sammenlignes byte for byte, så `Fate-Content.json` ikke blir funnet
        // som deklarasjonen på et filsystem som ikke skiller store og små bokstaver.
        guard try project.list("").contains(where: { sameBytes($0, declarationName) }) else {
            throw ReadError(path: declarationName, message: "finnes ikke; prosjektet har ingen deklarasjon av fate-innhold")
        }
        if project.isSymbolicLink(declarationName) {
            return ContentReport(
                diagnostics: [ContentDiagnostic(rule: .cl1, file: declarationName,
                                                message: "deklarasjonen er en symlenke, ikke en vanlig fil")],
                files: [], edges: [], standalone: [], groupsChecked: [.cl])
        }
        let declaration: ContentDeclaration
        switch ContentDeclaration.parse(try project.data(declarationName), file: declarationName) {
        case .failure(let violations):
            return ContentReport(diagnostics: violations.diagnostics, files: [], edges: [], standalone: [],
                                 groupsChecked: [.cl, .cd])
        case .success(let parsed):
            declaration = parsed
        }
        var diagnostics: [ContentDiagnostic] = []

        // CL1 og CF: innholdsfilene.
        var files: [ParsedContentFile] = []
        for type in declaration.types {
            for dir in type.dirs {
                if project.isSymbolicLink(dir) {
                    diagnostics.append(ContentDiagnostic(rule: .cl1, file: dir, message: "katalogen er en symlenke"))
                    continue
                }
                guard project.kind(of: dir) == .directory else { continue }
                for name in try sortedNames(project.list(dir)) where name.utf8.count > 3 && name.hasSuffix(".md") {
                    let path = "\(dir)/\(name)"
                    if project.isSymbolicLink(path) {
                        diagnostics.append(ContentDiagnostic(rule: .cl1, file: path, message: "innholdsfilen er en symlenke, ikke en vanlig fil"))
                        continue
                    }
                    guard project.kind(of: path) == .file else { continue }
                    files.append(ParsedContentFile.check(path: path, bytes: try project.data(path), type: type))
                }
            }
        }
        diagnostics += files.flatMap(\.diagnostics)

        // CL1 og CE: loggene.
        var logs: [ParsedContentLog] = []
        let logDir = declaration.logDir
        if project.isSymbolicLink(logDir) {
            diagnostics.append(ContentDiagnostic(rule: .cl1, file: logDir, message: "loggkatalogen er en symlenke"))
        } else if project.kind(of: logDir) == .directory {
            for name in try sortedNames(project.list(logDir)) where name.utf8.count > 6 && name.hasSuffix(".jsonl") {
                let path = "\(logDir)/\(name)"
                if project.isSymbolicLink(path) {
                    diagnostics.append(ContentDiagnostic(rule: .cl1, file: path, message: "loggen er en symlenke, ikke en vanlig fil"))
                    continue
                }
                guard project.kind(of: path) == .file else { continue }
                logs.append(ParsedContentLog.check(id: String(name.dropLast(6)), path: path, bytes: try project.data(path)))
            }
        }
        diagnostics += logs.flatMap(\.diagnostics)

        // CE2: en logg per innholdsfil. En fil som feiler CF-*, har ingen id og telles ikke med.
        let fileIds = Set(files.compactMap(\.id))
        let logIds = Set(logs.map(\.id))
        for file in files {
            if let id = file.id, !logIds.contains(id) {
                diagnostics.append(ContentDiagnostic(rule: .ce2, file: file.path, id: id, message: "innholdsfilen har ingen logg i \(logDir)/\(id).jsonl"))
            }
        }
        for log in logs where !fileIds.contains(log.id) {
            diagnostics.append(ContentDiagnostic(rule: .ce2, file: log.path, id: log.id, message: "loggen har ingen innholdsfil med id `\(log.id)`"))
        }

        // CG
        let graph = ContentGraphCheck.check(files)
        diagnostics += graph.diagnostics

        // CT, per logg som består CE, og der innholdsfilen består CF (den første med id-en).
        let okLogs = Dictionary(uniqueKeysWithValues: logs.filter(\.ok).map { ($0.id, $0) })
        for (id, file) in graph.byId.sorted(by: { $0.key < $1.key }) {
            guard let log = okLogs[id], let hash = file.hash else { continue }
            let replay = ContentReplay(type: file.type, events: log.events, current: hash, normalized: file.normalized)
            diagnostics += replay.check(file: log.path)
        }

        let results = files.map {
            ContentFileResult(path: $0.path, id: $0.id, type: $0.type.name, state: nil, effectiveState: nil,
                              readingTime: nil, stale: [], ok: $0.ok)
        }
        return ContentReport(diagnostics: diagnostics, files: results, edges: graph.edges, standalone: [],
                             groupsChecked: [.cl, .cd, .cf, .ce, .cg, .ct])
    }

    /// Navnene sortert byte for byte (UTF-8), så rekkefølgen ikke avhenger av Unicode-sortering.
    static func sortedNames(_ names: [String]) -> [String] {
        names.sorted { Array($0.utf8).lexicographicallyPrecedes(Array($1.utf8)) }
    }

    /// Like navn byte for byte (UTF-8), uten Unicode-ekvivalens.
    static func sameBytes(_ a: String, _ b: String) -> Bool { Array(a.utf8) == Array(b.utf8) }
}
