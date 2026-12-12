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
                switch try lookupDirectory(dir, in: project) {
                case .missing: continue
                case .symlink(let at):
                    diagnostics.append(ContentDiagnostic(rule: .cl1, file: at, message: "katalogen `\(dir)` går gjennom en symlenke"))
                    continue
                case .found: break
                }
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
        switch try lookupDirectory(logDir, in: project) {
        case .missing: break
        case .symlink(let at):
            diagnostics.append(ContentDiagnostic(rule: .cl1, file: at, message: "loggkatalogen `\(logDir)` går gjennom en symlenke"))
        case .found:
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
        // CP, for filene der både filen og loggen består.
        let okLogs = Dictionary(uniqueKeysWithValues: logs.filter(\.ok).map { ($0.id, $0) })
        var replays: [String: ContentReplay] = [:]
        for (id, file) in graph.byId.sorted(by: { $0.key < $1.key }) {
            guard let log = okLogs[id], let hash = file.hash else { continue }
            let replay = ContentReplay(type: file.type, events: log.events, current: hash, normalized: file.normalized)
            let ct = replay.check(file: log.path, id: id)
            diagnostics += ct
            guard ct.isEmpty else { continue }
            replays[id] = replay
            diagnostics += projectionViolations(file, replay)
        }

        let results = files.map { file -> ContentFileResult in
            let replay = file.id.flatMap { graph.byId[$0]?.path == file.path ? replays[$0] : nil }
            let ok = !diagnostics.contains { $0.file == file.path || (file.id != nil && $0.id == file.id) }
            return ContentFileResult(
                path: file.path, id: file.id, type: file.type.name,
                state: replay.flatMap { if case .string(let s)? = $0.projection["state"] { s } else { nil } },
                effectiveState: replay?.effectiveNow("state"),
                readingTime: replay.flatMap { r in file.type.computedField.flatMap { r.effectiveNow($0) } },
                stale: replay?.stale ?? [], ok: ok)
        }
        let linked = Set(graph.edges.flatMap { [$0.from, $0.to] })
        let standalone = replays.keys.filter { !linked.contains($0) }.sorted()
        return ContentReport(diagnostics: diagnostics, files: results, edges: graph.edges, standalone: standalone,
                             groupsChecked: ContentRuleGroup.allCases)
    }

    /// CP1: hvert projisert felt i frontmatter er lik projeksjonen av loggen.
    static func projectionViolations(_ file: ParsedContentFile, _ replay: ContentReplay) -> [ContentDiagnostic] {
        guard let frontmatter = file.frontmatter else { return [] }
        let projection = replay.projection
        return frontmatter.entries.compactMap { entry in
            guard let kind = file.type.fields[entry.key]?.kind, kind.isProjected else { return nil }
            let written = ContentValue(entry.value)
            guard written != projection[entry.key] else { return nil }
            let logged = projection[entry.key]?.display ?? "ingen verdi"
            return ContentDiagnostic(rule: .cp1, file: file.path, id: file.id, line: entry.line,
                                     message: "`\(entry.key)` er \(written?.display ?? "ugyldig") i frontmatter, men \(logged) i loggen")
        }
    }

    enum DirectoryLookup: Equatable {
        case found
        case missing
        /// Leddet (stien fra roten) som er en symlenke.
        case symlink(at: String)
    }

    /// Finner en katalog i `dirs` eller `log_dir` ledd for ledd fra roten: hvert ledd må stå i
    /// katalogen over med nøyaktig de samme bytene, og ingen av dem kan være en symlenke (CL1).
    static func lookupDirectory(_ path: String, in project: some RepoReader) throws(ReadError) -> DirectoryLookup {
        var prefix = ""
        for part in path.split(separator: "/").map(String.init) {
            guard try project.list(prefix).contains(where: { sameBytes($0, part) }) else { return .missing }
            prefix = prefix.isEmpty ? part : "\(prefix)/\(part)"
            if project.isSymbolicLink(prefix) { return .symlink(at: prefix) }
            guard project.kind(of: prefix) == .directory else { return .missing }
        }
        return .found
    }

    /// Navnene sortert byte for byte (UTF-8), så rekkefølgen ikke avhenger av Unicode-sortering.
    static func sortedNames(_ names: [String]) -> [String] {
        names.sorted { Array($0.utf8).lexicographicallyPrecedes(Array($1.utf8)) }
    }

    /// Like navn byte for byte (UTF-8), uten Unicode-ekvivalens.
    static func sameBytes(_ a: String, _ b: String) -> Bool { Array(a.utf8) == Array(b.utf8) }
}
