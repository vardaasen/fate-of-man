import Foundation

/// Oversetter mellom én harness sitt hook-format og den harness-nøytrale kjernen.
/// En adapter har ingen regellogikk: den tolker inndata og skriver svaret.
public protocol HarnessAdapter: Sendable {
    var id: HarnessID { get }
    /// Navnet i `fate guard --harness <navn>`.
    var cliName: String { get }
    /// Rå hook-JSON → `GuardRequest`. `repoOverride` (`--repo`) går foran harnessens egne hint.
    func request(stdin: Data, environment: [String: String], repoOverride: String?) throws(GuardFailure) -> GuardRequest
    /// Avgjørelsen i harnessens format.
    func render(_ decision: GuardDecision) -> HarnessOutput
    /// Nekt i harnessens format når inndata eller oppslag feiler (fail-closed).
    func renderFailure(_ message: String) -> HarnessOutput
}

/// Kjente adaptere. En ny harness (for eksempel GitHub Copilot) legges til her, uten endring i
/// `GuardRequest`, reglene eller `GuardEngine`.
public enum HarnessRegistry {
    public static let all: [any HarnessAdapter] = [ClaudeCodeAdapter(), AgyAdapter()]

    public static func adapter(named name: String) -> (any HarnessAdapter)? {
        all.first { $0.cliName == name }
    }
}

public enum Guard {
    /// Hele løpet for én hook: inndata → forespørsel → avgjørelse → harness-format.
    /// Enhver feil blir nekt i harnessens format.
    public static func run(_ adapter: some HarnessAdapter, stdin: Data, environment: [String: String],
                           repoOverride: String? = nil, reader: some RepoReader = FileSystemReader()) -> HarnessOutput {
        do throws(GuardFailure) {
            let request = try adapter.request(stdin: stdin, environment: environment, repoOverride: repoOverride)
            return adapter.render(GuardEngine.evaluate(request, reader: reader))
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
