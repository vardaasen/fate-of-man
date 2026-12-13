import Foundation
import Testing
@testable import FateCore

let contentExamplesDir = repoRoot.appending(path: "docs/schema/content-examples")

/// En midlertidig katalog som slettes når testen er ferdig.
final class TempDir {
    let url: URL
    var path: String { url.path(percentEncoded: false) }

    init(_ prefix: String) throws {
        url = FileManager.default.temporaryDirectory.appending(path: "\(prefix)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

/// Eksemplene for fate-innhold i `docs/schema/content-examples/` og regelen for oppslag av
/// deklarasjonen («Deklarasjonen i eksemplene» i `content.md`).
enum ContentExamples {
    static let shared = contentExamplesDir.appending(path: ContentChecker.declarationName)

    static func names(_ kind: String) -> [String] {
        let dir = contentExamplesDir.appending(path: kind)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false))) ?? []
        return names.filter { !$0.hasPrefix(".") }.sorted()
    }

    /// Eksemplene for CB-reglene og de gyldige `gate-*`: alle kjøres gjennom `fate gate`
    /// (`ContentGateExampleTests`), og kontrollen av et øyeblikksbilde kjøres på `base/` og `head/` i
    /// hvert av dem. Listen over ventende eksempler er fjernet da CB5 kom med i FOM-21 snitt 6.
    static let gateExamples: [String] = [
        "valid/gate-agent-control",
        "valid/gate-agent-create",
        "valid/gate-cb0-no-declaration",
        "invalid/CB0-declaration-changed",
        "invalid/CB0-declaration-created",
        "invalid/CB0-declaration-deleted",
        "invalid/CB1-changed-value-same-hash",
        "invalid/CB1-deleted-event",
        "invalid/CB2-revive-after-owner-edit",
        "invalid/CB3-new-file-approved",
        "invalid/CB4-control-own-edit",
        "invalid/CB5-hash-not-head",
    ]

    /// Brudd kontrollen av `head` gir i et CB-eksempel, med begrunnelse. Alle andre sider består.
    /// CB3 er CT2 for en fil som er ny på grenen: `create` med en tilstand utenfor
    /// `create.states` kan ikke bestå kontrollen av et øyeblikksbilde. Etter `content.md`
    /// kontrolleres `head` bare for id-er uten brudd på CB, så gaten vil ikke melde CT2 her.
    static let headExceptions: [String: Set<ContentRule>] = [
        "invalid/CB3-new-file-approved": [.ct2],
    ]

    static var snapshotValid: [String] { names("valid").map { "valid/\($0)" }.filter { !gateExamples.contains($0) } }
    static var snapshotInvalid: [String] { names("invalid").map { "invalid/\($0)" }.filter { !gateExamples.contains($0) } }

    /// Regelen i navnet: prefikset før første `-`, og `-*` for en gruppe uten nummer (`CD-unknown-key`).
    static func rule(in name: String) -> String {
        let prefix = String(name.prefix(while: { $0 != "-" }))
        return prefix.contains(where: \.isNumber) ? prefix : prefix + "-*"
    }

    /// Par som tester deklarasjonen, har bare sin egen per side.
    static func testsDeclaration(_ name: String) -> Bool {
        let last = name.split(separator: "/").last.map(String.init) ?? name
        return last.hasPrefix("CB0-") || last.hasPrefix("gate-cb0-")
    }

    /// Kopierer `source` til en midlertidig katalog. Uten egen deklarasjon legges den felles inn
    /// når `useShared` er sann.
    static func copy(_ source: URL, useShared: Bool) throws -> TempDir {
        let temp = try TempDir("fate-content-example")
        let target = temp.url.appending(path: "project")
        try FileManager.default.copyItem(at: source, to: target)
        let own = target.appending(path: ContentChecker.declarationName)
        if useShared, !FileManager.default.fileExists(atPath: own.path(percentEncoded: false)) {
            try FileManager.default.copyItem(at: shared, to: own)
        }
        return temp
    }

    static func check(_ temp: TempDir) throws -> ContentReport {
        try ContentChecker.check(root: temp.url.appending(path: "project").path(percentEncoded: false))
    }
}

@Suite("Eksempler: fate-innhold (CL1–CP)")
struct ContentExampleTests {
    @Test func eksempleneFinnes() {
        #expect(ContentExamples.snapshotValid.count >= 1)
        #expect(ContentExamples.snapshotInvalid.count >= 26)
    }

