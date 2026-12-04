import Testing
@testable import FateCore

@Suite("Streng YAML 1.2-frontmatter")
struct ParserTests {
    func fm(_ body: String) -> String { "---\n\(body)\n---\nTekst\n" }

    func value(_ yaml: String) throws -> YAMLValue {
        try #require(try FrontmatterParser.parse(fm("k: \(yaml)"))["k"]).value
    }

    func error(_ text: String) -> FrontmatterError? {
        do throws(FrontmatterError) { _ = try FrontmatterParser.parse(text); return nil }
        catch { return error }
    }

    @Test func yaml12CoreBoolsk() throws {
        #expect(try value("true") == .bool(true))
        #expect(try value("false") == .bool(false))
        // YAML 1.1-fella (yes/on …) og stor-bokstav-variantene: strenger, ikke boolske.
        for s in ["yes", "no", "on", "off", "y", "Yes", "True", "TRUE", "False", "FALSE"] {
            #expect(try value(s) == .string(s))
        }
        #expect(try value("\"true\"") == .string("true"))
    }

    @Test func skalarer() throws {
        #expect(try value("42") == .int(42))
        #expect(try value("1.5") == .float(1.5))
        #expect(try value("~") == .null)
        #expect(try value("hei verden # kommentar") == .string("hei verden"))
        #expect(try value("a#b") == .string("a#b"))
        #expect(try value("\"a \\\"b\\\" \\u00e6\"") == .string("a \"b\" æ"))
        #expect(try value("'it''s'") == .string("it's"))
        #expect(try value("\"x\"  # k") == .string("x"))
    }

    @Test func lister() throws {
        #expect(try value("[]") == .sequence([]))
        #expect(try value("[\"A-1\", B-2 , 'C-3',]") == .sequence([.string("A-1"), .string("B-2"), .string("C-3")]))
        let raw = try FrontmatterParser.parse(fm("k:\n  - a\n  # kommentar\n  - \"b\"\nn: 1"))
        #expect(raw["k"]?.value == .sequence([.string("a"), .string("b")]))
        #expect(raw["n"]?.value == .int(1))
        #expect(raw["n"]?.line == 6)
        #expect(try FrontmatterParser.parse(fm("k:"))["k"]?.value == .null)
    }

    @Test func crlfOgBom() throws {
        let raw = try FrontmatterParser.parse("\u{FEFF}---\r\nk: v\r\n---\r\n")
        #expect(raw["k"]?.value == .string("v"))
    }

    @Test(arguments: [
        ("k: &a x", "ankre"),
        ("k: *a", "ankre"),
        ("k: !!str x", "tags"),
        ("k: |", "flerlinje"),
        ("k: {a: 1}", "flyt-mapper"),
        ("k: [[a]]", "nøstede"),
        ("k: [a, , b]", "tomt element"),
        ("k: [a", "ikke avsluttet"),
        ("k: \"a", "ikke avsluttet"),
        ("k: \"a\" b", "uventet tekst"),
        ("k: a: b", "mapper"),
        ("k: 1\nk: 2", "duplisert"),
        ("  k: 1", "innrykk"),
        ("\tk: 1", "innrykk"),
        ("k:1", "mellomrom"),
        ("- a", "listeelement"),
        ("bare tekst", "nøkkel: verdi"),
        ("k: - a", "ugyldig start"),
    ])
    func avvisesMedPresisMelding(_ body: String, _ fragment: String) throws {
        let e = try #require(error(fm(body)), "\(body) burde blitt avvist")
        #expect(e.message.contains(fragment), "\(body): \(e.message)")
    }

    @Test func manglendeAvgrensning() {
        #expect(error("k: v\n")?.message.contains("starte med") == true)
        #expect(error("---\nk: v\n")?.message.contains("ikke avsluttet") == true)
    }

    @Test func storBokstavTrueErRegelF() {
        let text = "---\nid: EX-1\ntitle: T\nlevel: tactical\nstatus: backlog\napproved: True\ndepends_on: []\ntools: [read]\n---\n"
        let v = NodeValidator.validate(text: text)
        #expect(v.diagnostics.map(\.rule) == [.field])
        #expect(v.diagnostics.first?.line == 6)
    }

    @Test func syntaksfeilBlirRegelF() {
        let v = NodeValidator.validate(text: "---\nid: &x A-1\n---\n", file: "x.md")
        #expect(v.diagnostics.map(\.rule) == [.field])
        #expect(v.diagnostics.first?.line == 2)
    }
}
