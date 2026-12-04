/// En verdi i den smale YAML 1.2-delmengden som plan-frontmatter bruker.
/// Rene skalarer løses etter YAML 1.2 *core schema*: bare `true`/`false` (og stor-bokstav-variantene)
/// er boolske. `yes`, `on` og lignende er strenger.
public enum YAMLValue: Sendable, Hashable {
    case null
    case bool(Bool)
    case int(Int)
    case float(Double)
    case string(String)
    case sequence([YAMLValue])

    /// Kort typenavn til feilmeldinger.
    public var typeName: String {
        switch self {
        case .null: "null"
        case .bool: "boolsk"
        case .int: "heltall"
        case .float: "desimaltall"
        case .string: "streng"
        case .sequence: "liste"
        }
    }
}

/// Én toppnivå-nøkkel i frontmatter med linjenummeret (1-basert, i hele filen).
public struct FrontmatterEntry: Sendable, Hashable {
    public let key: String
    public let value: YAMLValue
    public let line: Int
}

/// Frontmatter som er syntaktisk lest, men ikke validert mot skjemaet.
public struct RawFrontmatter: Sendable, Hashable {
    public let entries: [FrontmatterEntry]

    public subscript(key: String) -> FrontmatterEntry? {
        entries.first { $0.key == key }
    }
}

/// Syntaksfeil i frontmatter. Rapporteres som regel `F`.
public struct FrontmatterError: Error, Sendable, Hashable {
    public let line: Int
    public let message: String
}
