import Foundation

/// Claude Code `PreToolUse` for filverktøyene: `hook_event_name`, `tool_name` og `tool_input` på
/// stdin. Exit 0 tillater, exit 2 blokkerer og sender stderr til modellen. Andre hendelser og verktøy
/// (for eksempel `Bash`) er ikke koblet og gir nekt (fail-closed).
public struct ClaudeCodeAdapter: HarnessAdapter {
    public init() {}
    public var id: HarnessID { .claudeCode }
    public var cliName: String { "claude" }

    public func request(stdin: Data, environment: [String: String], repoOverride: String?) throws(GuardFailure) -> GuardRequest {
        let json = try HookJSON.object(stdin)
        switch HookJSON.string(json, "hook_event_name") {
        case nil, "PreToolUse": break
        case let other?: throw GuardFailure("ukjent hendelse \(other)")
        }

        let tool = HookJSON.string(json, "tool_name") ?? ""
        guard let input = json["tool_input"] as? [String: Any] else { throw GuardFailure("\(tool) mangler tool_input") }

        let cwd = HookJSON.string(json, "cwd").flatMap { $0.isEmpty ? nil : $0 }
        let hint = repoOverride ?? environment["CLAUDE_PROJECT_DIR"].flatMap { $0.isEmpty ? nil : $0 }
            ?? cwd ?? FileManager.default.currentDirectoryPath

        guard let path = HookJSON.string(input, "file_path") ?? HookJSON.string(input, "notebook_path"), !path.isEmpty else {
            throw GuardFailure("verktøykallet mangler file_path")
        }

        let operation: FileOperation
        switch tool {
        case "Write":
            operation = .write(content: try HookJSON.requiredString(input, "content", tool: tool), append: false)
        case "Edit":
            operation = .edit([try replacement(input, tool: tool)])
        case "MultiEdit":
            guard let edits = input["edits"] as? [[String: Any]] else { throw GuardFailure("MultiEdit mangler edits") }
            var replacements: [Replacement] = []
            for edit in edits { replacements.append(try replacement(edit, tool: tool)) }
            operation = .edit(replacements)
        case "NotebookEdit":
            operation = .notebook(newSource: HookJSON.string(input, "new_source") ?? "")
        default:
            throw GuardFailure("ukjent verktøy \(tool.isEmpty ? "<mangler>" : tool)")
        }

        return GuardRequest(harness: id, tool: tool,
                            target: try HookJSON.target(rawPath: path, cwd: cwd, rootHint: absolute(hint)),
                            operation: operation)
    }

    private func replacement(_ object: [String: Any], tool: String) throws(GuardFailure) -> Replacement {
        Replacement(old: try HookJSON.requiredString(object, "old_string", tool: tool),
                    new: try HookJSON.requiredString(object, "new_string", tool: tool),
                    all: HookJSON.bool(object, "replace_all"))
    }

    private func absolute(_ path: String) -> String {
        path.hasPrefix("/") ? path : FileManager.default.currentDirectoryPath + "/" + path
    }

    public func render(_ decision: GuardDecision) -> HarnessOutput {
        switch decision {
        case .allow:
            HarnessOutput(exitCode: 0)
        case .deny(let rule, let reason):
            HarnessOutput(stderr: "BLOKKERT (fate guard/\(rule?.rawValue ?? "sti")): \(reason)", exitCode: 2)
        }
    }

    public func renderFailure(_ message: String) -> HarnessOutput {
        HarnessOutput(stderr: "BLOKKERT (fate guard): \(message) – feiler lukket", exitCode: 2)
    }
}
