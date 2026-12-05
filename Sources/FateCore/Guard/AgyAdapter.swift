import Foundation

/// Antigravity CLI (`agy`) `PreToolUse` fra `.agents/hooks.json`: `toolCall.{name, args}` på stdin,
/// svar som JSON på stdout med exit 0. Verifisert empirisk mot agy 1.5.14 (se `## Notat` i FOM-08):
/// - `{"decision":"ask"}` følger agy sin vanlige tillatelseshåndtering; `allow` ville hoppet over den.
/// - `{}` og `{"decision":""}` gir nekt, og tom stdout slipper gjennom. Derfor svarer adapteren alltid
///   med en eksplisitt `decision`.
/// - `edit_file` erstatter alle forekomster av `Target`. `write_file` kan ha `Append: true`.
public struct AgyAdapter: HarnessAdapter {
    public init() {}
    public var id: HarnessID { .agy }
    public var cliName: String { "agy" }

    public func request(stdin: Data, environment: [String: String], repoOverride: String?) throws(GuardFailure) -> GuardRequest {
        let json = try HookJSON.object(stdin)
        if let event = HookJSON.string(json, "hookEventName"), event != "PreToolUse" {
            throw GuardFailure("forventet PreToolUse, fikk \(event)")
        }
        guard let call = json["toolCall"] as? [String: Any] else { throw GuardFailure("toolCall mangler") }
        let tool = HookJSON.string(call, "name") ?? ""
        guard let args = call["args"] as? [String: Any] else { throw GuardFailure("\(tool) mangler args") }
        guard let path = HookJSON.string(args, "Path"), !path.isEmpty else { throw GuardFailure("\(tool) mangler Path") }

        let operation: FileOperation
        switch tool {
        case "write_file":
            operation = .write(content: try HookJSON.requiredString(args, "Content", tool: tool),
                               append: HookJSON.bool(args, "Append"))
        case "edit_file":
            operation = .edit([Replacement(old: try HookJSON.requiredString(args, "Target", tool: tool),
                                           new: try HookJSON.requiredString(args, "Replacement", tool: tool),
                                           all: true)])
        default:
            throw GuardFailure("ukjent verktøy \(tool.isEmpty ? "<mangler>" : tool)")
        }

        // Hook-prosessen kjører i katalogen med hooks.json (`.agents/`), så `.` er aldri repo-roten.
        let cwd = HookJSON.string(json, "cwd").flatMap { $0.hasPrefix("/") ? $0 : nil }
        let workspaces = (json["workspacePaths"] as? [String] ?? []).filter { $0.hasPrefix("/") }
        guard let hint = repoOverride ?? workspace(containing: path, cwd: cwd, in: workspaces) ?? workspaces.first ?? cwd else {
            throw GuardFailure("verken workspacePaths eller cwd er oppgitt")
        }
        return GuardRequest(harness: id, tool: tool,
                            target: try HookJSON.target(rawPath: path, cwd: cwd, rootHint: hint),
                            operation: operation)
    }

    /// Arbeidsområdet som inneholder filen, når agy har flere.
    private func workspace(containing path: String, cwd: String?, in workspaces: [String]) -> String? {
        let absolute = path.hasPrefix("/") ? path : (cwd.map { $0 + "/" + path } ?? path)
        guard let file = try? PathResolution.physical(absolute) else { return nil }
        return workspaces.first { ws in
            guard let root = try? PathResolution.physical(ws) else { return false }
            return file == root || file.hasPrefix(root + "/")
        }
    }

    public func render(_ decision: GuardDecision) -> HarnessOutput {
        switch decision {
        case .allow:
            HarnessOutput(stdout: Self.json(["decision": "ask"]), exitCode: 0)
        case .deny(let rule, let reason):
            deny("BLOKKERT (fate guard/\(rule?.rawValue ?? "sti")): \(reason)")
        }
    }

    public func renderFailure(_ message: String) -> HarnessOutput {
        deny("BLOKKERT (fate guard): \(message) – feiler lukket")
    }

    private func deny(_ reason: String) -> HarnessOutput {
        HarnessOutput(stdout: Self.json(["decision": "deny", "reason": reason]), exitCode: 0)
    }

    static func json(_ object: [String: String]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}
