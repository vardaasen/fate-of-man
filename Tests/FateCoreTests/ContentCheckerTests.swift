import Foundation
import Testing
@testable import FateCore

/// Et lite prosjekt for fate-innhold i en midlertidig katalog, med den felles deklarasjonen fra
/// eksemplene som utgangspunkt.
final class ContentProject {
    let temp: TempDir
    var root: URL { temp.url }
    var path: String { temp.path }

    init(declaration: String? = nil) throws {
        temp = try TempDir("fate-content")
        let decl = try declaration ?? String(contentsOf: ContentExamples.shared, encoding: .utf8)
        try write(ContentChecker.declarationName, decl)
    }

    func write(_ rel: String, _ text: String) throws {
        try write(rel, bytes: Array(text.utf8))
    }

    func write(_ rel: String, bytes: [UInt8]) throws {
        let url = root.appending(path: rel)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(bytes).write(to: url)
    }

    func check() throws -> ContentReport { try ContentChecker.check(root: path) }

    func rules() throws -> Set<ContentRule> { Set(try check().diagnostics.map(\.rule)) }
}

@Suite("Kontrollen av fate-innhold")
struct ContentCheckerTests {
    // MARK: Lesing

    @Test func filsystemetGirRåeBytes() throws {
        let project = try ContentProject()
        let bytes: [UInt8] = [0xEF, 0xBB, 0xBF, 0x41, 0x0D, 0x0A, 0xFF]
        try project.write("rå.bin", bytes: bytes)
        let reader = RootedReader(root: project.path, base: FileSystemReader())
        #expect(try reader.data("rå.bin") == bytes)
    }

    @Test func utenDeklarasjonErDetLesefeil() throws {
        let project = try ContentProject()
        try FileManager.default.removeItem(at: project.root.appending(path: ContentChecker.declarationName))
        #expect(throws: ReadError.self) { try project.check() }
    }

    /// Navnet sammenlignes byte for byte: `Fate-Content.json` er ikke deklarasjonen.
    @Test func deklarasjonenFinnesBareMedNøyaktigNavn() throws {
        let project = try ContentProject()
        let decl = project.root.appending(path: ContentChecker.declarationName)
        try FileManager.default.moveItem(at: decl, to: project.root.appending(path: "Fate-Content.json"))
        #expect(throws: ReadError.self) { try project.check() }
    }

    // MARK: CD

    /// Den felles deklarasjonen som JSON-objekt, endret av `change`.
    static func declaration(_ change: (inout [String: Any]) -> Void) throws -> String {
        let data = try Data(contentsOf: ContentExamples.shared)
        var decl = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        change(&decl)
        return String(decoding: try JSONSerialization.data(withJSONObject: decl, options: [.sortedKeys]), as: UTF8.self)
    }

    /// Endrer typen `text` i den felles deklarasjonen.
    static func textType(_ change: @escaping (inout [String: Any]) -> Void) throws -> String {
        try declaration { decl in
            var types = decl["types"] as! [String: Any]
            var text = types["text"] as! [String: Any]
            change(&text)
            types["text"] = text
            decl["types"] = types
        }
    }

    static func field(_ name: String, _ change: @escaping (inout [String: Any]) -> Void) throws -> String {
        try textType { text in
            var fields = text["fields"] as! [String: Any]
            var field = fields[name] as! [String: Any]
            change(&field)
            fields[name] = field
            text["fields"] = fields
        }
    }

    static func rules(of declaration: String) throws -> Set<ContentRule> {
        try ContentProject(declaration: declaration).rules()
    }

    @Test func cdUgyldigJSON() throws {
        #expect(try Self.rules(of: "{\"version\": 1,") == [.cdSchema])
        #expect(try Self.rules(of: "[]") == [.cdSchema])
    }

