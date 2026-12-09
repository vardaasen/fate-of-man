import Foundation

/// Funn og bevis for én harness, før de samles i `ScanReport`.
struct WiringResult: Sendable {
    var evidence: [(ControlLayer, Evidence)] = []
    var findings: [(ControlLayer, Finding)] = []
}

/// Kontroll-lagene en hook dekker, ut fra navnet (pool/hooks/README.md). Ukjente hooks regnes som
/// runtime-porter (L4).
func hookLayers(_ name: String) -> [ControlLayer] {
    switch name {
    case "fate-guard-claude.sh", "fate-guard-agy.sh", "fate-guard-copilot.sh", "fate guard": [.l2, .l3, .l4]
    case "require-executable-node.sh": [.l2, .l3]
    case "protect-approved.sh": [.l2]
    case "no-machine-paths.sh": [.l4]
    default: [.l4]
    }
}

/// `agy`-hooks i `.agents/hooks.json` (og `.agent/`, `_agents/`, `_agent/`).
/// Empirisk (FOM-08, snitt 2): agy blokkerer ved exit ≠ 0 og ugyldig JSON, men slipper gjennom ved
/// tom stdout. Hooken kjører i katalogen med `hooks.json`.
enum AgyWiring {
    static let directories = [".agents", ".agent", "_agents", "_agent"]
    /// Filverktøyene i agy som kan endre filer (skall dekkes ikke statisk etter ADR-005).
    static let requiredTools = ["edit_file", "write_file"]

    static func scan(_ repo: some RepoReader) -> WiringResult {
        var result = WiringResult()
        for dir in directories {
            let file = "\(dir)/hooks.json"
            guard let text = repo.text(file) else { continue }
            guard let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
                result.findings.append((.l4, Finding(code: .settingsInvalid, path: file, message: "ugyldig JSON, så ingen agy-hooks herfra er aktive")))
                continue
            }
            for name in json.keys.sorted() {
                guard let spec = json[name] as? [String: Any] else { continue }
                let enabled = spec["enabled"] as? Bool ?? true
                for group in spec["PreToolUse"] as? [[String: Any]] ?? [] {
                    let matcher = group["matcher"] as? String ?? ""
                    for handler in group["hooks"] as? [[String: Any]] ?? [] where (handler["type"] as? String ?? "command") == "command" {
                        guard let command = handler["command"] as? String else { continue }
                        check(name: name, command: command, matcher: matcher, enabled: enabled,
                              dir: dir, file: file, repo: repo, into: &result)
                    }
                }
            }
        }
        return result
    }

    private static func check(name: String, command: String, matcher: String, enabled: Bool,
                              dir: String, file: String, repo: some RepoReader, into result: inout WiringResult) {
        let direct = isDirectGuard(command)
        let script = direct ? nil : scriptPath(command, dir: dir)
        let hookName = direct ? "fate guard" : (script ?? command).split(separator: "/").last.map(String.init) ?? command
        let layers = hookLayers(hookName)

        guard enabled else {
            result.findings.append((layers[0], Finding(code: .hookDisabled, path: file, message: "agy-hook \(name) (\(hookName)) er slått av med \"enabled\": false")))
            return
        }
        let missingTools = requiredTools.filter { !matches(matcher, $0) }
        if let script {
            guard repo.kind(of: script) == .file else {
                result.findings.append((layers[0], Finding(code: .hookMissing, path: script, message: "\(hookName) er koblet i \(file), men finnes ikke")))
                return
            }
            guard repo.isExecutable(script) else {
                result.findings.append((layers[0], Finding(code: .hookNotExecutable, path: script, message: "\(hookName) er ikke kjørbar (chmod +x)")))
                return
            }
        }
        let how = direct
            ? "direkte `fate guard --harness agy` (agy blokkerer ved exit ≠ 0; wrapperen fate-guard-agy.sh er anbefalt mal)"
            : "PreToolUse-hook \(hookName)"
        guard missingTools.isEmpty else {
            result.findings.append((layers[0], Finding(code: .matcherIncomplete, path: file,
                message: "agy-hook \(name) (\(hookName)): matcher \"\(matcher)\" dekker ikke \(missingTools.joined(separator: ", "))")))
            for layer in layers {
                result.evidence.append((layer, Evidence(enforcement: .mykRegel, path: file,
                                                        detail: "\(how) (matcher \(matcher); dekker ikke \(missingTools.joined(separator: ", ")))",
                                                        coverage: .harness(.agy, .fileTools))))
            }
            return
        }
        for layer in layers {
            result.evidence.append((layer, Evidence(enforcement: .hardPort, path: file,
                                                    detail: "\(how) (matcher \(matcher))",
                                                    coverage: .harness(.agy, .fileTools))))
        }
    }

    /// `fate guard --harness <harness>`, eventuelt med miljøvariabler eller sti foran `fate`.
    static func isDirectGuard(_ command: String, harness: String = "agy") -> Bool {
        let tokens = commandTokens(command)
        guard let first = tokens.first, first == "fate" || first.hasSuffix("/fate") else { return false }
        return tokens.dropFirst().first == "guard" && command.contains("--harness \(harness)")
    }

    /// Skriptets sti i repoet, regnet relativt til katalogen med `hooks.json`. `nil` når kommandoen
    /// peker utenfor repoet (absolutt sti eller `~`), og da kan den ikke sjekkes.
    static func scriptPath(_ command: String, dir: String) -> String? {
        guard let first = commandTokens(command).first, !first.hasPrefix("/"), !first.hasPrefix("~") else { return nil }
        var parts = dir.split(separator: "/").map(String.init)
        for part in first.split(separator: "/").map(String.init) {
            switch part {
            case ".": continue
            case "..":
                guard !parts.isEmpty else { return nil }
                parts.removeLast()
            default: parts.append(part)
            }
        }
        return parts.joined(separator: "/")
    }

    /// Ordene i kommandoen, uten innledende `VAR=verdi` og anførselstegn.
    static func commandTokens(_ command: String) -> [String] {
        let words = command.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"'")) }
        return Array(words.drop { $0.contains("=") && !$0.hasPrefix("-") && !$0.hasPrefix("/") && !$0.hasPrefix(".") })
    }

    /// agy-matcher: `*` eller tom streng betyr alle verktøy, ellers regex som må matche hele navnet.
    static func matches(_ matcher: String, _ tool: String) -> Bool {
        if matcher.isEmpty || matcher == "*" { return true }
        guard let regex = try? NSRegularExpression(pattern: "^(?:\(matcher))$") else { return false }
        return regex.firstMatch(in: tool, range: NSRange(tool.startIndex..., in: tool)) != nil
    }
}