    /// Ingen eksempler hoppes over i stillhet: hvert eksempel for CB og hvert gyldig `gate-*` på disk står
    /// i `gateExamples`, og listen har ingen navn som ikke finnes. Da kjører både gaten og kontrollen av
    /// `base/` og `head/` (`cbEksempelBestårKontrollenPåBaseOgHead`) for alle CB-eksemplene, slik
    /// Definition of Done i `plan/21` krever, og et nytt eksempel kan ikke bli stående utenfor.
    @Test func alleCBEksemplerKjøresGjennomGaten() {
        let onDisk = (ContentExamples.names("valid").map { "valid/\($0)" } + ContentExamples.names("invalid").map { "invalid/\($0)" })
            .filter { name in
                let last = name.split(separator: "/").last.map(String.init) ?? name
                return last.hasPrefix("CB") || last.hasPrefix("gate-")
            }
        #expect(Set(onDisk) == Set(ContentExamples.gateExamples))
        #expect(Set(ContentExamples.gateExamples).count == ContentExamples.gateExamples.count)
    }

    @Test(arguments: ContentExamples.snapshotValid)
    func gyldigEksempelGodtas(_ name: String) throws {
        let temp = try ContentExamples.copy(contentExamplesDir.appending(path: name), useShared: true)
        let report = try ContentExamples.check(temp)
        #expect(report.diagnostics == [], "\(name): \(report.diagnostics.map { "\($0.rule.rawValue) \($0.message)" })")
        #expect(report.groupsChecked == ContentRuleGroup.allCases, "\(name)")
    }

