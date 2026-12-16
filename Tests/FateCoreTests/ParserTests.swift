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

    // MARK: Bruddene fra NodeValidator: rekkefølge, node, linje og melding (FOM-30 snitt 6)

    static let validFields: [(FrontmatterKey, String)] = [
        (.id, "A-1"), (.title, "\"A\""), (.level, "tactical"), (.status, "backlog"),
        (.approved, "false"), (.dependsOn, "[]"), (.tools, "[read]"),
    ]

    /// En gyldig node med feltene i rekkefølgen til `FrontmatterKey`, ett per linje fra linje 2, med
    /// verdiene i `change` i stedet.
    func node(_ change: [FrontmatterKey: String] = [:]) -> String {
        fm(Self.validFields.map { key, value in "\(key.rawValue): \(change[key] ?? value)" }.joined(separator: "\n"))
    }

    /// Hvert brudd som regel, node, linje og melding, i rekkefølgen validatoren gir dem.
    func findings(_ text: String) -> [String] {
        NodeValidator.validate(text: text, file: "x.md").diagnostics.map {
            "\($0.rule.rawValue) \($0.node?.rawValue ?? "-") \($0.line.map(String.init) ?? "-") \($0.message)"
        }
    }

    static let levels = "`level` må være strategic | tactical"
    static let statuses = "`status` må være backlog | active | paused | done"
    static let tools = "tillatt: read, edit, bash, web"

    /// Ukjente felt, så felt som mangler i rekkefølgen til `FrontmatterKey`, så feltene i den samme
    /// rekkefølgen, uansett hvor de står i filen. Alle har id-en, og feltene har linjen sin.
    @Test func bruddeneKommerIRekkefølgenTilFeltene() {
        let text = fm("tools: [shell, read, shell]\neier: x\nid: A-1\napproved: \"true\"\nstatus: blocked\nlevel: 3")
        #expect(findings(text) == [
            "F A-1 3 ukjent felt `eier`",
            "F A-1 - mangler påkrevd felt `title`",
            "F A-1 - mangler påkrevd felt `depends_on`",
            "F A-1 7 \(Self.levels), fant heltall 3",
            "F A-1 6 \(Self.statuses), fant streng \"blocked\"",
            "F A-1 5 `approved` må være literalen true eller false (YAML 1.2 core), fant streng \"true\"",
            "F A-1 2 `tools` har ukjent verdi streng \"shell\"; \(Self.tools)",
            "F A-1 2 `tools` har ukjent verdi streng \"shell\"; \(Self.tools)",
        ])
    }

    /// Med en ugyldig id har ingen av bruddene en node, heller ikke I1.
    @Test func ugyldigIdGirBruddUtenNode() {
        #expect(findings(node([.id: "a-1", .title: "\"\"", .level: "x", .status: "active"])) == [
            "F - 2 `id` må være en streng som matcher \(NodeID.pattern), fant streng \"a-1\"",
            "F - 3 `title` må være en streng med minst ett tegn, fant streng \"\"",
            "F - 4 \(Self.levels), fant streng \"x\"",
            "I1 - 6 I1: status `active` krever approved: true",
        ])
    }

    /// I1 for `active` og `done` med `approved: false`, på linjen til `approved`, og bare når både
    /// `status` og `approved` er gyldige.
    @Test func i1BareNårStatusOgApprovedErGyldige() {
        #expect(findings(node([.status: "active"])) == ["I1 A-1 6 I1: status `active` krever approved: true"])
        #expect(findings(node([.status: "done"])) == ["I1 A-1 6 I1: status `done` krever approved: true"])
        #expect(findings(node([.status: "active", .approved: "true"])) == [])
        #expect(findings(node([.status: "blocked"])) == ["F A-1 5 \(Self.statuses), fant streng \"blocked\""])
        #expect(findings(node([.status: "active", .approved: "nei"]))
            == ["F A-1 6 `approved` må være literalen true eller false (YAML 1.2 core), fant streng \"nei\""])
    }

    /// Ett brudd per ugyldig element, på linjen til lista. Duplikater gir et brudd bare når alle
    /// elementene er gyldige. En tom `tools` er et brudd, en tom `depends_on` er det ikke.
    @Test func listeneGirEttBruddPerUgyldigElement() {
        #expect(findings(node([.dependsOn: "[1, x]"])) == [
            "F A-1 7 `depends_on` inneholder ugyldig id heltall 1",
            "F A-1 7 `depends_on` inneholder ugyldig id streng \"x\"",
        ])
        #expect(findings(node([.dependsOn: "[1, B-2, B-2]"])) == ["F A-1 7 `depends_on` inneholder ugyldig id heltall 1"])
        #expect(findings(node([.dependsOn: "[B-2, B-2]"])) == ["F A-1 7 `depends_on` har dupliserte verdier"])
        #expect(findings(node([.dependsOn: "B-2"])) == ["F A-1 7 `depends_on` må være en liste, fant streng \"B-2\""])
        #expect(findings(node([.tools: "[shell, read, read]"])) == ["F A-1 8 `tools` har ukjent verdi streng \"shell\"; \(Self.tools)"])
        #expect(findings(node([.tools: "[read, read]"])) == ["F A-1 8 `tools` har dupliserte verdier"])
        #expect(findings(node([.tools: "[]"])) == ["F A-1 8 `tools` må ha minst én verdi"])
        #expect(findings(node([.tools: "read"])) == ["F A-1 8 `tools` må være en liste, fant streng \"read\""])
        #expect(findings(node([.dependsOn: "[1]", .tools: "[]"]))
            == ["F A-1 7 `depends_on` inneholder ugyldig id heltall 1", "F A-1 8 `tools` må ha minst én verdi"])
        #expect(findings(node()) == [])
    }

    /// `title` må være en streng med minst ett tegn, og `approved` bare true eller false.
    @Test func tittelOgApprovedGodtarBareRiktigType() {
        #expect(findings(node([.title: "5"])) == ["F A-1 3 `title` må være en streng med minst ett tegn, fant heltall 5"])
        #expect(findings(node([.title: "\"\""])) == ["F A-1 3 `title` må være en streng med minst ett tegn, fant streng \"\""])
        #expect(findings(node([.approved: "\"true\""]))
            == ["F A-1 6 `approved` må være literalen true eller false (YAML 1.2 core), fant streng \"true\""])
    }

    /// Hver YAML-type har sin tekst i meldingen.
    @Test func meldingenBeskriverYAMLTypen() {
        let found = ["\"x\"": "streng \"x\"", "true": "boolsk true", "3": "heltall 3", "1.5": "desimaltall 1.5",
                     "null": "null", "[a, b]": "liste med 2 element(er)"]
        for (yaml, text) in found {
            #expect(findings(node([.level: yaml])) == ["F A-1 4 \(Self.levels), fant \(text)"], "\(yaml)")
        }
    }
}