/// GitHub Copilot CLI-hooks: `preToolUse` i `.github/hooks/*.json` og `hooks` i `.github/copilot/settings.json`.
/// Empirisk (FOM-09, snitt 1): filverktøyene er `create`, `edit` og `apply_patch`. Tidsavbrudd, `{}`, tom
/// stdout og ugyldig JSON slipper kallet gjennom. `disableAllHooks` slår av repo-hooks, og hash-formatet i
/// `disabledHooks` er udokumentert. Repo-hooks kjører bare i en klarert mappe.
enum CopilotWiring {
    static let hookDirectory = ".github/hooks"
    static let settingsFiles = [".github/copilot/settings.json", ".github/copilot/settings.local.json"]
    /// Copilot leser også `disableAllHooks` og `disabledHooks` herfra.
    static let claudeSettingsFiles = [".claude/settings.json", ".claude/settings.local.json"]
    static let requiredTools = ["create", "edit", "apply_patch"]

    static func scan(_ repo: some RepoReader) -> (result: WiringResult, notes: [String]) {
        var result = WiringResult()
        var sources: [(file: String, dir: String, entries: [[String: Any]])] = []
        var disableAll: String?
        var disabledList: String?

        let hookFiles = ((try? repo.list(hookDirectory)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
        for file in hookFiles.map({ "\(hookDirectory)/\($0)" }) + settingsFiles + claudeSettingsFiles {
            guard let text = repo.text(file) else { continue }
            let own = !claudeSettingsFiles.contains(file)
            guard let json = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
                // Ugyldig `.claude/settings.json` rapporteres allerede for Claude Code.
                if own { result.findings.append((.l4, Finding(code: .settingsInvalid, path: file, message: "ugyldig JSON, så ingen Copilot-hooks herfra er aktive"))) }
                continue
            }
            if !file.hasPrefix(hookDirectory) {
                if json["disableAllHooks"] as? Bool == true { disableAll = disableAll ?? file }
                if let list = json["disabledHooks"] as? [Any], !list.isEmpty { disabledList = disabledList ?? file }
            }
            if own, let entries = (json["hooks"] as? [String: Any])?["preToolUse"] as? [[String: Any]] {
                sources.append((file, String(file[..<file.lastIndex(of: "/")!]), entries))
            }
        }

        for source in sources {
            for entry in source.entries where (entry["type"] as? String ?? "command") == "command" {
                guard let command = entry["osx"] as? String ?? entry["bash"] as? String ?? entry["command"] as? String else { continue }
                check(command: command, matcher: entry["matcher"] as? String ?? "", cwd: entry["cwd"] as? String,
                      source: source.file, dir: source.dir, disableAll: disableAll, disabledList: disabledList,
                      repo: repo, into: &result)
            }
        }

        var notes: [String] = []
        if sources.allSatisfy({ $0.entries.isEmpty }), !Harness.hooks(repo).hooks.isEmpty {
            notes.append("Copilot CLI kjører også PreToolUse-hookene i .claude/settings.json, men med Copilot sine argumentfelt "
                + "(path, old_str; apply_patch som streng). fate-guard-claude.sh nekter da alle filskrivinger, og en hook som leser "
                + "file_path kan slippe kallet gjennom. Copilot har ingen egen port: koble fate-guard-copilot.sh i .github/hooks/")
        }
        return (result, notes)
    }

    private static func check(command: String, matcher: String, cwd: String?, source: String, dir: String,
                              disableAll: String?, disabledList: String?, repo: some RepoReader, into result: inout WiringResult) {
        let direct = AgyWiring.isDirectGuard(command, harness: "copilot")
        let script = direct ? nil : scriptPath(command, hookDir: dir, cwd: cwd)
        let hookName = direct ? "fate guard" : (script ?? command).split(separator: "/").last.map(String.init) ?? command
        let layer = hookLayers(hookName)[0]
        func fail(_ code: FindingCode, _ path: String, _ message: String) {
            result.findings.append((layer, Finding(code: code, path: path, message: message)))
        }

        if let disableAll {
            return fail(.hookDisabled, source, "Copilot-hook \(hookName) er slått av med disableAllHooks i \(disableAll)")
        }
        if !direct {
            guard let script else {
                return fail(.hookMissing, source, "Copilot-hook \(command): skriptstien kan ikke løses i repoet")
            }
            guard repo.kind(of: script) == .file else {
                return fail(.hookMissing, script, "\(hookName) er koblet i \(source), men finnes ikke")
            }
            guard repo.isExecutable(script) else {
                return fail(.hookNotExecutable, script, "\(hookName) er ikke kjørbar (chmod +x)")
            }
        }
        let how = direct
            ? "direkte `fate guard --harness copilot` (wrapperen fate-guard-copilot.sh er anbefalt mal)"
            : "preToolUse-hook \(hookName)"
        let missingTools = requiredTools.filter { !AgyWiring.matches(matcher, $0) }
        guard missingTools.isEmpty else {
            fail(.matcherIncomplete, source, "Copilot-hook \(hookName): matcher \"\(matcher)\" dekker ikke \(missingTools.joined(separator: ", "))")
            let detail = "\(how) (matcher \(matcher.isEmpty ? "<alle>" : matcher); dekker ikke \(missingTools.joined(separator: ", ")); bare i klarert mappe; tidsavbrudd slipper kallet gjennom)"
            for l in hookLayers(hookName) {
                result.evidence.append((l, Evidence(enforcement: .mykRegel, path: source, detail: detail,
                                                    coverage: .harness(.copilot, .fileTools))))
            }
            return
        }
        let detail = "\(how) (matcher \(matcher.isEmpty ? "<alle>" : matcher); bare i klarert mappe; tidsavbrudd slipper kallet gjennom)"
        if let disabledList {
            fail(.hookDisabled, disabledList, "disabledHooks i \(disabledList) er ikke tom. Innholds-hashen er udokumentert, så det kan ikke avgjøres om \(hookName) er slått av")
            result.evidence.append((layer, Evidence(enforcement: .mykRegel, path: source, detail: detail + "; kan stå i disabledHooks",
                                                    coverage: .harness(.copilot, .fileTools))))
            return
        }
        for l in hookLayers(hookName) {
            result.evidence.append((l, Evidence(enforcement: .hardPort, path: source, detail: detail,
                                                coverage: .harness(.copilot, .fileTools))))
        }
    }

    /// Skriptets sti i repoet. Kommandoen kjører i repo-roten (eller `cwd`), og `$COPILOT_HOOK_DIR` er
    /// katalogen med hookfilen. `nil` når stien peker utenfor repoet eller ikke kan løses.
    static func scriptPath(_ command: String, hookDir: String, cwd: String?) -> String? {
        guard var token = AgyWiring.commandTokens(command).first?.replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "'", with: "") else { return nil }
        var base = cwd ?? ""
        var anchored = false
        for (variable, dir) in [("COPILOT_HOOK_DIR", hookDir), ("COPILOT_PROJECT_DIR", ""), ("CLAUDE_PROJECT_DIR", "")] {
            for form in ["$\(variable)/", "${\(variable)}/"] where !anchored && token.hasPrefix(form) {
                token = String(token.dropFirst(form.count))
                base = dir
                anchored = true
            }
        }
        if base.hasPrefix("/") || base.hasPrefix("~") || base.contains("$") { return nil }
        // Et ord uten `/` er en kommando fra PATH, ikke et skript i repoet.
        guard anchored || token.contains("/"), !token.contains("$") else { return nil }
        return AgyWiring.scriptPath(token, dir: base)
    }
}

