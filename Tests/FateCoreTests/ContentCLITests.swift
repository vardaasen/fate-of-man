import Foundation
import Testing
@testable import FateCore

/// `fate content check [repo] [--json]`: tekst eller JSON, exit 0 (sunt), 1 (regelbrudd) og 2
/// (bruks- eller lesefeil), som `fate check`.
@Suite("CLI: fate content check")
struct ContentCLITests {
    func fate(_ args: [String], cwd: String) throws -> (exitCode: Int32, stdout: String, stderr: String) {
        try runProcess(findFateBinary().path(percentEncoded: false), args, cwd: cwd)
    }

    /// Et eksempel kopiert til en midlertidig katalog, med den felles deklarasjonen når det ikke har sin egen.
    static func example(_ name: String) throws -> TempDir {
        try ContentExamples.copy(contentExamplesDir.appending(path: name), useShared: true)
    }

    static func projectPath(_ temp: TempDir) -> String { temp.url.appending(path: "project").path(percentEncoded: false) }

    @Test func sundtProsjektGirExit0() throws {
        let temp = try Self.example("valid/project-basic")
        let res = try fate(["content", "check"], cwd: Self.projectPath(temp))
        #expect(res.exitCode == 0, "\(res.stderr)")
        #expect(res.stdout.contains("ok    tekster/TX-6.md  TX-6  godkjent, effektivt til-kontroll"))
        #expect(res.stdout.hasSuffix("6 filer, 0 brudd (regler: CL1, CD-*, CD1, CD2, CD3, CF-*, CF1, CF2, CF3, CF4, CE-*, CE1, CE2, CE3, CG1, CG2, CG3, CT1, CT2, CT3, CT4, CT5, CP1)\n"))
    }

    @Test func regelbruddGirExit1() throws {
        let temp = try Self.example("invalid/CT3-requirements-unmet")
        let res = try fate(["content", "check", Self.projectPath(temp)], cwd: temp.path)
        #expect(res.exitCode == 1)
        #expect(res.stdout.contains("FEIL  tekster/TX-1.md  TX-1"))
        #expect(res.stdout.contains("[CT3] logg/TX-1.jsonl"))
    }

    @Test func bruddUtenFilVisesForSeg() throws {
        let temp = try Self.example("invalid/CD1-undeclared-state")
        let res = try fate(["content", "check"], cwd: Self.projectPath(temp))
        #expect(res.exitCode == 1)
        #expect(res.stdout.contains("FEIL  fate-content.json"))
        #expect(res.stdout.contains("ikke sjekket: CF-*"))
    }

    @Test func utenDeklarasjonGirExit2() throws {
        let temp = try TempDir("fate-content-cli")
        let res = try fate(["content", "check"], cwd: temp.path)
        #expect(res.exitCode == 2)
        #expect(res.stderr == "fate: fate-content.json: finnes ikke; prosjektet har ingen deklarasjon av fate-innhold\n")
    }

    @Test func bruksfeilGirExit2() throws {
        let temp = try TempDir("fate-content-cli")
        for args in [["content"], ["content", "sjekk"], ["content", "check", "a", "b"], ["content", "check", "--mermaid"],
                     ["content", "check", "--json", "--json"]] {
            let res = try fate(args, cwd: temp.path)
            #expect(res.exitCode == 2, "\(args)")
            #expect(res.stderr.hasPrefix("fate: "), "\(args)")
        }
    }

    /// Tekst fra innholdsfilene kan ikke styre terminalen.
    @Test func tekstutdataRenserKontrolltegn() throws {
        let temp = try Self.example("valid/project-basic")
        let file = temp.url.appending(path: "project/tekster/TX-5.md")
        let text = try String(contentsOf: file, encoding: .utf8)
        try Data(text.replacingOccurrences(of: "written_by: forfatter", with: #"written_by: "ond\u001b[2J""#).utf8).write(to: file)
        let res = try fate(["content", "check"], cwd: Self.projectPath(temp))
        #expect(res.exitCode == 1)
        #expect(!res.stdout.unicodeScalars.contains { $0.value == 0x1B })
    }

    /// `content.md` beskriver kommandoen, exit-kodene og JSON-formen.
    @Test func skjemaetBeskriverKommandoen() {
        let doc = readText(repoRoot.appending(path: "docs/schema/content.md"))
        #expect(doc.contains("fate content check [repo] [--json]"))
        for key in ["`files`", "`edges`", "`standalone`", "`rules_checked`", "`rules_skipped`", "`fate/v1`",
                    "`effective_state`", "`reading_time`", "`stale`"] {
            #expect(doc.contains(key), "\(key)")
        }
        for exit in ["**0**", "**1**", "**2**"] {
            #expect(doc.contains(exit), "\(exit)")
        }
        #expect(!doc.contains("avgjøres i snitt 3"))
    }

    @Test func hjelpetekstenNevnerKommandoen() throws {
        let res = try fate(["help"], cwd: repoRoot.path(percentEncoded: false))
        #expect(res.stdout.contains("fate content check [repo] [--json]"))
    }
}
