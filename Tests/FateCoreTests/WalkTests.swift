import Foundation
import Testing
@testable import FateCore

/// FOM-19 Snitt 3 (R3): `walk` følger ikke symlenker til kataloger. Ellers kan skanningen lese
/// filer utenfor repoet, eller gå i ring når en lenke peker oppover.
@Suite("walk: symlenker til kataloger")
struct WalkTests {
    @Test func folgerIkkeSymlenkeTilKatalogUtenforRepoet() throws {
        let repo = try TempRepo()
        let outside = try TempRepo()
        try repo.write("docs/a.md", "a\n")
        try outside.write("fremmed.md", "utenfor repoet\n")
        try FileManager.default.createSymbolicLink(atPath: repo.path + "/docs/ekstern",
                                                   withDestinationPath: outside.path)
        let reader = RootedReader(root: repo.path, base: FileSystemReader())
        #expect(reader.walk("docs") == ["docs/a.md"])
    }

    @Test func gaarIkkeIRingNarLenkenPekerOppover() throws {
        let repo = try TempRepo()
        try repo.write("docs/a.md", "a\n")
        try FileManager.default.createSymbolicLink(atPath: repo.path + "/docs/ring", withDestinationPath: "..")
        let reader = RootedReader(root: repo.path, base: FileSystemReader())
        #expect(reader.walk("docs") == ["docs/a.md"])
    }

    @Test func folgerIkkeStartkatalogSomErSymlenke() throws {
        let repo = try TempRepo()
        let outside = try TempRepo()
        try outside.write("fremmed.md", "utenfor repoet\n")
        try FileManager.default.createSymbolicLink(atPath: repo.path + "/docs", withDestinationPath: outside.path)
        let reader = RootedReader(root: repo.path, base: FileSystemReader())
        #expect(reader.walk("docs") == [])
    }

    @Test func folgerIkkeMellomleddSomErSymlenke() throws {
        let repo = try TempRepo()
        let outside = try TempRepo()
        try outside.write("workflows/ci.yml", "on: push\n")
        try FileManager.default.createSymbolicLink(atPath: repo.path + "/.github", withDestinationPath: outside.path)
        let reader = RootedReader(root: repo.path, base: FileSystemReader())
        #expect(reader.walk(".github/workflows") == [])
    }

    @Test func symlenkeTilFilTasMedSomFor() throws {
        let repo = try TempRepo()
        try repo.write("docs/a.md", "a\n")
        try FileManager.default.createSymbolicLink(atPath: repo.path + "/docs/b.md", withDestinationPath: "a.md")
        let reader = RootedReader(root: repo.path, base: FileSystemReader())
        #expect(reader.walk("docs") == ["docs/a.md", "docs/b.md"])
    }
}
