import Foundation
import Testing
@testable import FateCore

/// FOM-18 snitt 2: Claude Code-adapteren tolker bare filverktøyene i `PreToolUse`. `Bash` og
/// `PostToolUse` er ikke koblet lenger og gir nekt (fail-closed), aldri tillat.
@Suite("fate guard: Claude Code uten skallvakt")
struct ClaudeAdapterScopeTests {
    /// Nektmeldingen sier det samme som `legacy_wiring` i `fate scan`: koblingen er gammel, og hva som skal ut.
    static func expectLegacyMessage(_ out: HarnessOutput, sourceLocation: SourceLocation = #_sourceLocation) {
        let message = out.stderr ?? ""
        #expect(message.contains("fra før FOM-18"), "\(message)", sourceLocation: sourceLocation)
        #expect(message.contains("fjern Bash og PostToolUse fra .claude/settings.json"), "\(message)", sourceLocation: sourceLocation)
        #expect(!message.contains("file_path"), "\(message)", sourceLocation: sourceLocation)
    }

    @Test func bashMedPreToolUseHendelseGirNekt() throws {
        let repo = try guardRepo(executable: true)
        let payload = try JSONSerialization.data(withJSONObject: [
            "hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": repo.path,
            "tool_input": ["command": "echo hei"],
        ] as [String: Any])
        let out = Guard.run(ClaudeCodeAdapter(), stdin: payload, environment: ["CLAUDE_PROJECT_DIR": repo.path])
        #expect(out.exitCode == 2)
        Self.expectLegacyMessage(out)
    }

    @Test func bashGirNekt() throws {
        let repo = try guardRepo(executable: true)
        let out = claude(repo, "Bash", ["command": "echo hei"])
        #expect(out.exitCode == 2)
        Self.expectLegacyMessage(out)
    }

    @Test func postToolUseGirNekt() throws {
        let repo = try guardRepo(executable: true)
        let payload = try JSONSerialization.data(withJSONObject: [
            "hook_event_name": "PostToolUse", "tool_name": "Bash", "cwd": repo.path,
            "tool_input": ["command": "echo hei"],
        ] as [String: Any])
        let out = Guard.run(ClaudeCodeAdapter(), stdin: payload, environment: ["CLAUDE_PROJECT_DIR": repo.path])
        #expect(out.exitCode == 2)
        Self.expectLegacyMessage(out)
    }
}
