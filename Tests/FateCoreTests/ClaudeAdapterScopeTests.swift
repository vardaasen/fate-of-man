import Foundation
import Testing
@testable import FateCore

/// FOM-18 snitt 2: Claude Code-adapteren tolker bare filverktøyene i `PreToolUse`. `Bash` og
/// `PostToolUse` er ikke koblet lenger og gir nekt (fail-closed), aldri tillat.
@Suite("fate guard: Claude Code uten skallvakt")
struct ClaudeAdapterScopeTests {
    @Test func bashGirNekt() throws {
        let repo = try guardRepo(executable: true)
        let out = claude(repo, "Bash", ["command": "echo hei"])
        // Bash har ingen file_path, så adapteren nekter før verktøynavnet vurderes.
        #expect(out.exitCode == 2)
        #expect(out.stderr?.contains("feiler lukket") == true)
    }

    @Test func postToolUseGirNekt() throws {
        let repo = try guardRepo(executable: true)
        let payload = try JSONSerialization.data(withJSONObject: [
            "hook_event_name": "PostToolUse", "tool_name": "Bash", "cwd": repo.path,
            "tool_input": ["command": "echo hei"],
        ] as [String: Any])
        let out = Guard.run(ClaudeCodeAdapter(), stdin: payload, environment: ["CLAUDE_PROJECT_DIR": repo.path])
        #expect(out.exitCode == 2)
        #expect(out.stderr?.contains("ukjent hendelse PostToolUse") == true)
    }
}
