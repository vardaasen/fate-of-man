import Foundation

/// Oversetter mellom én harness sitt hook-format og den harness-nøytrale kjernen.
/// En adapter har ingen regellogikk: den tolker inndata og skriver svaret.
public protocol HarnessAdapter: Sendable {
    var id: HarnessID { get }
    /// Navnet i `fate guard --harness <navn>`.
    var cliName: String { get }
    /// Rå hook-JSON → `GuardRequest`. `repoOverride` (`--repo`) går foran harnessens egne hint.
    func request(stdin: Data, environment: [String: String], repoOverride: String?) throws(GuardFailure) -> GuardRequest
    /// Alle filendringene i ett verktøykall. Standard er én (`request`). Copilot sitt `apply_patch` kan
    /// endre flere filer i ett kall (funn i FOM-09), og da må alle tillates.
    func requests(stdin: Data, environment: [String: String], repoOverride: String?) throws(GuardFailure) -> [GuardRequest]
    /// Avgjørelsen i harnessens format.
    func render(_ decision: GuardDecision) -> HarnessOutput
    /// Nekt i harnessens format når inndata eller oppslag feiler (fail-closed).
    func renderFailure(_ message: String) -> HarnessOutput
}

extension HarnessAdapter {
    public func requests(stdin: Data, environment: [String: String], repoOverride: String?) throws(GuardFailure) -> [GuardRequest] {
        [try request(stdin: stdin, environment: environment, repoOverride: repoOverride)]
    }
}

/// Kjente adaptere. En ny harness (for eksempel GitHub Copilot) legges til her, uten endring i
/// `GuardRequest`, reglene eller `GuardEngine`.
public enum HarnessRegistry {
    public static let all: [any HarnessAdapter] = [ClaudeCodeAdapter(), AgyAdapter(), CopilotAdapter()]

    public static func adapter(named name: String) -> (any HarnessAdapter)? {
        all.first { $0.cliName == name }
    }
}

public enum Guard {
    /// Hele løpet for én hook: inndata → forespørsler → avgjørelse → harness-format.
    /// Første nekt vinner, og alle forespørslene må tillates. Enhver feil blir nekt i harnessens format.
    public static func run(_ adapter: some HarnessAdapter, stdin: Data, environment: [String: String],
                           repoOverride: String? = nil, reader: some RepoReader = FileSystemReader()) -> HarnessOutput {
        do throws(GuardFailure) {
            let requests = try adapter.requests(stdin: stdin, environment: environment, repoOverride: repoOverride)
            guard !requests.isEmpty else { throw GuardFailure("verktøykallet endrer ingen filer") }
            for request in requests {
                switch request.action {
                case .file:
                    let decision = GuardEngine.evaluate(request, reader: reader)
                    if case .deny = decision { return adapter.render(decision) }
                case .shell(let shell):
                    switch request.phase {
                    case .preToolUse:
                        let decision = GuardEngine.evaluate(request, reader: reader)
                        if case .deny = decision { return adapter.render(decision) }
                        try ShellAudit.capture(root: shell.root, callID: shell.callID, reader: reader)
                    case .postToolUse:
                        let result = ShellAudit.verify(root: shell.root, callID: shell.callID)
                        if case .deny = result.decision { return adapter.render(result.decision) }
                    }
                }
            }
            return adapter.render(.allow)
        } catch {
            return adapter.renderFailure(error.message)
        }
    }
}

/// Felles hjelpere for adaptere som leser JSON.
enum HookJSON {
    static func object(_ data: Data) throws(GuardFailure) -> [String: Any] {
        guard let any = try? JSONSerialization.jsonObject(with: data), let object = any as? [String: Any] else {
            throw GuardFailure("ugyldig JSON på stdin")
        }
        return object
    }

    static func string(_ object: [String: Any], _ key: String) -> String? {
        object[key] as? String
    }

    static func requiredString(_ object: [String: Any], _ key: String, tool: String) throws(GuardFailure) -> String {
        guard let s = object[key] as? String else { throw GuardFailure("\(tool) mangler \(key)") }
        return s
    }

    static func bool(_ object: [String: Any], _ key: String) -> Bool {
        (object[key] as? Bool) ?? false
    }

    /// Repo-rot og mål fra en rå sti. `rootHint` er katalogen roten letes etter fra.
    static func target(rawPath: String, cwd: String?, rootHint: String) throws(GuardFailure) -> GuardTarget {
        let root = try PathResolution.repoRoot(from: rootHint)
        return PathResolution.target(rawPath: rawPath, cwd: cwd ?? rootHint, root: root)
    }
}
