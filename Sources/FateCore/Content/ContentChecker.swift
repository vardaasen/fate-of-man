import Foundation

/// Kontrollen av et øyeblikksbilde av fate-innhold (CL1–CP i `docs/schema/content.md`).
public enum ContentChecker {
    /// Navnet på deklarasjonen i roten av prosjektet.
    public static let declarationName = "fate-content.json"

    /// Sjekker prosjektet med roten `root`. Kaster når deklarasjonen mangler, eller når en fil
    /// ikke kan leses (exit 2 i CLI-en).
    ///
    /// `fate gate` kjører den samme kontrollen på `head` gjennom `ContentTreeReader`, som bare kjenner
    /// det kontrollen leser her. Stegene leser derfor de samme stiene i samme rekkefølge: deklarasjonen,
    /// innholdsfilene i hver katalog i `dirs`, og loggene i `log_dir`.
    public static func check(root: String, reader: some RepoReader = FileSystemReader()) throws(ReadError) -> ContentReport {
        let project = RootedReader(root: root, base: reader)
        let declaration: ContentDeclaration
        switch try readDeclaration(root: root, in: project) {
        case .stopped(let report): return report
        case .read(let read): declaration = read
        }
        let files = try contentFiles(declaration, in: project)
        let logs = try listed(declaration.logDir, as: .logs, in: project) { path, name, bytes in
            ParsedContentLog.check(id: String(name.dropLast(Listed.logs.suffix.count)), path: path, bytes: bytes)
        }
        var diagnostics = files.links + files.parsed.flatMap(\.diagnostics)
            + logs.links + logs.parsed.flatMap(\.diagnostics)
        diagnostics += unpaired(files.parsed, logs.parsed, logDir: declaration.logDir)
        let graph = ContentGraphCheck.check(files.parsed)
        diagnostics += graph.diagnostics
        let replayed = replay(graph.byId, logs: logs.parsed)
        diagnostics += replayed.diagnostics
        let results = files.parsed.map { result(for: $0, byId: graph.byId, replays: replayed.replays, diagnostics: diagnostics) }
        return ContentReport(diagnostics: diagnostics, files: results, edges: graph.edges,
                             standalone: standalone(replayed.replays, edges: graph.edges),
                             groupsChecked: ContentRuleGroup.allCases)
    }

    // MARK: Deklarasjonen

    enum DeclarationRead {
        case read(ContentDeclaration)
        /// Kontrollen stopper med denne rapporten: deklarasjonen er en symlenke eller kan ikke parses.
        case stopped(ContentReport)
    }

    /// CL1 og CD for deklarasjonen. Kaster når den mangler.
    static func readDeclaration(root: String, in project: some RepoReader) throws(ReadError) -> DeclarationRead {
        guard project.kind(of: "") == .directory else {
            throw ReadError(path: root, message: "er ikke en katalog")
        }
        // Navnene listes og sammenlignes byte for byte, så `Fate-Content.json` ikke blir funnet
        // som deklarasjonen på et filsystem som ikke skiller store og små bokstaver.
        guard try project.list("").contains(where: { sameBytes($0, declarationName) }) else {
            throw ReadError(path: declarationName, message: "finnes ikke; prosjektet har ingen deklarasjon av fate-innhold")
        }
        if project.isSymbolicLink(declarationName) {
            return .stopped(stoppedReport(
                [ContentDiagnostic(rule: .cl1, file: declarationName, message: "deklarasjonen er en symlenke, ikke en vanlig fil")],
                groups: [.cl]))
        }
        switch ContentDeclaration.parse(try project.data(declarationName), file: declarationName) {
        case .failure(let violations): return .stopped(stoppedReport(violations.diagnostics, groups: [.cl, .cd]))
        case .success(let parsed): return .read(parsed)
        }
    }

    static func stoppedReport(_ diagnostics: [ContentDiagnostic], groups: [ContentRuleGroup]) -> ContentReport {
        ContentReport(diagnostics: diagnostics, files: [], edges: [], standalone: [], groupsChecked: groups)
    }

    // MARK: CL1, CF og CE: innholdsfilene og loggene

    /// Hva som listes i en katalog: innholdsfilene i en katalog i `dirs`, eller loggene i `log_dir`.
    /// Et navn må ha minst ett tegn før endelsen.
    struct Listed {
        let suffix: String
        /// Ordet for katalogen i meldingen når den går gjennom en symlenke.
        let directory: String
        /// Meldingen når en fil i katalogen er en symlenke.
        let link: String

        static let contentFiles = Listed(suffix: ".md", directory: "katalogen",
                                         link: "innholdsfilen er en symlenke, ikke en vanlig fil")
        static let logs = Listed(suffix: ".jsonl", directory: "loggkatalogen",
                                 link: "loggen er en symlenke, ikke en vanlig fil")

        func matches(_ name: String) -> Bool { name.utf8.count > suffix.utf8.count && name.hasSuffix(suffix) }
    }

    /// Filene som er lest fra en eller flere kataloger, og CL1 for katalogene og filene som er
    /// symlenker. CL1 meldes før funnene fra filene.
    struct Listing<Parsed> {
        var parsed: [Parsed] = []
        var links: [ContentDiagnostic] = []
    }

