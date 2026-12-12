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
}