    @Test(arguments: ContentExamples.snapshotInvalid)
    func ugyldigEksempelAvvisesMedRiktigRegel(_ name: String) throws {
        let last = String(name.dropFirst("invalid/".count))
        let expected = try #require(ContentRule(rawValue: ContentExamples.rule(in: last)), "ukjent regel i \(name)")
        let temp = try ContentExamples.copy(contentExamplesDir.appending(path: name), useShared: true)
        let report = try ContentExamples.check(temp)
        #expect(Set(report.diagnostics.map(\.rule)) == [expected],
                "\(name): \(report.diagnostics.map { "\($0.rule.rawValue) \($0.message)" })")
    }

    /// Kontrollen av et øyeblikksbilde består på `base/` og `head/` i hvert CB-eksempel. En side
    /// uten deklarasjon finnes bare i par som tester deklarasjonen, og den er ikke fate-innhold.
    @Test(arguments: ContentExamples.gateExamples)
    func cbEksempelBestårKontrollenPåBaseOgHead(_ name: String) throws {
        for side in ["base", "head"] {
            let source = contentExamplesDir.appending(path: "\(name)/\(side)")
            let hasOwn = FileManager.default.fileExists(
                atPath: source.appending(path: ContentChecker.declarationName).path(percentEncoded: false))
            let ownOnly = ContentExamples.testsDeclaration(name)
            if ownOnly && !hasOwn {
                #expect(throws: ReadError.self, "\(name)/\(side) har ingen deklarasjon og er ikke fate-innhold") {
                    try ContentExamples.check(try ContentExamples.copy(source, useShared: false))
                }
                continue
            }
            #expect(ownOnly || !hasOwn, "\(name)/\(side): bare par som tester deklarasjonen, har sin egen")
            let report = try ContentExamples.check(try ContentExamples.copy(source, useShared: !ownOnly))
            let expected = side == "head" ? ContentExamples.headExceptions[name] ?? [] : []
            #expect(Set(report.diagnostics.map(\.rule)) == expected,
                    "\(name)/\(side): \(report.diagnostics.map { "\($0.rule.rawValue) \($0.message)" })")
        }
    }

    /// `valid/project-basic/expected.json` er det forventede resultatet for kantene, de enkeltstående tekstene, den
    /// effektive tilstanden og `stale`.
    @Test func projectBasicStemmerMedExpectedJSON() throws {
        let dir = contentExamplesDir.appending(path: "valid/project-basic")
        let data = try Data(contentsOf: dir.appending(path: "expected.json"))
        let expected = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let report = try ContentExamples.check(try ContentExamples.copy(dir, useShared: true))

        let edges = (expected["edges"] as? [[String]] ?? []).map { ContentEdge(from: $0[0], to: $0[1]) }
        #expect(report.edges == edges.sorted())
        #expect(report.standalone == expected["standalone"] as? [String])

        let content = try #require(expected["content"] as? [String: [String: Any]])
        let byId = Dictionary(uniqueKeysWithValues: report.files.compactMap { f in f.id.map { ($0, f) } })
        #expect(Set(byId.keys) == Set(content.keys))
        for (id, want) in content {
            let got = try #require(byId[id], "\(id) mangler i rapporten")
            #expect(got.state == want["state"] as? String, "\(id) state")
            #expect(got.effectiveState == want["effective_state"] as? String, "\(id) effective_state")
            #expect(got.readingTime == want["reading_time"] as? String, "\(id) reading_time")
            #expect(got.stale == (want["stale"] as? [String] ?? []), "\(id) stale")
        }
    }

    // MARK: CL1: testen lager symlenken selv

    /// Et prosjekt fra `valid/project-basic` der `transform` lager symlenken.
    private func linked(_ transform: (URL) throws -> Void) throws -> ContentReport {
        let temp = try ContentExamples.copy(contentExamplesDir.appending(path: "valid/project-basic"), useShared: true)
        try transform(temp.url.appending(path: "project"))
        return try ContentExamples.check(temp)
    }

    private func link(_ path: URL, movingTo target: URL) throws {
        try FileManager.default.moveItem(at: path, to: target)
        try FileManager.default.createSymbolicLink(at: path, withDestinationURL: target)
    }

    @Test func cl1SymlenketDeklarasjon() throws {
        let report = try linked { root in
            try link(root.appending(path: "fate-content.json"), movingTo: root.deletingLastPathComponent().appending(path: "decl.json"))
        }
        #expect(Set(report.diagnostics.map(\.rule)) == [.cl1])
        #expect(report.groupsChecked == [.cl])
    }

    @Test func cl1SymlenketInnholdsfilUtenLogg() throws {
        let report = try linked { root in
            try FileManager.default.removeItem(at: root.appending(path: "logg/TX-5.jsonl"))
            try link(root.appending(path: "tekster/TX-5.md"), movingTo: root.deletingLastPathComponent().appending(path: "TX-5.md"))
        }
        #expect(Set(report.diagnostics.map(\.rule)) == [.cl1])
    }

    @Test func cl1SymlenketLoggUtenInnholdsfil() throws {
        let report = try linked { root in
            try FileManager.default.removeItem(at: root.appending(path: "tekster/TX-5.md"))
            try link(root.appending(path: "logg/TX-5.jsonl"), movingTo: root.deletingLastPathComponent().appending(path: "TX-5.jsonl"))
        }
        #expect(Set(report.diagnostics.map(\.rule)) == [.cl1])
    }

    @Test func cl1SymlenketKatalog() throws {
        let report = try linked { root in
            try FileManager.default.removeItem(at: root.appending(path: "logg"))
            try FileManager.default.createDirectory(at: root.appending(path: "logg"), withIntermediateDirectories: false)
            try link(root.appending(path: "tekster"), movingTo: root.deletingLastPathComponent().appending(path: "tekster"))
        }
        #expect(Set(report.diagnostics.map(\.rule)) == [.cl1])
    }

    // MARK: text_hash: testvektorene i content.md

    static let contentDoc = (try? String(contentsOf: repoRoot.appending(path: "docs/schema/content.md"), encoding: .utf8)) ?? ""

    /// En JSON-streng fra dokumentet, som `"Hei.\n"`.
    static func jsonString(_ s: Substring) throws -> String {
        try #require(try JSONSerialization.jsonObject(with: Data(s.utf8), options: .fragmentsAllowed) as? String)
    }

    @Test func testvektoreneForSeksjonen() throws {
        let rows = Self.contentDoc.split(separator: "\n").compactMap {
            $0.wholeMatch(of: /\| `(".*")` \| .* \| `(sha256:[0-9a-f]{64})` \|/)
        }
        #expect(rows.count == 6)
        for row in rows {
            let section = try Self.jsonString(row.1)
            #expect(FateText.hash(section: Array(section.utf8)).rawValue == String(row.2), "\(row.1)")
        }
    }

    @Test func testvektorenForUttrekket() throws {
        let lines = Self.contentDoc.split(separator: "\n")
        let file = try #require(lines.lazy.compactMap { $0.wholeMatch(of: /- \*\*Filen:\*\* `(".*")`/) }.first)
        let text = try #require(lines.lazy.compactMap { $0.wholeMatch(of: /- \*\*`fate_text` normalisert:\*\* `(".*")`/) }.first)
        let hash = try #require(lines.lazy.compactMap { $0.wholeMatch(of: /- \*\*`text_hash`:\*\* `(sha256:[0-9a-f]{64})`/) }.first)
        let expected = FateText.Extraction.text(normalized: Array(try Self.jsonString(text.1).utf8),
                                                hash: TextHash(rawValue: String(hash.1)))
        #expect(FateText.extract(Array(try Self.jsonString(file.1).utf8), heading: "## Tekst") == expected)
    }
}
