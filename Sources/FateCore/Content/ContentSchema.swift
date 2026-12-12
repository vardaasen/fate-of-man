import Foundation

/// Mønstrene og verdilistene fra JSON-skjemaene for fate-innhold (`docs/schema/content-*.schema.json`).
/// `ContentSchemaDriftTests` sjekker at de er like dem i skjemaene.
public enum ContentSchema {
    public static let namePattern = "^[a-z][a-z0-9_]*$"
    public static let valuePattern = "^[a-z0-9æøå][a-z0-9æøå-]*$"
    public static let relDirPattern = "^(?!\\.{1,2}(/|$))[A-Za-z0-9._-]+(/(?!\\.{1,2}(/|$))[A-Za-z0-9._-]+)*$"
    public static let idPrefixPattern = "^[A-Z][A-Z0-9]*$"
    public static let headingPattern = "^#{1,6} [^ \\t].*[^ \\t]$|^#{1,6} [^ \\t]$"
    public static let idPattern = NodeID.pattern
    public static let textHashPattern = "^sha256:[0-9a-f]{64}$"
    /// Elementene i en liste som verdi i en hendelse (feltnavn i `accepted` eller verdier).
    public static let listItemPattern = "^[a-z0-9æøå_][a-z0-9æøå_-]*$"
    /// Verdiene til et felt av slaget `computed`.
    public static let computedValues = ["innenfor", "under", "over"]

    /// Sann når mønsteret dekker hele strengen. `$` i ICU godtar et linjeskift til slutt, så
    /// treffet må også slutte der strengen slutter.
    public static func matches(_ s: String, _ pattern: String) -> Bool {
        guard let range = s.range(of: pattern, options: .regularExpression) else { return false }
        return range == s.startIndex..<s.endIndex
    }
}

/// En JSON-verdi, lest med Foundation.
public indirect enum JSONValue: Sendable, Hashable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    /// Leser JSON fra bytes, eller gir feilmeldingen fra Foundation.
    public static func parse(_ bytes: [UInt8]) -> Result<JSONValue, JSONParseError> {
        do {
            let any = try JSONSerialization.jsonObject(with: Data(bytes), options: [.fragmentsAllowed])
            return .success(from(any))
        } catch {
            return .failure(JSONParseError(message: "ugyldig JSON (\(error.localizedDescription))"))
        }
    }

    static func from(_ any: Any) -> JSONValue {
        switch any {
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return .bool(n.boolValue) }
            return CFNumberIsFloatType(n) ? .double(n.doubleValue) : .int(n.intValue)
        case let s as String: return .string(s)
        case let a as [Any]: return .array(a.map(from))
        case let o as [String: Any]: return .object(o.mapValues(from))
        default: return .null
        }
    }

    var typeName: String {
        switch self {
        case .null: "null"
        case .bool: "boolsk"
        case .int, .double: "tall"
        case .string: "streng"
        case .array: "liste"
        case .object: "objekt"
        }
    }
}

public struct JSONParseError: Error, Sendable, Hashable {
    public let message: String
}

/// Går gjennom en JSON-verdi etter et skjema og samler feilene med sti (`types.text.fields.state`).
struct SchemaWalker {
    var errors: [String] = []

    mutating func fail(_ path: String, _ message: String) {
        errors.append(path.isEmpty ? message : "\(path): \(message)")
    }

    /// Et objekt med påkrevde og tillatte nøkler.
    mutating func object(_ value: JSONValue?, _ path: String, required: [String], allowed: Set<String>) -> [String: JSONValue]? {
        guard case .object(let o)? = value else {
            fail(path, "må være et objekt, ikke \(value?.typeName ?? "fraværende")")
            return nil
        }
        for key in required where o[key] == nil { fail(path, "mangler `\(key)`") }
        for key in o.keys.sorted() where !allowed.contains(key) { fail(path, "ukjent nøkkel `\(key)`") }
        return o
    }

    mutating func string(_ value: JSONValue?, _ path: String, pattern: String) -> String? {
        guard case .string(let s)? = value else {
            fail(path, "må være en streng, ikke \(value?.typeName ?? "fraværende")")
            return nil
        }
        guard ContentSchema.matches(s, pattern) else {
            fail(path, "`\(s)` følger ikke mønsteret \(pattern)")
            return nil
        }
        return s
    }

    mutating func integer(_ value: JSONValue?, _ path: String, in range: ClosedRange<Int>) -> Int? {
        guard case .int(let n)? = value else {
            fail(path, "må være et heltall, ikke \(value?.typeName ?? "fraværende")")
            return nil
        }
        guard range.contains(n) else {
            fail(path, "\(n) er utenfor \(range.lowerBound)…\(range.upperBound)")
            return nil
        }
        return n
    }

    mutating func bool(_ value: JSONValue?, _ path: String) -> Bool? {
        guard case .bool(let b)? = value else {
            fail(path, "må være true eller false, ikke \(value?.typeName ?? "fraværende")")
            return nil
        }
        return b
    }

    /// En liste av unike strenger etter mønsteret, med minst `minItems` elementer.
    mutating func strings(_ value: JSONValue?, _ path: String, pattern: String, minItems: Int = 1) -> [String]? {
        guard case .array(let items)? = value else {
            fail(path, "må være en liste, ikke \(value?.typeName ?? "fraværende")")
            return nil
        }
        guard items.count >= minItems else {
            fail(path, "må ha minst \(minItems) verdi")
            return nil
        }
        var out: [String] = []
        for (i, item) in items.enumerated() {
            guard let s = string(item, "\(path)[\(i)]", pattern: pattern) else { return nil }
            out.append(s)
        }
        guard Set(out).count == out.count else {
            fail(path, "verdiene må være unike")
            return nil
        }
        return out
    }

    mutating func writers(_ value: JSONValue?, _ path: String) -> Set<ContentActor>? {
        guard case .array(let items)? = value, !items.isEmpty else {
            fail(path, "må være en liste med minst én av owner og agent")
            return nil
        }
        var out: [ContentActor] = []
        for item in items {
            guard case .string(let s) = item, let actor = ContentActor(rawValue: s) else {
                fail(path, "bare owner og agent er lov")
                return nil
            }
            out.append(actor)
        }
        guard Set(out).count == out.count else {
            fail(path, "verdiene må være unike")
            return nil
        }
        return Set(out)
    }
}
