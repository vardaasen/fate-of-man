/// Claude Code-hooks i `.claude/settings.json` og `.claude/settings.local.json`, med samme form som agy,
/// Copilot og git-gulvet: bevis og funn per lag. En hook som mangler eller ikke er kjørbar, er ingen port:
/// Claude Code tolker exit 127/126 som ikke-blokkerende. Som for agy og Copilot er filverktøy-matcherne
/// nok for `hard_port` på raden; skallet dekkes av fate-isolasjon og `fate gate` (ADR-005).
enum ClaudeWiring {
    static func scan(_ repo: some RepoReader) -> WiringResult {
        let (hooks, settingsFindings) = Harness.hooks(repo)
        var result = WiringResult(findings: settingsFindings.map { (.l4, $0) })
        for hook in hooks {
            check(hook, repo: repo, into: &result)
        }
        return result
    }

    /// Funnet for skriptet eller matcheren havner på det første laget hooken dekker; bevisene på alle.
    private static func check(_ hook: WiredHook, repo: some RepoReader, into result: inout WiringResult) {
        if let finding = scriptFinding(hook, repo: repo) {
            result.findings.append((hook.layers[0], finding))
            return
        }
        let coverage = EvidenceCoverage.harness(.claudeCode, .fileTools)
        let missingTools = Harness.requiredPreTools.filter { !AgyWiring.matches(hook.matcher, $0) }
        guard missingTools.isEmpty else {
            let gap = "matcher \"\(hook.matcher)\" dekker ikke \(missingTools.joined(separator: ", "))"
            result.findings.append((hook.layers[0], Finding(
                code: .matcherIncomplete, path: hook.settingsFile, message: "Claude Code-hook \(hook.name): \(gap)"
            )))
            let evidence = Evidence(enforcement: .mykRegel, path: hook.settingsFile,
                                    detail: "PreToolUse-hook \(hook.name) (\(gap))", coverage: coverage)
            result.evidence += hook.layers.map { ($0, evidence) }
            return
        }
        let evidence = Evidence(enforcement: .hardPort, path: hook.settingsFile,
                                detail: "PreToolUse-hook \(hook.name) (matcher \(hook.matcher))", coverage: coverage)
        result.evidence += hook.layers.map { ($0, evidence) }
    }

    /// Et funn når skriptet hooken peker på i repoet, mangler eller ikke er kjørbart.
    private static func scriptFinding(_ hook: WiredHook, repo: some RepoReader) -> Finding? {
        guard let script = hook.scriptPath else { return nil }
        guard repo.kind(of: script) == .file else {
            return Finding(code: .hookMissing, path: script, message: "\(hook.name) er koblet i \(hook.settingsFile), men finnes ikke")
        }
        guard repo.isExecutable(script) else {
            return Finding(code: .hookNotExecutable, path: script, message: "\(hook.name) er ikke kjørbar (chmod +x)")
        }
        return nil
    }
}