/// Git-gulvet (`pre-commit` og `pre-merge-commit`) gjelder alle, også mennesker.
/// Etter ADR-005 kan git-hooks omgås med `--no-verify` og uten OS-isolasjon, og gir derfor `myk_regel`.
enum GitFloor {
    static func scan(_ repo: some RepoReader) -> (result: WiringResult, notes: [String]) {
        var result = WiringResult()
        var notes: [String] = []
        switch repo.kind(of: ".git") {
        case .missing:
            return (result, [])
        case .file:
            return (result, [
                "`.git` er en fil (git worktree): worktree er en bekvemmelighet, ikke isolasjon, og git-hooks og core.hooksPath er ukjente fordi konfigurasjonen ligger utenfor repo-roten",
            ])
        case .directory:
            break
        }

        var hooksDir = ".git/hooks"
        var caveat = "; et globalt core.hooksPath ville overstyrt .git/hooks og er ikke sjekket"
        if let path = hooksPath(repo.text(".git/config") ?? "") {
            let segments = path.split(separator: "/")
            guard !path.hasPrefix("/"), !path.hasPrefix("~"), !segments.contains("..") else {
                return (result, ["core.hooksPath peker utenfor repoet (\(path.hasPrefix("~") ? "~/…" : "ekstern sti")); git-gulvet er ikke sjekket"])
            }
            hooksDir = path.hasPrefix("./") ? String(path.dropFirst(2)) : path
            caveat = ""
            while hooksDir.hasSuffix("/") { hooksDir.removeLast() }
        }

        var preCommitWired = false
        let preCommit = "\(hooksDir)/pre-commit"
        if let text = repo.text(preCommit), text.contains("fate") {
            if repo.isExecutable(preCommit) {
                preCommitWired = true
                for layer in [ControlLayer.l3, .l4] {
                    result.evidence.append((layer, Evidence(
                        enforcement: .mykRegel,
                        path: preCommit,
                        detail: "git pre-commit med fate (ved commit, for alle; --no-verify overstyrer og OS-isolasjon kan ikke kontrolleres statisk\(caveat))",
                        coverage: .gitHook(.commit)
                    )))
                }
            } else {
                result.findings.append((.l3, Finding(code: .hookNotExecutable, path: preCommit,
                                                     message: "pre-commit er ikke kjørbar, så git hopper over den (chmod +x)")))
            }
        }

        var preMergePresent = false
        let preMerge = "\(hooksDir)/pre-merge-commit"
        if let text = repo.text(preMerge), text.contains("fate"), text.contains("gate") {
            preMergePresent = true
            if repo.isExecutable(preMerge) {
                for layer in [ControlLayer.l2, .l3, .l4] {
                    result.evidence.append((layer, Evidence(
                        enforcement: .mykRegel,
                        path: preMerge,
                        detail: "git pre-merge-commit med fate gate (sikkerhetsnett ved merge-commits; fate merge dekker --ff-only, --no-verify overstyrer\(caveat))",
                        coverage: .gitHook(.mergeCommit)
                    )))
                }
            } else {
                result.findings.append((.l2, Finding(code: .hookNotExecutable, path: preMerge,
                                                     message: "pre-merge-commit er ikke kjørbar, så git hopper over den (chmod +x)")))
            }
        }

        if preCommitWired && !preMergePresent {
            notes.append("pre-merge-commit mangler i \(hooksDir); bruk `fate merge` for fast-forward og legg inn pre-merge-commit som sikkerhetsnett ved merge-commits")
        }

        return (result, notes)
    }

    /// `hooksPath` under `[core]` i `.git/config`.
    static func hooksPath(_ config: String) -> String? {
        var inCore = false
        for raw in config.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { inCore = line.lowercased() == "[core]"; continue }
            guard inCore, let eq = line.firstIndex(of: "=") else { continue }
            if line[..<eq].trimmingCharacters(in: .whitespaces).lowercased() == "hookspath" {
                return line[line.index(after: eq)...].trimmingCharacters(in: CharacterSet(charactersIn: " \t\""))
            }
        }
        return nil
    }
}