    @Test func cdSkjemaet() throws {
        #expect(try Self.rules(of: Self.declaration { $0["version"] = 2 }) == [.cdSchema])
        #expect(try Self.rules(of: Self.declaration { $0["log_dir"] = "../logg" }) == [.cdSchema])
        #expect(try Self.rules(of: Self.declaration { $0["types"] = [String: Any]() }) == [.cdSchema])
        #expect(try Self.rules(of: Self.textType { $0["id_prefix"] = "tx" }) == [.cdSchema])
        #expect(try Self.rules(of: Self.textType { $0["fate_text"] = ["heading": "##Tekst"] }) == [.cdSchema])
        #expect(try Self.rules(of: Self.textType { $0["backward"] = "never" }) == [.cdSchema])
        #expect(try Self.rules(of: Self.textType { $0["states"] = ["skisse", "skisse"] }) == [.cdSchema])
        #expect(try Self.rules(of: Self.field("state") { $0["writers"] = ["robot"] }) == [.cdSchema])
        #expect(try Self.rules(of: Self.field("reading_target") { $0["values"] = ["en"] }) == [.cdSchema])
        #expect(try Self.rules(of: Self.field("written_by") { $0.removeValue(forKey: "values") }) == [.cdSchema])
        #expect(try Self.rules(of: Self.field("reading_time") { $0["values"] = ["innenfor"] }) == [.cdSchema])
        #expect(try Self.rules(of: Self.field("title") { $0["kind"] = "tekst" }) == [.cdSchema])
    }

