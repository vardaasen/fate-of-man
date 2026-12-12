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
}