    /// Innholdsfilene i hver katalog i `dirs`, type for type.
    static func contentFiles(_ declaration: ContentDeclaration, in project: some RepoReader) throws(ReadError) -> Listing<ParsedContentFile> {
        var listing = Listing<ParsedContentFile>()
        for type in declaration.types {
            for dir in type.dirs {
                let found = try listed(dir, as: .contentFiles, in: project) { path, _, bytes in
                    ParsedContentFile.check(path: path, bytes: bytes, type: type)
                }
                listing.parsed += found.parsed
                listing.links += found.links
            }
        }
        return listing
    }

    /// Filene i katalogen `dir` som `kind` lister, sortert byte for byte. En fil som er en symlenke,
    /// gir CL1. En katalog eller noe annet som ikke er en vanlig fil, hoppes over.
    static func listed<Parsed>(_ dir: String, as kind: Listed, in project: some RepoReader,
                               parse: (_ path: String, _ name: String, _ bytes: [UInt8]) -> Parsed) throws(ReadError) -> Listing<Parsed> {
        var listing = Listing<Parsed>()
        switch try lookupDirectory(dir, in: project) {
        case .missing: return listing
        case .symlink(let at):
            listing.links.append(ContentDiagnostic(rule: .cl1, file: at, message: "\(kind.directory) `\(dir)` går gjennom en symlenke"))
            return listing
        case .found: break
        }
        for name in try sortedNames(project.list(dir)) where kind.matches(name) {
            let path = "\(dir)/\(name)"
            if project.isSymbolicLink(path) {
                listing.links.append(ContentDiagnostic(rule: .cl1, file: path, message: kind.link))
                continue
            }
            guard project.kind(of: path) == .file else { continue }
            listing.parsed.append(parse(path, name, try project.data(path)))
        }
        return listing
    }

    // MARK: CE2, CT og CP

    /// CE2: en logg per innholdsfil. En fil som feiler CF-*, har ingen id og telles ikke med.
    static func unpaired(_ files: [ParsedContentFile], _ logs: [ParsedContentLog], logDir: String) -> [ContentDiagnostic] {
        let fileIds = Set(files.compactMap(\.id))
        let logIds = Set(logs.map(\.id))
        let withoutLog = files.compactMap { file -> ContentDiagnostic? in
            guard let id = file.id, !logIds.contains(id) else { return nil }
            return ContentDiagnostic(rule: .ce2, file: file.path, id: id, message: "innholdsfilen har ingen logg i \(logDir)/\(id).jsonl")
        }
        let withoutFile = logs.filter { !fileIds.contains($0.id) }.map { log in
            ContentDiagnostic(rule: .ce2, file: log.path, id: log.id, message: "loggen har ingen innholdsfil med id `\(log.id)`")
        }
        return withoutLog + withoutFile
    }

    /// CT, per logg som består CE, og der innholdsfilen består CF (den første med id-en, `byId`),
    /// sortert etter id. CP, for filene der både filen og loggen består.
    static func replay(_ byId: [String: ParsedContentFile], logs: [ParsedContentLog])
        -> (diagnostics: [ContentDiagnostic], replays: [String: ContentReplay]) {
        let okLogs = Dictionary(uniqueKeysWithValues: logs.filter(\.ok).map { ($0.id, $0) })
        var diagnostics: [ContentDiagnostic] = []
        var replays: [String: ContentReplay] = [:]
        for (id, file) in byId.sorted(by: { $0.key < $1.key }) {
            guard let log = okLogs[id], let hash = file.hash else { continue }
            let replay = ContentReplay(type: file.type, events: log.events, current: hash, normalized: file.normalized)
            let ct = replay.check(file: log.path, id: id)
            diagnostics += ct
            guard ct.isEmpty else { continue }
            replays[id] = replay
            diagnostics += projectionViolations(file, replay)
        }
        return (diagnostics, replays)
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

    // MARK: Resultatet

    /// Resultatet for én innholdsfil. Projeksjonen hører bare til den første filen med id-en. Filen er
    /// ok når ingen diagnostikk har stien eller id-en.
    static func result(for file: ParsedContentFile, byId: [String: ParsedContentFile],
                       replays: [String: ContentReplay], diagnostics: [ContentDiagnostic]) -> ContentFileResult {
        let replay = file.id.flatMap { byId[$0]?.path == file.path ? replays[$0] : nil }
        let ok = !diagnostics.contains { $0.file == file.path || (file.id != nil && $0.id == file.id) }
        return ContentFileResult(
            path: file.path, id: file.id, type: file.type.name,
            state: replay.flatMap { if case .string(let s)? = $0.projection["state"] { s } else { nil } },
            effectiveState: replay?.effectiveNow("state"),
            readingTime: replay.flatMap { r in file.type.computedField.flatMap { r.effectiveNow($0) } },
            stale: replay?.stale ?? [], ok: ok)
    }

    /// Id-ene der filen og loggen består, uten kanter i noen retning, sortert.
    static func standalone(_ replays: [String: ContentReplay], edges: [ContentEdge]) -> [String] {
        let linked = Set(edges.flatMap { [$0.from, $0.to] })
        return replays.keys.filter { !linked.contains($0) }.sorted()
    }

    // MARK: Katalogene og navnene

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
