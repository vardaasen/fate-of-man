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
        _ = declaration
        return ContentReport(diagnostics: [], files: [], edges: [], standalone: [], groupsChecked: [.cl, .cd])
    }

    /// Like navn byte for byte (UTF-8), uten Unicode-ekvivalens.
    static func sameBytes(_ a: String, _ b: String) -> Bool { Array(a.utf8) == Array(b.utf8) }
}

/// Avtrykket `sha256:<64 små heksadesimale tegn>`.
public struct TextHash: Sendable, Hashable, Codable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    public var description: String { rawValue }
}

/// Uttrekket og avtrykket av `fate_text` (`## text_hash` i `docs/schema/content.md`).
public enum FateText {
    public enum Extraction: Sendable, Hashable {
        /// Seksjonen etter normalisering (steg 7) og avtrykket (steg 8).
        case text(normalized: [UInt8], hash: TextHash)
        /// Overskriften står ikke nøyaktig én gang utenfor kodeblokker (CF3).
        case headingNotOnce(count: Int)
        /// Filen er ikke gyldig UTF-8 (CF3).
        case invalidUTF8
    }

    /// Steg 1–8 for en hel fil.
    public static func extract(_ data: [UInt8], heading: String) -> Extraction {
        // Bygges i FOM-13 snitt 3, steg 2.
        .invalidUTF8
    }

    /// Steg 2, 3, 7 og 8 for en seksjon som allerede er skilt ut (testvektorene).
    public static func hash(section: [UInt8]) -> TextHash {
        // Bygges i FOM-13 snitt 3, steg 2.
        TextHash(rawValue: "")
    }
}
