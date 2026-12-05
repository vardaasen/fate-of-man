import Foundation

extension HarnessID {
    public static let copilot = HarnessID(rawValue: "copilot")
}

/// GitHub Copilot CLI `preToolUse` fra `.github/hooks/*.json`: `toolName` og `toolArgs` på stdin, svar som
/// JSON på stdout med exit 0. Verifisert empirisk mot Copilot CLI 1.0.121 (se `## Notat` i FOM-09):
/// - Filverktøyene er `create` (`path`, `file_text`) og `edit` (`path`, `old_str`, `new_str`) for
///   Claude-modeller, og `apply_patch` for GPT-modeller. For `apply_patch` er `toolArgs` en rå patch-streng
///   som kan endre flere filer i ett kall.
/// - `{"permissionDecision":"allow"}` hopper over Copilot sin tillatelseshåndtering, også `--deny-tool`.
///   Et svar uten `permissionDecision` lar den gjelde, så tillat er bare en begrunnelse.
/// - `{}`, tom stdout, ugyldig JSON og tidsavbrudd slipper kallet gjennom. Derfor svarer adapteren alltid
///   med eksplisitt JSON, og wrapperen gjør alt annet om til `deny`.
public struct CopilotAdapter: HarnessAdapter {
    public init() {}
    public var id: HarnessID { .copilot }
    public var cliName: String { "copilot" }

    public func request(stdin: Data, environment: [String: String], repoOverride: String?) throws(GuardFailure) -> GuardRequest {
        let all = try requests(stdin: stdin, environment: environment, repoOverride: repoOverride)
        guard all.count == 1, let only = all.first else { throw GuardFailure("verktøykallet endrer \(all.count) filer") }
        return only
    }

    public func requests(stdin: Data, environment: [String: String], repoOverride: String?) throws(GuardFailure) -> [GuardRequest] {
        let json = try HookJSON.object(stdin)
        guard let tool = HookJSON.string(json, "toolName"), !tool.isEmpty else { throw GuardFailure("toolName mangler") }
        let cwd = HookJSON.string(json, "cwd").flatMap { $0.hasPrefix("/") ? $0 : nil }
        let project = environment["COPILOT_PROJECT_DIR"].flatMap { $0.hasPrefix("/") ? $0 : nil }
        guard let hint = repoOverride ?? project ?? cwd else {
            throw GuardFailure("verken COPILOT_PROJECT_DIR eller cwd er oppgitt")
        }

        let changes: [(path: String, operation: FileOperation)]
        switch tool {
        case "create":
            let args = try objectArgs(json, tool: tool)
            changes = [(try path(args, tool: tool),
                        .write(content: try HookJSON.requiredString(args, "file_text", tool: tool), append: false))]
        case "edit":
            // Copilot krever at `old_str` er unik og feiler ellers. Alle forekomster er da det samme, og
            // trygt hvis det ikke stemmer.
            let args = try objectArgs(json, tool: tool)
            changes = [(try path(args, tool: tool),
                        .edit([Replacement(old: try HookJSON.requiredString(args, "old_str", tool: tool),
                                           new: try HookJSON.requiredString(args, "new_str", tool: tool),
                                           all: true)]))]
        case "apply_patch":
            guard let patch = json["toolArgs"] as? String else { throw GuardFailure("apply_patch mangler patch-tekst") }
            changes = try ApplyPatch.changes(patch)
        default:
            throw GuardFailure("ukjent verktøy \(tool)")
        }

        var result: [GuardRequest] = []
        for change in changes {
            result.append(GuardRequest(harness: id, tool: tool,
                                       target: try HookJSON.target(rawPath: change.path, cwd: cwd, rootHint: hint),
                                       operation: change.operation))
        }
        return result
    }

    /// `toolArgs` som objekt, eller som JSON-streng med et objekt.
    private func objectArgs(_ json: [String: Any], tool: String) throws(GuardFailure) -> [String: Any] {
        if let args = json["toolArgs"] as? [String: Any] { return args }
        if let text = json["toolArgs"] as? String { return try HookJSON.object(Data(text.utf8)) }
        throw GuardFailure("\(tool) mangler toolArgs")
    }

    private func path(_ args: [String: Any], tool: String) throws(GuardFailure) -> String {
        guard let path = HookJSON.string(args, "path"), !path.isEmpty else { throw GuardFailure("\(tool) mangler path") }
        return path
    }

    public func render(_ decision: GuardDecision) -> HarnessOutput {
        switch decision {
        case .allow:
            Self.output(["permissionDecisionReason": "fate guard: tillatt, Copilot sin vanlige tillatelseshåndtering gjelder"])
        case .deny(let rule, let reason):
            deny("BLOKKERT (fate guard/\(rule?.rawValue ?? "sti")): \(reason)")
        }
    }

