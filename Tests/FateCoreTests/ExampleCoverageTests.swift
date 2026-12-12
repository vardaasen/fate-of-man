import Foundation
import Testing

/// Reglene i et skjema og eksemplene i `invalid/` dekker hverandre: hver regel har minst ett
/// eksempel (eller står i tabellen over regler og eksempler som laget av testen), og hvert
/// eksempel viser til en regel som finnes.
enum RuleCoverage {
    /// Reglene i et skjema: punktene `- **<regel>:**` under «Regler», som `- **CD-*:**` og `- **G3:**`.
    static func rules(in doc: URL) throws -> [String] {
        let text = try String(contentsOf: doc, encoding: .utf8)
        return text.split(separator: "\n").compactMap {
            $0.prefixMatch(of: /- \*\*([A-Z][A-Z0-9]*(?:-\*)?):\*\*/).map { String($0.1) }
        }
    }

    /// Regler som ikke kan bæres av et eksempel i git, og som testen lager selv: rader i tabellen
    /// der første celle er regelen og cellen for ugyldige eksempler begynner med «Ingen; testen lager».
    static func madeByTest(in doc: URL) throws -> Set<String> {
        let text = try String(contentsOf: doc, encoding: .utf8)
        return Set(text.split(separator: "\n").compactMap {
            $0.wholeMatch(of: /\| ([A-Z][A-Z0-9]*(?:-\*)?) \| [^|]* \| Ingen; testen lager[^|]* \|/).map { String($0.1) }
        })
    }

    /// Regelen et eksempel viser til: prefikset før første `-`, og `-*` for en gruppe uten nummer.
    static func rule(ofExample name: String) -> String {
        let base = name.hasSuffix(".md") ? String(name.dropLast(3)) : name
        let prefix = String(base.prefix(while: { $0 != "-" }))
        return prefix.contains(where: \.isNumber) ? prefix : prefix + "-*"
    }

    static func invalidExamples(in dir: URL) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.appending(path: "invalid").path(percentEncoded: false))) ?? []
        return names.filter { !$0.hasPrefix(".") }.sorted()
    }

    /// Avvikene, som tekst. Tom når regler og eksempler dekker hverandre.
    static func gaps(doc: URL, examples: URL) throws -> [String] {
        let rules = try rules(in: doc)
        let byTest = try madeByTest(in: doc)
        let examples = invalidExamples(in: examples)
        var gaps: [String] = []
        if rules.isEmpty { gaps.append("fant ingen regler i \(doc.lastPathComponent)") }
        if Set(rules).count != rules.count { gaps.append("en regel er definert flere ganger") }
        let covered = Set(examples.map(rule(ofExample:)))
        for rule in rules where !covered.contains(rule) && !byTest.contains(rule) {
            gaps.append("regelen \(rule) har ikke noe eksempel i invalid/ og er ikke laget av testen")
        }
        for rule in byTest where !rules.contains(rule) {
            gaps.append("tabellen sier at testen lager \(rule), men regelen finnes ikke")
        }
        for name in examples where !rules.contains(rule(ofExample: name)) {
            gaps.append("eksemplet invalid/\(name) viser til \(rule(ofExample: name)), som ikke finnes")
        }
        return gaps
    }
}

@Suite("Regler og eksempler dekker hverandre")
struct ExampleCoverageTests {
    @Test func innhold() throws {
        let gaps = try RuleCoverage.gaps(doc: repoRoot.appending(path: "docs/schema/content.md"),
                                         examples: repoRoot.appending(path: "docs/schema/content-examples"))
        #expect(gaps == [])
    }

    @Test func planNoder() throws {
        let gaps = try RuleCoverage.gaps(doc: repoRoot.appending(path: "docs/schema/plan-node.md"),
                                         examples: repoRoot.appending(path: "docs/schema/examples"))
        #expect(gaps == [])
    }

    /// Testen finner reglene den skal finne, så en tom liste ikke gir grønt.
    @Test func reglene() throws {
        let content = try RuleCoverage.rules(in: repoRoot.appending(path: "docs/schema/content.md"))
        #expect(content.first == "CL1")
        #expect(content.contains("CD-*") && content.contains("CP1") && content.contains("CB5"))
        #expect(content.count == 29)
        #expect(try RuleCoverage.madeByTest(in: repoRoot.appending(path: "docs/schema/content.md")) == ["CL1"])
        let plan = try RuleCoverage.rules(in: repoRoot.appending(path: "docs/schema/plan-node.md"))
        #expect(plan == ["F-*", "I1", "G1", "G2", "G3", "G4", "G5"])
    }
}
