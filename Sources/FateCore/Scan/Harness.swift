import Foundation

/// En `PreToolUse`-hook koblet til i Claude Code-innstillingene.
struct WiredHook: Sendable, Hashable {
    let settingsFile: String
    let matcher: String
    let command: String
    /// Skriptets sti relativt til repoet, når kommandoen peker inn i repoet.
    let scriptPath: String?

    var name: String {
        (scriptPath ?? command).split(separator: "/").last.map(String.init) ?? command
    }

    /// Kontroll-lagene hooken tilhører (pool/hooks/README.md). Ukjente hooks er runtime-porter (L4).
    var layers: [ControlLayer] { hookLayers(name) }
}

/// En skill i en harness-katalog.
struct InstalledSkill: Sendable, Hashable {
    let path: String
    let name: String
    let layer: ControlLayer?
    let humanOnly: Bool
    /// Claude Code leser `disable-model-invocation`; andre harnesser ignorerer feltet.
    let claudeCode: Bool
}

enum Harness {
    static let settingsFiles = [".claude/settings.json", ".claude/settings.local.json"]
    static let skillDirectories = [".claude/skills", ".agents/skills"]
    /// Filverktøyene i Claude Code som kan endre filer (skall dekkes ikke statisk etter ADR-005).
    static let requiredPreTools = ["Edit", "Write", "MultiEdit", "NotebookEdit"]

    /// Wrapperen som sender Claude Code-kall til `fate guard`.
    static let guardWrapper = "fate-guard-claude.sh"

    /// Navnet på Claude Code-vakten kommandoen kaller: wrapperen eller et direkte `fate guard --harness claude`.
    /// `nil` når kommandoen ikke sender kallet til `fate guard` for Claude Code.
    static func claudeGuard(_ command: String) -> String? {
        if command.contains(guardWrapper) { return guardWrapper }
        if AgyWiring.isDirectGuard(command, harness: "claude") { return "fate guard --harness claude" }
        return nil
    }

    /// Leser `PreToolUse`-hooks fra innstillingene. Ugyldig JSON gir et funn i stedet for at skanningen stopper.
    /// `PostToolUse` er ikke en del av filverktøy-porten. Peker den til Claude Code-vakten (`fate-guard-claude.sh`
    /// eller `fate guard --harness claude`), eller dekker en `PreToolUse`-matcher til vakten `Bash`, er koblingen fra før FOM-18: `fate guard` nekter da alle
    /// `Bash`-kall, og det gir `legacy_wiring`.
    static func hooks(_ repo: some RepoReader) -> (hooks: [WiredHook], findings: [Finding]) {
        var preHooks: [WiredHook] = []
        var findings: [Finding] = []
        for file in settingsFiles {
            guard let text = repo.text(file) else { continue }
            guard let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
                findings.append(Finding(code: .settingsInvalid, path: file, message: "ugyldig JSON, så ingen hooks herfra er aktive"))
                continue
            }
            let hooksObj = json["hooks"] as? [String: Any]
            let groups = hooksObj?["PreToolUse"] as? [[String: Any]] ?? []
            for group in groups {
                let matcher = group["matcher"] as? String ?? "*"
                for hook in group["hooks"] as? [[String: Any]] ?? [] where hook["type"] as? String == "command" {
                    guard let command = hook["command"] as? String else { continue }
                    preHooks.append(WiredHook(settingsFile: file, matcher: matcher, command: command,
                                              scriptPath: scriptPath(command)))
                    if let guardName = claudeGuard(command), AgyWiring.matches(matcher, "Bash") {
                        findings.append(Finding(code: .legacyWiring, path: file, message:
                            "PreToolUse-matcheren \"\(matcher)\" sender Bash til \(guardName). Koblingen er fra før FOM-18, og fate guard nekter nå alle Bash-kall: fjern Bash fra matcheren (behold Edit|Write|MultiEdit|NotebookEdit)"))
                    }
                }
            }
            for group in hooksObj?["PostToolUse"] as? [[String: Any]] ?? [] {
                let commands = (group["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String }
                guard let guardName = commands.lazy.compactMap(claudeGuard).first else { continue }
                let matcher = group["matcher"] as? String ?? "*"
                findings.append(Finding(code: .legacyWiring, path: file, message:
                    "PostToolUse (matcher \"\(matcher)\") peker til \(guardName). Koblingen er fra før FOM-18, og fate guard nekter nå PostToolUse: fjern PostToolUse-oppføringen"))
            }
        }
        return (preHooks, findings)
    }

    /// `"$CLAUDE_PROJECT_DIR"/x/y.sh arg` → `x/y.sh`. Relative stier godtas også.
    static func scriptPath(_ command: String) -> String? {
        var c = command.trimmingCharacters(in: .whitespaces)
        var projectRelative = false
        for v in ["\"$CLAUDE_PROJECT_DIR\"", "\"${CLAUDE_PROJECT_DIR}\"", "${CLAUDE_PROJECT_DIR}", "$CLAUDE_PROJECT_DIR"] where c.hasPrefix(v) {
            c = String(c.dropFirst(v.count))
            projectRelative = true
            break
        }
        guard var first = c.split(separator: " ").first.map(String.init) else { return nil }
        first = first.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        if projectRelative {
            return first.hasPrefix("/") ? String(first.dropFirst()) : first
        }
        if first.hasPrefix("./") { return String(first.dropFirst(2)) }
        if first.hasPrefix(".claude/") { return first }
        return nil
    }

    static func skills(_ repo: some RepoReader) -> [InstalledSkill] {
        var skills: [InstalledSkill] = []
        for dir in skillDirectories {
            guard repo.kind(of: dir) == .directory, let names = try? repo.list(dir) else { continue }
            for name in names.sorted() where !name.hasPrefix(".") {
                let path = "\(dir)/\(name)/SKILL.md"
                guard let text = repo.text(path) else { continue }
                let front = frontmatterLines(text)
                let layer = front.lazy.compactMap { line -> ControlLayer? in
                    guard line.trimmingCharacters(in: .whitespaces).hasPrefix("control-layer:") else { return nil }
                    let value = line.split(separator: ":", maxSplits: 1).last?
                        .trimmingCharacters(in: CharacterSet(charactersIn: " \"'")) ?? ""
                    return ControlLayer(rawValue: value)
                }.first
                let humanOnly = front.contains { $0.trimmingCharacters(in: .whitespaces) == "disable-model-invocation: true" }
                skills.append(InstalledSkill(path: path, name: name, layer: layer, humanOnly: humanOnly,
                                             claudeCode: dir == ".claude/skills"))
            }
        }
        return skills
    }

    private static func frontmatterLines(_ text: String) -> [String] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") else { return [] }
        return Array(lines[1..<end])
    }
}