    public func renderFailure(_ message: String) -> HarnessOutput {
        deny("BLOKKERT (fate guard): \(message) – feiler lukket")
    }

    private func deny(_ reason: String) -> HarnessOutput {
        Self.output(["permissionDecision": "deny", "permissionDecisionReason": reason])
    }

    private static func output(_ object: [String: String]) -> HarnessOutput {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return HarnessOutput(stdout: String(decoding: data, as: UTF8.self), exitCode: 0)
    }
}

/// Tolker patch-formatet til `apply_patch` (`*** Begin Patch` … `*** End Patch`) til én endring per fil.
/// Tolkningen er streng: alt den ikke kjenner, gir nekt.
enum ApplyPatch {
    static func changes(_ patch: String) throws(GuardFailure) -> [(path: String, operation: FileOperation)] {
        var lines = patch.components(separatedBy: "\n")
        while lines.last?.isEmpty == true { lines.removeLast() }
        guard lines.first == "*** Begin Patch", lines.last == "*** End Patch" else {
            throw GuardFailure("apply_patch: mangler *** Begin Patch / *** End Patch")
        }
        lines = Array(lines.dropFirst().dropLast())

        var result: [(path: String, operation: FileOperation)] = []
        var i = 0
        func body() -> [String] {
            var out: [String] = []
            while i < lines.count, !lines[i].hasPrefix("*** ") || lines[i] == "*** End of File" {
                out.append(lines[i]); i += 1
            }
            return out
        }
        while i < lines.count {
            let header = lines[i]; i += 1
            if let path = header.value(after: "*** Add File: ") {
                var content: [String] = []
                for line in body() {
                    guard line.hasPrefix("+") else { throw GuardFailure("apply_patch: ugyldig linje i Add File \(path)") }
                    content.append(String(line.dropFirst()))
                }
                result.append((path, .write(content: content.map { $0 + "\n" }.joined(), append: false)))
            } else if let path = header.value(after: "*** Delete File: ") {
                // Sletting vurderes som at filen blir tom: kode krever en Executable node, og en plan-fil
                // uten frontmatter blokkeres.
                guard body().isEmpty else { throw GuardFailure("apply_patch: innhold etter Delete File \(path)") }
                result.append((path, .write(content: "", append: false)))
            } else if let path = header.value(after: "*** Update File: ") {
                if i < lines.count, lines[i].hasPrefix("*** Move to: ") {
                    throw GuardFailure("apply_patch: flytting (Move to) støttes ikke")
                }
                result += try update(path, body())
            } else {
                throw GuardFailure("apply_patch: ukjent linje \(header)")
            }
        }
        return result
    }

    /// Hver hunk blir en erstatning av alle forekomster (trygt, som i `agy`). En hunk uten gammel tekst legger
    /// til på slutten av filen.
    private static func update(_ path: String, _ body: [String]) throws(GuardFailure) -> [(path: String, operation: FileOperation)] {
        var hunks: [(old: [String], new: [String])] = []
        for line in body {
            if line.hasPrefix("@@") { hunks.append(([], [])); continue }
            if line == "*** End of File" { continue }
            if hunks.isEmpty { hunks.append(([], [])) }
            let text = String(line.dropFirst())
            switch line.first {
            case " ", nil: hunks[hunks.count - 1].old.append(text); hunks[hunks.count - 1].new.append(text)
            case "-": hunks[hunks.count - 1].old.append(text)
            case "+": hunks[hunks.count - 1].new.append(text)
            default: throw GuardFailure("apply_patch: ugyldig linje i Update File \(path)")
            }
        }
        hunks.removeAll { $0.old.isEmpty && $0.new.isEmpty }
        guard !hunks.isEmpty else { throw GuardFailure("apply_patch: Update File \(path) uten endringer") }

        var replacements: [Replacement] = []
        var result: [(path: String, operation: FileOperation)] = []
        for hunk in hunks {
            if hunk.old.isEmpty {
                result.append((path, .write(content: hunk.new.map { $0 + "\n" }.joined(), append: true)))
            } else {
                replacements.append(Replacement(old: hunk.old.joined(separator: "\n"),
                                                new: hunk.new.joined(separator: "\n"), all: true))
            }
        }
        if !replacements.isEmpty { result.insert((path, .edit(replacements)), at: 0) }
        return result
    }
}

private extension String {
    func value(after prefix: String) -> String? {
        guard hasPrefix(prefix) else { return nil }
        let rest = dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? nil : rest
    }
}
