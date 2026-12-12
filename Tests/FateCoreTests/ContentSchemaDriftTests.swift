import Foundation
import Testing
@testable import FateCore

/// Swift-kontrollen og JSON-skjemaene for fate-innhold skal ikke gli fra hverandre. Mønstrene og
/// verdilistene står i skjemaene og i `ContentSchema`, og må være like.
@Suite("Drift: Swift ↔ JSON-skjemaene for fate-innhold")
struct ContentSchemaDriftTests {
    static func schema(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: repoRoot.appending(path: "docs/schema/\(name)"))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    static func at(_ object: [String: Any], _ path: String...) -> Any? {
        var current: Any? = object
        for key in path { current = (current as? [String: Any])?[key] }
        return current
    }

    @Test func mønstreneIDeklarasjonen() throws {
        let types = try Self.schema("content-types.schema.json")
        let defs = try #require(types["$defs"] as? [String: Any])
        #expect(Self.at(defs, "name", "pattern") as? String == ContentSchema.namePattern)
        #expect(Self.at(defs, "value", "pattern") as? String == ContentSchema.valuePattern)
        #expect(Self.at(defs, "relDir", "pattern") as? String == ContentSchema.relDirPattern)
        let contentType = try #require(defs["contentType"] as? [String: Any])
        #expect(Self.at(contentType, "properties", "id_prefix", "pattern") as? String == ContentSchema.idPrefixPattern)
        #expect(Self.at(contentType, "properties", "fate_text", "properties", "heading", "pattern") as? String
                == ContentSchema.headingPattern)
        #expect(Self.at(contentType, "properties", "backward", "enum") as? [String] == ContentBackward.allCases.map(\.rawValue))
        #expect(Self.at(defs, "writers", "items", "enum") as? [String] == ContentActor.allCases.map(\.rawValue))
        let kinds = (Self.at(defs, "field", "oneOf") as? [[String: Any]] ?? []).compactMap {
            Self.at($0, "properties", "kind", "const") as? String
        }
        #expect(kinds == ContentFieldKind.allCases.map(\.rawValue))
        let computed = (Self.at(defs, "field", "oneOf") as? [[String: Any]] ?? []).first {
            Self.at($0, "properties", "kind", "const") as? String == "computed"
        }
        #expect(computed.flatMap { Self.at($0, "properties", "values", "const") as? [String] } == ContentSchema.computedValues)
    }

    @Test func mønstreneIHendelsenOgFrontmatter() throws {
        let event = try Self.schema("content-event.schema.json")
        let properties = try #require(event["properties"] as? [String: Any])
        #expect(Self.at(properties, "actor", "enum") as? [String] == ContentActor.allCases.map(\.rawValue))
        #expect(Self.at(properties, "action", "enum") as? [String] == ContentAction.allCases.map(\.rawValue))
        #expect(Self.at(properties, "id", "pattern") as? String == ContentSchema.idPattern)
        #expect(Self.at(properties, "field", "pattern") as? String == ContentSchema.namePattern)
        #expect(Self.at(properties, "text_hash", "pattern") as? String == ContentSchema.textHashPattern)
        let value = Self.at(properties, "value", "oneOf") as? [[String: Any]] ?? []
        #expect(value.count == 3)
        #expect(value.first.flatMap { $0["pattern"] as? String } == ContentSchema.valuePattern)
        #expect(value.last.flatMap { Self.at($0, "items", "pattern") as? String } == ContentSchema.listItemPattern)
        let frontmatter = try Self.schema("content-frontmatter.schema.json")
        #expect(Self.at(frontmatter, "properties", "id", "pattern") as? String == ContentSchema.idPattern)
    }

    @Test func mønstreneMatcherHeleStrengen() {
        #expect(ContentSchema.matches("tekster", ContentSchema.relDirPattern))
        #expect(ContentSchema.matches("a/..b", ContentSchema.relDirPattern))
        #expect(!ContentSchema.matches("a/../b", ContentSchema.relDirPattern))
        #expect(!ContentSchema.matches("tekster\n", ContentSchema.relDirPattern))
        #expect(ContentSchema.matches("blåbær-2", ContentSchema.valuePattern))
        #expect(!ContentSchema.matches("Blåbær", ContentSchema.valuePattern))
        #expect(ContentSchema.matches("## Tekst", ContentSchema.headingPattern))
        #expect(!ContentSchema.matches("## Tekst ", ContentSchema.headingPattern))
        #expect(!ContentSchema.matches("####### Tekst", ContentSchema.headingPattern))
    }
}
