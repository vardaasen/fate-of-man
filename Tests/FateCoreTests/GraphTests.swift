import Foundation
import Testing
@testable import FateCore

/// `RepoReader` i minnet for syntetiske plan-kataloger: sti → innhold.
struct InMemoryReader: RepoReader {
    let files: [String: String]
    var executables: Set<String> = []

    func isExecutable(_ path: String) -> Bool { files[path] != nil && executables.contains(path) }

    func kind(of path: String) -> PathKind {
        if files[path] != nil { return .file }
        return files.keys.contains { $0.hasPrefix(path + "/") } ? .directory : .missing
    }

    func read(_ path: String) throws(ReadError) -> String {
        guard let text = files[path] else { throw ReadError(path: path, message: "finnes ikke") }
        return text
    }

    func list(_ directory: String) throws(ReadError) -> [String] {
        // Direkte barn, som i filsystemet: `a/b/c` gir `b` når `a` listes.
        let prefix = directory.isEmpty ? "" : directory + "/"
        return Array(Set(files.keys.filter { $0.hasPrefix(prefix) }
            .compactMap { $0.dropFirst(prefix.count).split(separator: "/").first.map(String.init) }))
    }
}

/// Lager en plan-fil. `deps` og `status` er det grafreglene bryr seg om.
func planFile(_ id: String, status: String = "backlog", approved: Bool = false, deps: [String] = []) -> String {
    let list = deps.map { "\"\($0)\"" }.joined(separator: ", ")
    return """
    ---
    id: \(id)
    title: "\(id)"
    level: tactical
    status: \(status)
    approved: \(approved)
    depends_on: [\(list)]
    tools: ["read"]
    ---
    """
}

func graph(_ files: [String: String]) throws -> PlanGraph {
    let reader = InMemoryReader(files: Dictionary(uniqueKeysWithValues: files.map { ("p/\($0.key)", $0.value) }))
    let report = try PlanChecker.check(at: "p", reader: reader)
    #expect(report.diagnostics == [])
    return try #require(report.graph)
}

func ids(_ raw: [String]) -> [NodeID] { raw.map { NodeID($0)! } }

@Suite("Eksempler: grafregler, Hasse og front")
struct PlanExampleGraphTests {
    static let invalidGraphDirs: [URL] = {
        let dir = examplesDir.appending(path: "invalid")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false))) ?? []
        return names.filter { $0.hasPrefix("G") && !$0.hasSuffix(".md") }.sorted().map { dir.appending(path: $0) }
    }()

    @Test func katalogEksempleneFinnes() {
        #expect(Self.invalidGraphDirs.count == 7)
    }

    @Test(arguments: invalidGraphDirs)
    func ugyldigKatalogAvvisesMedRiktigRegel(_ dir: URL) throws {
        let name = dir.lastPathComponent
        let expected = try #require(Rule(rawValue: String(name.prefix(while: { $0 != "-" }))))
        let report = try PlanChecker.check(at: dir.path(percentEncoded: false))
        #expect(report.graph == nil)
        #expect(report.rulesSkipped == [])
        #expect(Set(report.diagnostics.map(\.rule)) == [expected], "\(name): \(report.diagnostics.map(\.message))")
    }

    @Test func diamantenStemmerMedExpectedJSON() throws {
        struct Expected: Decodable {
            let hasse_edges: [[String]]
            let eligible: [String]
            let executable: [String]
        }
        let dir = examplesDir.appending(path: "valid/graph-diamond")
        let expected = try JSONDecoder().decode(Expected.self, from: Data(contentsOf: dir.appending(path: "expected.json")))
        let report = try PlanChecker.check(at: dir.path(percentEncoded: false))
        #expect(report.diagnostics == [])
        #expect(report.rulesChecked == Rule.allCases)
        let g = try #require(report.graph)
        #expect(g.hasseEdges.map { [$0.from.rawValue, $0.to.rawValue] } == expected.hasse_edges)
        #expect(g.eligible.map(\.rawValue) == expected.eligible)
        #expect(g.executable.map(\.rawValue) == expected.executable)
        #expect(g.order == ids(["DIA-1", "DIA-2", "DIA-3", "DIA-4"]))
    }

    @Test func witnessesFraGrafen() throws {
        let report = try PlanChecker.check(at: examplesDir.appending(path: "valid/graph-diamond").path(percentEncoded: false))
        let g = try #require(report.graph)
        let (b, c, d) = (NodeID("DIA-2")!, NodeID("DIA-3")!, NodeID("DIA-4")!)
        #expect(g.executableWitness(for: b) != nil)
        #expect(g.executableWitness(for: c) == nil) // Eligible, men ikke approved
        #expect(g.eligibleWitness(for: c) != nil)
        #expect(g.eligibleWitness(for: d) == nil)   // avhengighetene er ikke done

        // Witness fra grafen driver en ekte overgang: C godkjennes av mennesket, så kan agenten starte
        // når grafen (med oppdatert fil) gir Executable-bevis.
        let approvedC = try g.node(c)!.applying(.approve, by: .human)
        #expect(approvedC.state == .backlog(.approved))
        #expect(throws: TransitionError.witnessMismatch(expected: c, got: b)) {
            try approvedC.applying(.start(g.executableWitness(for: b)!), by: .agent)
        }
    }

    @Test func filbruddHopperOverGrafregler() throws {
        let reader = InMemoryReader(files: [
            "p/1-a.md": planFile("A-1"),
            "p/2-b.md": planFile("A-2", status: "active", approved: false), // I1
        ])
        let report = try PlanChecker.check(at: "p", reader: reader)
        #expect(Set(report.diagnostics.map(\.rule)) == [.i1])
        #expect(report.rulesChecked == Rule.fileRules)
        #expect(report.rulesSkipped == [.g1, .g2, .g3, .g4, .g5])
        #expect(report.graph == nil)
    }

    @Test func enkeltfilSjekkesBareMotFilregler() throws {
        let report = try PlanChecker.check(at: examplesDir.appending(path: "invalid/G5-filename-id-mismatch/2-a.md").path(percentEncoded: false))
        #expect(report.ok)
        #expect(report.rulesChecked == Rule.fileRules)
    }
}

