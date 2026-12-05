import Foundation
import Testing
@testable import FateCore

@Suite("fate detect: skrivebeskyttet varsler for øktstart")
struct DetectorTests {
    static let pointer = "# CLAUDE.md\n\nLes [`AGENTS.md`](./AGENTS.md).\n"

    func detect(_ start: String, _ files: [String: String]) -> DetectResult {
        Detector.detect(start: start, reader: InMemoryReader(files: files))
    }

    @Test func stilleUtenforGit() {
        let r = detect("/hjem/notater/sub", ["/hjem/notater/sub/a.txt": "x"])
        #expect(r == .notARepo && r.warning == nil && r.repo == nil)
    }

    @Test func sunt() {
        let r = detect("/r", ["/r/.git/HEAD": "ref", "/r/AGENTS.md": "# A", "/r/CLAUDE.md": Self.pointer])
        #expect(r == .healthy(repo: "r") && r.warning == nil)
    }

    /// En manglende pekerfil (her copilot-instructions.md) er ikke drift, bare en harness som ikke brukes.
    @Test func manglendePekerfilErStille() {
        #expect(detect("/r", ["/r/.git/HEAD": "ref", "/r/AGENTS.md": "# A"]) == .healthy(repo: "r"))
    }

    @Test func manglerKontrollflyt() {
        let r = detect("/kode/app", ["/kode/app/.git/HEAD": "ref", "/kode/app/README.md": "x"])
        #expect(r == .missingControlFlow(repo: "app"))
        #expect(r.warning == "fate: app mangler lokal kontrollflyt (ingen AGENTS.md) – se `fate init --profile lett`")
    }

    @Test func kontraktsdrift() {
        let r = detect("/r", ["/r/.git/HEAD": "ref", "/r/AGENTS.md": "# A",
                              "/r/CLAUDE.md": "# C\nLes AGENTS.md.\n- regel 1\n- regel 2\n"])
        #expect(r.code == "contract_drift")
        #expect(r.warning == "fate: r har kontraktsdrift i CLAUDE.md (missing_agents_link, has_list) – kjør `fate scan`")
    }

    /// Git-roten finnes fra en underkatalog, og `.git` kan være en fil (worktree eller submodul).
    @Test func gitRotOppoverOgGitSomFil() {
        let files = ["/w/tre/.git": "gitdir: /w/hoved/.git/worktrees/tre", "/w/tre/a/b/x.swift": "",
                     "/w/tre/AGENTS.md": "# A"]
        #expect(Detector.gitRoot(from: "/w/tre/a/b", reader: InMemoryReader(files: files)) == "/w/tre")
        #expect(detect("/w/tre/a/b", files) == .healthy(repo: "tre"))
    }

    /// Ekte filsystem: dette repoet er sunt, og en midlertidig katalog uten `.git` er stille.
    @Test func ektefilsystem() throws {
        #expect(Detector.detect(start: repoRoot.appending(path: "Sources").path(percentEncoded: false)).code == "healthy")
        let tmp = FileManager.default.temporaryDirectory.appending(path: "fate-detect-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        #expect(Detector.detect(start: tmp.path(percentEncoded: false)) == .notARepo)
    }

    @Test func hookInput() {
        func dir(_ s: String) -> String? { DetectHarness.directory(fromHookInput: Data(s.utf8)) }
        #expect(dir(#"{"cwd":"/a","workspacePaths":["/b"]}"#) == "/a")
        #expect(dir(#"{"cwd":"","workspacePaths":["/b"]}"#) == "/b") // agy kjører i .agents/, bruk arbeidsområdet
        #expect(dir(#"{"sessionId":"x"}"#) == nil)
        #expect(dir("ikke json") == nil)
        #expect(dir("") == nil)
    }

    @Test func svarformatPerHarness() throws {
        let w = #"fate: r har "drift" – kjør `fate scan`"#
        #expect(DetectHarness.claude.render(w) == w)
        #expect(DetectHarness.claude.render(nil) == nil)
        #expect(DetectHarness.copilot.render(nil) == nil)
        #expect(DetectHarness.agy.render(nil) == "{}")

        let copilot = try JSONSerialization.jsonObject(with: Data(DetectHarness.copilot.render(w)!.utf8)) as? [String: String]
        #expect(copilot == ["additionalContext": w])
        let agy = try #require(JSONSerialization.jsonObject(with: Data(DetectHarness.agy.render(w)!.utf8)) as? [String: Any])
        let step = try #require((agy["injectSteps"] as? [[String: [String: String]]])?.first)
        #expect(step == ["systemMessage": ["systemMessage": w]])
    }
}