    @Test func cd2DeklarertMenFeilSlag() throws {
        #expect(try Self.rules(of: Self.field("sources") { $0["reset"] = "ukjent" }) == [.cd2])
        #expect(try Self.rules(of: Self.field("requires") { $0["target_types"] = ["rute"] }) == [.cd2])
        #expect(try Self.rules(of: Self.field("reading_time") { $0["from"] = "written_by" }) == [.cd2])
        #expect(try Self.rules(of: Self.field("accepted") { $0["controls"] = ["written_by"] }) == [.cd2])
        #expect(try Self.rules(of: Self.textType { $0.removeValue(forKey: "reading") }) == [.cd2])
        #expect(try Self.rules(of: Self.textType { text in
            var fields = text["fields"] as! [String: Any]
            fields["status"] = ["kind": "state", "writers": ["owner"]]
            text["fields"] = fields
        }) == [.cd2])
    }

    @Test func cd3AtskilteKatalogerOgPrefikser() throws {
        #expect(try Self.rules(of: Self.declaration { $0["log_dir"] = "tekster" }) == [.cd3])
        #expect(try Self.rules(of: Self.declaration { decl in
            var types = decl["types"] as! [String: Any]
            var copy = types["text"] as! [String: Any]
            copy["dirs"] = ["andre"]
            types["note"] = copy
            decl["types"] = types
        }) == [.cd3])
    }

    @Test func cdStopperKontrollen() throws {
        let report = try ContentProject(declaration: "{}").check()
        #expect(report.groupsChecked == [.cl, .cd])
        #expect(report.rulesSkipped.first == .cfSchema)
    }

    // MARK: CF

    /// Et prosjekt med én skisse, `TX-5` fra `valid/project-basic`, som består alle reglene.
    static func sketch() throws -> ContentProject {
        let project = try ContentProject()
        let basic = contentExamplesDir.appending(path: "valid/project-basic")
        try project.write("tekster/TX-5.md", String(contentsOf: basic.appending(path: "tekster/TX-5.md"), encoding: .utf8))
        try project.write("logg/TX-5.jsonl", String(contentsOf: basic.appending(path: "logg/TX-5.jsonl"), encoding: .utf8))
        return project
    }

    static let sketchText = (try? String(contentsOf: contentExamplesDir.appending(path: "valid/project-basic/tekster/TX-5.md"),
                                         encoding: .utf8)) ?? ""

    @Test func skissenBestår() throws {
        let report = try Self.sketch().check()
        #expect(report.diagnostics == [])
        #expect(report.files.map(\.id) == ["TX-5"])
    }

    @Test func cf3UgyldigUTF8() throws {
        let project = try Self.sketch()
        try project.write("tekster/TX-5.md", bytes: Array(Self.sketchText.utf8) + [0xFF, 0x0A])
        // Filen har ingen gyldig id, så loggen for TX-5 har ingen innholdsfil (CE2).
        #expect(try project.rules() == [.cf3, .ce2])
    }

    @Test func cf3OverskriftenToGanger() throws {
        let project = try Self.sketch()
        try project.write("tekster/TX-5.md", Self.sketchText + "\n## Tekst\n\nIgjen.\n")
        #expect(try project.rules() == [.cf3])
    }

    /// En overskrift i en kodeblokk telles ikke.
    @Test func cf3OverskriftIKodeblokkTellesIkke() throws {
        let project = try Self.sketch()
        try project.write("tekster/TX-5.md", Self.sketchText.replacingOccurrences(of: "## Tekst", with: "```\n## Tekst\n```\n\n## Tekst"))
        #expect(try project.rules() != [.cf3])
    }

    @Test func cfUtenFrontmatterEllerMedSyntaksfeil() throws {
        let project = try Self.sketch()
        // Filen har ingen gyldig id, så loggen for TX-5 har ingen innholdsfil (CE2).
        try project.write("tekster/TX-5.md", "# Bare tekst\n\n## Tekst\n\nHei.\n")
        #expect(try project.rules() == [.cfSchema, .ce2])
        try project.write("tekster/TX-5.md", Self.sketchText.replacingOccurrences(of: "chain: beta", with: "chain: [beta"))
        #expect(try project.rules() == [.cfSchema, .ce2])
    }

    @Test func cf1FeilFormEllerManglendeFelt() throws {
        let project = try Self.sketch()
        try project.write("tekster/TX-5.md", Self.sketchText.replacingOccurrences(of: "chain: beta", with: "chain: 3"))
        #expect(try project.rules() == [.cf1])
        try project.write("tekster/TX-5.md", Self.sketchText.replacingOccurrences(of: "chain: beta\n", with: ""))
        #expect(try project.rules() == [.cf1])
        try project.write("tekster/TX-5.md", Self.sketchText.replacingOccurrences(of: "requires: []", with: "requires: [TX-1, TX-1]"))
        #expect(try project.rules() == [.cf1])
        try project.write("tekster/TX-5.md", Self.sketchText.replacingOccurrences(of: "state: skisse", with: "state: ferdig"))
        #expect(try project.rules() == [.cf1])
    }

    /// Filnavnet er fritt, og bare `.md`-filer direkte i katalogen er innholdsfiler.
    /// Hver verdi i et felt av slaget `edge` følger mønsteret for id (CF1), før målet slås opp (CG2).
    @Test func cf1EdgeMedUgyldigId() throws {
        for bad in ["[tx-1]", "[\"TX 1\"]", "[\"\"]", "[TX-1x]"] {
            let project = try Self.sketch()
            try Self.setRequires(project, "TX-5", bad)
            #expect(try project.rules() == [.cf1], "\(bad)")
        }
        let missing = try Self.sketch()
        try Self.setRequires(missing, "TX-5", "[TX-99]")
        #expect(try missing.rules() == [.cg2])
    }

    @Test func filnavnetErFritt() throws {
        let project = try Self.sketch()
        try FileManager.default.moveItem(at: project.root.appending(path: "tekster/TX-5.md"),
                                         to: project.root.appending(path: "tekster/kartet.md"))
        try project.write("tekster/notater.txt", "ikke innhold\n")
        try project.write("tekster/under/TX-9.md", "ikke innhold\n")
        #expect(try project.check().diagnostics == [])
    }

    // MARK: CE

    static let sketchLog = (try? String(contentsOf: contentExamplesDir.appending(path: "valid/project-basic/logg/TX-5.jsonl"),
                                        encoding: .utf8)) ?? ""

    /// Skissen med loggen erstattet av `log`.
    static func sketch(log: String) throws -> Set<ContentRule> {
        let project = try Self.sketch()
        try project.write("logg/TX-5.jsonl", log)
        return try project.rules()
    }

    static var hashOfSketch: String {
        Self.sketchLog.firstMatch(of: /sha256:[0-9a-f]{64}/).map { String($0.output) } ?? ""
    }

    @Test func ce3LinjeskiftOgTommeLinjer() throws {
        #expect(try Self.sketch(log: String(Self.sketchLog.dropLast())) == [.ce3])
        #expect(try Self.sketch(log: Self.sketchLog + "\n") == [.ce3])
        #expect(try Self.sketch(log: "\n" + Self.sketchLog) == [.ce3])
    }

    /// CRLF er ikke linjeskiftet i en logg. Testen lager filen selv, fordi `core.autocrlf=input`
    /// ville gjort CRLF om til LF i et eksempel i git.
    @Test func ce3CRLF() throws {
        let crlf = Self.sketchLog.replacingOccurrences(of: "\n", with: "\r\n")
        #expect(try Self.sketch(log: crlf) == [.ce3])
        // CR som blanktegn inne i en linje, utenfor en streng.
        let inside = Self.sketchLog.replacingOccurrences(of: "\"actor\":", with: "\r\"actor\":")
        #expect(inside != Self.sketchLog)
        #expect(try Self.sketch(log: inside) == [.ce3])
    }

    @Test func ceSkjemaetForEnHendelse() throws {
        let hash = Self.hashOfSketch
        #expect(hash.hasPrefix("sha256:"))
        func line(_ json: String) -> String { json + "\n" }
        #expect(try Self.sketch(log: line("{\"actor\": \"owner\", \"action\": \"create\"")) == [.ceSchema])
        #expect(try Self.sketch(log: line("[]")) == [.ceSchema])
        #expect(try Self.sketch(log: line("{\"actor\": \"robot\", \"action\": \"create\", \"id\": \"TX-5\", \"value\": \"skisse\", \"text_hash\": \"\(hash)\"}")) == [.ceSchema])
        #expect(try Self.sketch(log: line("{\"actor\": \"owner\", \"action\": \"create\", \"id\": \"TX-5\", \"field\": \"state\", \"value\": \"skisse\", \"text_hash\": \"\(hash)\"}")) == [.ceSchema])
        #expect(try Self.sketch(log: line("{\"actor\": \"owner\", \"action\": \"create\", \"id\": \"TX-5\", \"value\": 1, \"text_hash\": \"\(hash)\"}")) == [.ceSchema])
        #expect(try Self.sketch(log: Self.sketchLog + line("{\"actor\": \"owner\", \"action\": \"set\", \"id\": \"TX-5\", \"value\": \"utkast\", \"text_hash\": \"\(hash)\"}")) == [.ceSchema])
        #expect(try Self.sketch(log: Self.sketchLog + line("{\"actor\": \"owner\", \"action\": \"set\", \"id\": \"TX-5\", \"field\": \"state\", \"value\": \"utkast\", \"text_hash\": \"sha256:abc\"}")) == [.ceSchema])
        #expect(try Self.sketch(log: Self.sketchLog + line("{\"actor\": \"owner\", \"action\": \"set\", \"id\": \"TX-5\", \"field\": \"state\", \"value\": \"utkast\", \"text_hash\": \"\(hash)\", \"tid\": 1}")) == [.ceSchema])
        #expect(try Self.sketch(log: Self.sketchLog + line("{\"actor\": \"owner\", \"action\": \"set\", \"id\": \"TX-5\", \"field\": \"source_type\", \"value\": [\"a\", \"a\"], \"text_hash\": \"\(hash)\"}")) == [.ceSchema])
    }

    @Test func ce2LoggUtenInnholdsfil() throws {
        let project = try Self.sketch()
        try project.write("logg/TX-9.jsonl", Self.sketchLog.replacingOccurrences(of: "TX-5", with: "TX-9"))
        #expect(try project.rules() == [.ce2])
    }

    @Test func cl1SymlenketLoggkatalog() throws {
        let project = try Self.sketch()
        let logs = project.root.appending(path: "logg")
        let elsewhere = project.root.appending(path: "andre-logger")
        try FileManager.default.moveItem(at: logs, to: elsewhere)
        try FileManager.default.createSymbolicLink(at: logs, withDestinationURL: elsewhere)
        #expect(try project.rules() == [.cl1, .ce2])
    }

    /// Skissen med tekstene i `sub/tekster` og loggene i `sub/logg`, der `sub` er en symlenke
    /// til `ekte`. Begge katalogene i deklarasjonen har da en symlenke i et mellomledd.
    static func sketchBehindLink(dirs: String, logDir: String) throws -> ContentProject {
        let decl = try Self.declaration { decl in
            decl["log_dir"] = logDir
            var types = decl["types"] as! [String: Any]
            var text = types["text"] as! [String: Any]
            text["dirs"] = [dirs]
            types["text"] = text
            decl["types"] = types
        }
        let project = try ContentProject(declaration: decl)
        try project.write("ekte/tekster/TX-5.md", Self.sketchText)
        try project.write("ekte/logg/TX-5.jsonl", Self.sketchLog)
        try FileManager.default.createSymbolicLink(at: project.root.appending(path: "sub"),
                                                   withDestinationURL: project.root.appending(path: "ekte"))
        return project
    }

    @Test func cl1SymlenkeIMellomleddForDirs() throws {
        let project = try Self.sketchBehindLink(dirs: "sub/tekster", logDir: "ekte/logg")
        #expect(try project.rules() == [.cl1, .ce2])
        #expect(try project.check().diagnostics.first { $0.rule == .cl1 }?.file == "sub")
    }

    @Test func cl1SymlenkeIMellomleddForLogDir() throws {
        let project = try Self.sketchBehindLink(dirs: "ekte/tekster", logDir: "sub/logg")
        #expect(try project.rules() == [.cl1, .ce2])
    }

    @Test func utenSymlenkeBestårUnderkatalogene() throws {
        let project = try Self.sketchBehindLink(dirs: "ekte/tekster", logDir: "ekte/logg")
        #expect(try project.rules() == [])
    }

    /// `Tekster/` og `Logg/` er ikke `tekster` og `logg`, heller ikke på et filsystem som ikke
    /// skiller store og små bokstaver.
    @Test func katalogeneFinnesBareMedNøyaktigNavn() throws {
        let upperTexts = try Self.sketch()
        try FileManager.default.moveItem(at: upperTexts.root.appending(path: "tekster"),
                                         to: upperTexts.root.appending(path: "Tekster"))
        #expect(try upperTexts.rules() == [.ce2])
        let upperLogs = try Self.sketch()
        try FileManager.default.moveItem(at: upperLogs.root.appending(path: "logg"),
                                         to: upperLogs.root.appending(path: "Logg"))
        #expect(try upperLogs.rules() == [.ce2])
    }

    // MARK: CG

    /// En kopi av `valid/project-basic` med `declaration` som deklarasjon.
    static func basic(declaration: String? = nil) throws -> ContentProject {
        let project = try ContentProject(declaration: declaration)
        let basic = contentExamplesDir.appending(path: "valid/project-basic")
        for dir in ["tekster", "logg"] {
            for name in try FileManager.default.contentsOfDirectory(atPath: basic.appending(path: dir).path(percentEncoded: false)) {
                try project.write("\(dir)/\(name)", String(contentsOf: basic.appending(path: "\(dir)/\(name)"), encoding: .utf8))
            }
        }
        return project
    }

    static func setRequires(_ project: ContentProject, _ id: String, _ requires: String) throws {
        let rel = "tekster/\(id).md"
        let text = try String(contentsOf: project.root.appending(path: rel), encoding: .utf8)
        let changed = text.replacing(#/requires: \[[^\]]*\]/#, with: "requires: \(requires)")
        try project.write(rel, changed)
    }

    @Test func cgKanteneIProsjektet() throws {
        let report = try Self.basic().check()
        #expect(report.edges == [ContentEdge(from: "TX-1", to: "TX-2"), ContentEdge(from: "TX-2", to: "TX-3"),
                                 ContentEdge(from: "TX-2", to: "TX-4")])
    }

    @Test func cg2MålAvFeilType() throws {
        let decl = try Self.declaration { decl in
            var types = decl["types"] as! [String: Any]
            var note = types["text"] as! [String: Any]
            note["dirs"] = ["notater"]
            note["id_prefix"] = "NO"
            types["note"] = note
            decl["types"] = types
        }
        let project = try Self.basic(declaration: decl)
        try project.write("notater/NO-1.md", Self.sketchText.replacingOccurrences(of: "TX-5", with: "NO-1"))
        try project.write("logg/NO-1.jsonl", Self.sketchLog.replacingOccurrences(of: "TX-5", with: "NO-1"))
        #expect(try project.rules() == [])
        try Self.setRequires(project, "TX-5", "[NO-1]")
        #expect(try project.rules() == [.cg2])
    }

    /// Grafen for CG3 er per feltnavn: `requires` TX-1 → TX-2 og `related` TX-2 → TX-1 er ingen sykel.
    @Test func cg3KanterFraUlikeFeltBlandesIkke() throws {
        let decl = try Self.declaration { decl in
            var types = decl["types"] as! [String: Any]
            var text = types["text"] as! [String: Any]
            var fields = text["fields"] as! [String: Any]
            fields["related"] = ["kind": "edge", "target_types": ["text"], "acyclic": true]
            text["fields"] = fields
            types["text"] = text
            decl["types"] = types
        }
        let project = try Self.basic(declaration: decl)
        let rel = "tekster/TX-1.md"
        let text = try String(contentsOf: project.root.appending(path: rel), encoding: .utf8)
        try project.write(rel, text.replacingOccurrences(of: "requires: []\n", with: "requires: []\nrelated: [TX-2]\n"))
        #expect(try project.rules() == [])
        #expect(try project.check().edges.contains(ContentEdge(from: "TX-2", to: "TX-1")))
    }

    /// `acyclic: false` tillater sykler.
    @Test func cg3BareForAcyclic() throws {
        let decl = try Self.field("requires") { $0["acyclic"] = false }
        let project = try Self.basic(declaration: decl)
        try Self.setRequires(project, "TX-1", "[TX-3]")
        #expect(try project.rules() == [])
        let strict = try Self.basic()
        try Self.setRequires(strict, "TX-1", "[TX-3]")
        #expect(try strict.rules() == [.cg3])
    }

    // MARK: CT

    /// Avtrykket i den første hendelsen i loggen for `id`.
    static func hash(in project: ContentProject, _ id: String) throws -> String {
        let log = try String(contentsOf: project.root.appending(path: "logg/\(id).jsonl"), encoding: .utf8)
        return try #require(log.firstMatch(of: /sha256:[0-9a-f]{64}/)).output.description
    }

    /// Legger en hendelse til loggen for `id`, med avtrykket av teksten nå.
    static func append(_ project: ContentProject, _ id: String, actor: String = "owner", action: String = "set",
                       field: String? = nil, value: String) throws {
        let hash = try Self.hash(in: project, id)
        let fieldPart = field.map { "\"field\": \"\($0)\", " } ?? ""
        let line = "{\"actor\": \"\(actor)\", \"action\": \"\(action)\", \"id\": \"\(id)\", \(fieldPart)\"value\": \(value), \"text_hash\": \"\(hash)\"}\n"
        let url = project.root.appending(path: "logg/\(id).jsonl")
        try project.write("logg/\(id).jsonl", try String(contentsOf: url, encoding: .utf8) + line)
    }

    static func ctRules(_ project: ContentProject) throws -> Set<ContentRule> {
        try project.rules().filter { $0.group == .ct }
    }

    @Test func ct2BakoverBareMedAnyEarlier() throws {
        let project = try Self.basic()
        try Self.append(project, "TX-2", field: "state", value: "\"utkast\"")
        #expect(try Self.ctRules(project) == [])
        let none = try Self.basic(declaration: Self.textType { $0["backward"] = "none" })
        try Self.append(none, "TX-2", field: "state", value: "\"utkast\"")
        #expect(try Self.ctRules(none) == [.ct2])
    }

    /// En tom logg har ingen første hendelse som er `create`.
    @Test func ct1TomLogg() throws {
        let project = try Self.basic()
        try project.write("logg/TX-2.jsonl", "")
        #expect(try Self.ctRules(project) == [.ct1])
    }

    @Test func ct1BareÉnCreate() throws {
        let project = try Self.basic()
        try Self.append(project, "TX-2", action: "create", value: "\"utkast\"")
        #expect(try Self.ctRules(project) == [.ct1])
    }

    @Test func ct4FeltSomIkkeSettesMedHendelse() throws {
        for field in ["reading_time", "title", "requires", "tone"] {
            let project = try Self.basic()
            try Self.append(project, "TX-2", field: field, value: "\"innenfor\"")
            #expect(try Self.ctRules(project) == [.ct4], "\(field)")
        }
    }

    /// Kravene til `godkjent` regnes med den effektive lesetiden ved avtrykket av teksten nå.
    @Test func ct3Lesetiden() throws {
        func approve(target: Int) throws -> Set<ContentRule> {
            let project = try Self.basic()
            try Self.append(project, "TX-2", field: "reading_target", value: "\(target)")
            try Self.append(project, "TX-2", actor: "agent", field: "sources", value: "\"kontrollert\"")
            try Self.append(project, "TX-2", actor: "agent", field: "style", value: "\"ren\"")
            try Self.append(project, "TX-2", field: "state", value: "\"godkjent\"")
            return try Self.ctRules(project)
        }
        #expect(try approve(target: 1) == [])
        #expect(try approve(target: 3) == [.ct3])
    }

    /// Store heltall i loggen eller deklarasjonen gir et svar, ikke overflyt (krasj).
    @Test func lesetidenFlyterIkkeOver() throws {
        for target in ["9000000000000000000", "\(Int.max)"] {
            let project = try Self.basic()
            try Self.append(project, "TX-2", field: "reading_target", value: target)
            let report = try project.check()
            #expect(report.files.first { $0.id == "TX-2" }?.readingTime == "under", "\(target)")
        }
        let fast = try Self.basic(declaration: Self.textType { type in
            type["reading"] = ["words_per_minute": Int.max, "tolerance_percent": 100]
        })
        try Self.append(fast, "TX-2", field: "reading_target", value: "\(Int.max)")
        #expect(try fast.check().files.first { $0.id == "TX-2" }?.readingTime == "innenfor")
        // Et heltall utenfor Int er ikke en gyldig hendelse.
        let huge = try Self.basic()
        try Self.append(huge, "TX-2", field: "reading_target", value: "99999999999999999999")
        #expect(try huge.rules() == [.ceSchema])
    }

    @Test func ct5HeltallOgLister() throws {
        let project = try Self.basic()
        try Self.append(project, "TX-2", field: "reading_target", value: "\"lang\"")
        #expect(try Self.ctRules(project) == [.ct5])
        let list = try Self.basic()
        try Self.append(list, "TX-2", actor: "agent", field: "source_type", value: "[\"ukjent\"]")
        #expect(try Self.ctRules(list) == [.ct5])
    }

    // MARK: CP

    static func editSketch(_ change: (String) -> String) throws -> Set<ContentRule> {
        let project = try Self.sketch()
        try project.write("tekster/TX-5.md", change(Self.sketchText))
        return try project.rules()
    }

    @Test func cp1ProjiserteFeltKanUtelates() throws {
        #expect(try Self.editSketch { $0.replacingOccurrences(of: "state: skisse\nwritten_by: forfatter\n", with: "") } == [])
    }

    /// En kontroll uten hendelse er `reset`, og `accepted` uten hendelse er en tom liste.
    @Test func cp1KontrollUtenHendelseErReset() throws {
        #expect(try Self.editSketch { $0.replacingOccurrences(of: "written_by: forfatter\n", with: "written_by: forfatter\nsources: ukontrollert\naccepted: []\n") } == [])
        #expect(try Self.editSketch { $0.replacingOccurrences(of: "written_by: forfatter\n", with: "written_by: forfatter\nsources: kontrollert\n") } == [.cp1])
    }

    /// `written_by` settes av `create` etter aktøren.
    @Test func cp1FeltetFraAktøren() throws {
        #expect(try Self.editSketch { $0.replacingOccurrences(of: "written_by: forfatter", with: "written_by: agent") } == [.cp1])
    }

    @Test func rapportenHarProjeksjonenOgDenEffektiveTilstanden() throws {
        let report = try Self.basic().check()
        let tx6 = try #require(report.files.first { $0.id == "TX-6" })
        #expect(tx6.state == "godkjent")
        #expect(tx6.effectiveState == "til-kontroll")
        #expect(tx6.stale == ["sources", "state", "style"])
        #expect(tx6.ok)
        #expect(report.standalone == ["TX-5", "TX-6"])
        #expect(report.groupsChecked == ContentRuleGroup.allCases)
        #expect(report.rulesSkipped == [])
    }

    // MARK: Rekkefølgen og stegene i kontrollen (FOM-30 snitt 5)

    /// Regelen og stien for hvert funn, i rekkefølgen kontrollen gir dem.
    static func findings(_ project: ContentProject) throws -> [String] {
        try project.check().diagnostics.map { "\($0.rule.rawValue) \($0.file ?? "-")" }
    }

    static func link(_ project: ContentProject, _ rel: String, to target: String) throws {
        try FileManager.default.createSymbolicLink(atPath: project.root.appending(path: rel).path(percentEncoded: false),
                                                   withDestinationPath: target)
    }

    /// CL1 for innholdsfilene som er symlenker kommer før CF-funnene fra filene, også når filen med
    /// funnet står først i katalogen. Det samme gjelder loggene og CE-funnene.
    @Test func symlenkeneMeldesFørFunneneFraFilene() throws {
        let project = try Self.sketch()
        try project.write("tekster/a.md", "ingen frontmatter\n")
        try Self.link(project, "tekster/b.md", to: "TX-5.md")
        try project.write("logg/a.jsonl", "ikke json\n")
        try Self.link(project, "logg/b.jsonl", to: "TX-5.jsonl")
        #expect(try Self.findings(project) == ["CL1 tekster/b.md", "CF-* tekster/a.md",
                                                "CL1 logg/b.jsonl", "CE-* logg/a.jsonl", "CE2 logg/a.jsonl"])
    }

    /// CL1 for `log_dir` har leddet som er symlenken som sti, ikke hele katalogen.
    @Test func cl1ForLoggkatalogenHarLeddetSomErSymlenke() throws {
        let project = try Self.sketchBehindLink(dirs: "ekte/tekster", logDir: "sub/logg")
        #expect(try Self.findings(project) == ["CL1 sub", "CE2 ekte/tekster/TX-5.md"])
    }

    /// Et ledd i stien som er en fil, er ingen katalog: katalogen i `dirs` eller `log_dir` mangler.
    @Test func leddSomErEnFilGirIngenKatalog() throws {
        let dirs = try ContentProject(declaration: Self.textType { $0["dirs"] = ["tekster", "fil/tekster"] })
        try dirs.write("tekster/TX-5.md", Self.sketchText)
        try dirs.write("logg/TX-5.jsonl", Self.sketchLog)
        try dirs.write("fil", "en fil\n")
        #expect(try Self.findings(dirs) == [])
        let logDir = try ContentProject(declaration: Self.declaration { $0["log_dir"] = "fil/logg" })
        try logDir.write("tekster/TX-5.md", Self.sketchText)
        try logDir.write("fil", "en fil\n")
        #expect(try Self.findings(logDir) == ["CE2 tekster/TX-5.md"])
    }

    /// Bare navn med minst ett tegn før `.md` eller `.jsonl`, og som slutter på endelsen, leses.
    @Test func navneneMåHaEtTegnFørEndelsenOgSlutteMedDen() throws {
        let project = try Self.sketch()
        try project.write("tekster/.md", "ingen frontmatter\n")
        try project.write("tekster/TX-5.md.bak", "ingen frontmatter\n")
        try project.write("logg/.jsonl", "ikke json\n")
        try project.write("logg/TX-5.jsonl.bak", "ikke json\n")
        let report = try project.check()
        #expect(report.diagnostics == [])
        #expect(report.files.map(\.path) == ["tekster/TX-5.md"])
    }

    /// En underkatalog med et navn som slutter på `.md` eller `.jsonl`, er ingen fil og hoppes over.
    @Test func underkatalogMedEndelsenHoppesOver() throws {
        let project = try Self.sketch()
        try project.write("tekster/kapittel.md/TX-5.md", Self.sketchText)
        try project.write("logg/gammel.jsonl/TX-5.jsonl", Self.sketchLog)
        #expect(try Self.findings(project) == [])
    }

    /// Navnene sorteres byte for byte, ikke etter Unicode. `Å` (U+00C5, C3 85) kommer før `Å`
    /// (ANGSTROM SIGN, U+212B, E2 84 AB), selv om de er kanonisk like og `.` kommer før `x`.
    /// Testen leser fra minnet, fordi filsystemet kan normalisere navnene.
    @Test func navneneSorteresByteForByte() throws {
        let declaration = try String(contentsOf: ContentExamples.shared, encoding: .utf8)
        let reader = InMemoryReader(files: [
            "p/\(ContentChecker.declarationName)": declaration,
            "p/tekster/\u{212B}.md": "ingen frontmatter\n",
            "p/tekster/\u{00C5}x.md": "ingen frontmatter\n",
        ])
        let report = try ContentChecker.check(root: "p", reader: reader)
        #expect(report.files.map { Array($0.path.utf8) } == [Array("tekster/\u{00C5}x.md".utf8), Array("tekster/\u{212B}.md".utf8)])
    }

    /// To filer med samme id gir CG1, og projeksjonen fra loggen hører bare til den første.
    @Test func toFilerMedSammeIdGirProjeksjonenBareTilDenFørste() throws {
        let project = try Self.sketch()
        try project.write("tekster/zz.md", Self.sketchText)
        let report = try project.check()
        #expect(report.diagnostics.map(\.rule) == [.cg1])
        #expect(report.files.map { [$0.path, $0.state ?? "-", $0.effectiveState ?? "-"] }
            == [["tekster/TX-5.md", "skisse", "skisse"], ["tekster/zz.md", "-", "-"]])
    }

    /// Avspillingen (CT og CP) går gjennom id-ene sortert.
    @Test func avspillingenGårGjennomIdeneSortert() throws {
        let project = try Self.basic()
        try project.write("logg/TX-6.jsonl", "")
        try project.write("logg/TX-2.jsonl", "")
        #expect(try project.check().diagnostics.filter { $0.rule.group == .ct }.map(\.id) == ["TX-2", "TX-6"])
    }

    /// En fil uten id er ikke ok når et funn har stien dens.
    @Test func filUtenIdMedFunnPåStienErIkkeOk() throws {
        let project = try Self.sketch()
        try project.write("tekster/rot.md", "ingen frontmatter\n")
        #expect(try project.check().files.map { "\($0.path) \($0.ok)" } == ["tekster/TX-5.md true", "tekster/rot.md false"])
    }
}