@Suite("Hasse-motor og front (syntetiske grafer)")
struct HasseTests {
    @Test func transitivReduksjonPåLangKjede() throws {
        // 1 ← 2 ← 3 ← 4, og 4 lister også 1 og 2 direkte.
        let g = try graph([
            "1-a.md": planFile("X-1"),
            "2-b.md": planFile("X-2", deps: ["X-1"]),
            "3-c.md": planFile("X-3", deps: ["X-2", "X-1"]),
            "4-d.md": planFile("X-4", deps: ["X-1", "X-3", "X-2"]),
        ])
        #expect(g.hasseEdges.map { "\($0.from)>\($0.to)" } == ["X-1>X-2", "X-2>X-3", "X-3>X-4"])
    }

    @Test func numeriskRekkefølge() throws {
        let g = try graph([
            "10-a.md": planFile("FOM-10"),
            "2-b.md": planFile("FOM-2"),
            "9-c.md": planFile("FOM-9", deps: ["FOM-10"]),
        ])
        #expect(g.order == ids(["FOM-2", "FOM-10", "FOM-9"]))
        #expect(g.eligible == ids(["FOM-2", "FOM-10"]))
    }

    @Test func g5GodtarLedendeNuller() throws {
        _ = try graph(["004-a.md": planFile("FOM-4"), "05-b.md": planFile("FOM-0005")])
    }

    @Test func frontPredikater() throws {
        let g = try graph([
            "1-a.md": planFile("P-1", status: "done", approved: true),
            "2-b.md": planFile("P-2", status: "paused", approved: true, deps: ["P-1"]),   // Eligible, ikke Executable
            "3-c.md": planFile("P-3", status: "backlog", approved: true, deps: ["P-1"]),  // Executable
            "4-d.md": planFile("P-4", status: "backlog", approved: false, deps: ["P-1"]), // Eligible
            "5-e.md": planFile("P-5", status: "backlog", approved: true, deps: ["P-3"]),  // ingen av delene
        ])
        #expect(g.eligible == ids(["P-2", "P-3", "P-4"]))
        #expect(g.executable == ids(["P-3"]))
        #expect(Set(g.executable).isSubset(of: g.eligible))
    }

    @Test func treSykelRapporteresSomÉnRing() throws {
        let reader = InMemoryReader(files: [
            "p/1-a.md": planFile("C-1", deps: ["C-3"]),
            "p/2-b.md": planFile("C-2", deps: ["C-1"]),
            "p/3-c.md": planFile("C-3", deps: ["C-2"]),
            "p/4-d.md": planFile("C-4", deps: ["C-1"]),
        ])
        let report = try PlanChecker.check(at: "p", reader: reader)
        #expect(report.diagnostics.map(\.rule) == [.g3])
        #expect(report.diagnostics.first?.message == "G3: sykel C-1 → C-3 → C-2 → C-1")
    }

    @Test func mermaid() throws {
        let g = try graph([
            "1-a.md": planFile("M-1", status: "done", approved: true),
            "2-b.md": planFile("M-2", approved: true, deps: ["M-1"]),
            "3-c.md": planFile("M-3", deps: ["M-1"]),
            "4-d.md": planFile("M-4", deps: ["M-1", "M-2", "M-3"]),
        ])
        let out = Mermaid.render(g)
        let lines = out.split(separator: "\n").map(String.init)
        // `graph BT` + `avhengighet --> avhengig` tegner avhengigheten under noden som bygger på den.
        #expect(lines.first == "graph BT")
        #expect(lines.contains("  M_1[\"M-1 · M-1\"]"))
        let edges = lines.filter { $0.contains(" --> ") }
        #expect(edges == [
            "  M_1 --> M_2",
            "  M_1 --> M_3",
            "  M_2 --> M_4",
            "  M_3 --> M_4",
        ])
        #expect(!out.contains("M_1 --> M_4"))
        #expect(lines.contains("  class M_1 done"))
        #expect(lines.contains("  class M_2 executable"))
        #expect(lines.contains("  class M_3 eligible"))
        #expect(lines.contains("  class M_4 venter"))
    }
}

/// Uavhengig kontroll: Swift-motoren og awk-tolkeren i poolen skal være enige om Executable.
@Suite("Kryssjekk mot pool/hooks/lib/executable.sh")
struct ExecutableScriptCrossCheck {
    func scriptExecutable(_ dir: URL) throws -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = [repoRoot.appending(path: "pool/hooks/lib/executable.sh").path(percentEncoded: false),
                       dir.path(percentEncoded: false)]
        let out = Pipe()
        p.standardOutput = out
        try p.run()
        p.waitUntilExit()
        #expect(p.terminationStatus == 0)
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return text.split(separator: "\n").map(String.init).sorted()
    }

    @Test(arguments: ["plan", "docs/schema/examples/valid/graph-diamond"])
    func sammeExecutable(_ relative: String) throws {
        let dir = repoRoot.appending(path: relative)
        let g = try #require(try PlanChecker.check(at: dir.path(percentEncoded: false)).graph)
        #expect(g.executable.map(\.rawValue).sorted() == (try scriptExecutable(dir)))
    }
}
