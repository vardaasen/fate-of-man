import Foundation

/// Kontrollen av et øyeblikksbilde av fate-innhold (CL1–CP i `docs/schema/content.md`).
public enum ContentChecker {
    /// Navnet på deklarasjonen i roten av prosjektet.
    public static let declarationName = "fate-content.json"

    /// Sjekker prosjektet med roten `root`. Kaster når deklarasjonen mangler, eller når en fil
    /// ikke kan leses (exit 2 i CLI-en).
    public static func check(root: String, reader: some RepoReader = FileSystemReader()) throws(ReadError) -> ContentReport {
        // Bygges regel for regel i FOM-13 snitt 3, steg 2.
        ContentReport(diagnostics: [], files: [], edges: [], standalone: [], groupsChecked: [])
    }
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
