// Harness-nøytral modell for `fate guard`: en adapter oversetter rå hook-JSON til en `GuardRequest`,
// `GuardEngine` gir en `GuardDecision`, og adapteren skriver den i harnessens eget format.

/// Hvilken harness en forespørsel kommer fra. En `struct` (ikke `enum`), så en ny harness kan
/// legges til uten å endre kjernen.
public struct HarnessID: RawRepresentable, Sendable, Hashable, Codable, Comparable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let claudeCode = HarnessID(rawValue: "claude_code")
    public static let agy = HarnessID(rawValue: "agy")
    public static let git = HarnessID(rawValue: "git")

    public static func < (a: HarnessID, b: HarnessID) -> Bool { a.rawValue < b.rawValue }
}

/// Én erstatning i en redigering.
public struct Replacement: Sendable, Hashable {
    public let old: String
    public let new: String
    /// `true`: alle forekomster. `false`: bare den første.
    public let all: Bool

    public init(old: String, new: String, all: Bool) {
        self.old = old
        self.new = new
        self.all = all
    }
}

/// Endringen verktøykallet vil gjøre i filen.
public enum FileOperation: Sendable, Hashable {
    /// Skriver hele filen, eller legger til på slutten når `append` er sann.
    case write(content: String, append: Bool)
    /// Erstatninger som brukes i rekkefølge.
    case edit([Replacement])
    /// Én notebook-celle. Innholdet etter kan ikke beregnes, bare den nye teksten er kjent.
    case notebook(newSource: String)

    /// Teksten som kommer inn i filen (for `no-machine-paths`).
    public var newText: String {
        switch self {
        case .write(let content, _): content
        case .edit(let replacements): replacements.map(\.new).joined(separator: "\n")
        case .notebook(let source): source
        }
    }

    /// Filens innhold etter endringen. `before` er `nil` når filen ikke finnes.
    public func apply(to before: String?) throws(GuardFailure) -> String {
        switch self {
        case .write(let content, let append):
            return append ? (before ?? "") + content : content
        case .edit(let replacements):
            var text = before ?? ""
            for r in replacements {
                guard !r.old.isEmpty else { throw GuardFailure("redigering uten gammel tekst") }
                if r.all {
                    text = text.replacingOccurrences(of: r.old, with: r.new)
                } else if let range = text.range(of: r.old) {
                    text.replaceSubrange(range, with: r.new)
                }
                // Finnes ikke den gamle teksten, feiler verktøyet selv; innholdet er uendret.
            }
            return text
        case .notebook:
            throw GuardFailure("innholdet etter en notebook-endring kan ikke beregnes")
        }
    }
}

/// Hvor filen ligger, etter fysisk normalisering.
public enum GuardTarget: Sendable, Hashable {
    /// I repoet. `root` er den fysiske repo-roten, `rel` stien relativt til den.
    case inside(root: String, rel: String)
    /// Utenfor repoet (scratchpad, Plan Mode, artifacts). Alle regler slipper den gjennom.
    case outside(String)
    /// Kan ikke normaliseres sikkert. Alle regler nekter.
    case unresolvable(String)
}

/// Om forespørselen kommer før eller etter at verktøyet har kjørt.
public enum GuardPhase: String, Sendable, Hashable {
    case preToolUse = "pre"
    case postToolUse = "post"
}

/// En skallkommando som kjøres i eller mot et repo.
public struct ShellCommand: Sendable, Hashable {
    public let command: String
    public let cwd: String?
    /// Fysisk repo-rot.
    public let root: String
    /// Verktøykallets id (f.eks. `tool_use_id`), brukt til å koble `PreToolUse` og `PostToolUse`.
    public let callID: String?

    public init(command: String, cwd: String? = nil, root: String, callID: String? = nil) {
        self.command = command
        self.cwd = cwd
        self.root = root
        self.callID = callID
    }
}

/// Hva verktøykallet gjør: enten en kjent filoperasjon, eller en skallkommando.
public enum GuardAction: Sendable, Hashable {
    case file(target: GuardTarget, operation: FileOperation)
    case shell(ShellCommand)
}

public struct GuardRequest: Sendable, Hashable {
    public let harness: HarnessID
    /// Rått verktøynavn fra harnessen, til meldinger.
    public let tool: String
    public let phase: GuardPhase
    public let action: GuardAction

    public init(harness: HarnessID, tool: String, phase: GuardPhase = .preToolUse, action: GuardAction) {
        self.harness = harness
        self.tool = tool
        self.phase = phase
        self.action = action
    }

    /// Bekvemmelighets-init for filverktøy (beholder eksisterende API for adaptere og git-gulv).
    public init(harness: HarnessID, tool: String, target: GuardTarget, operation: FileOperation) {
        self.harness = harness
        self.tool = tool
        self.phase = .preToolUse
        self.action = .file(target: target, operation: operation)
    }
}

/// Hvem en regel gjelder for.
public enum RuleScope: Sendable, Hashable {
    /// Bare agenter (PreToolUse/PostToolUse-hooks). Aldri i git-gulvet, så mennesket kan committe `approved: true`.
    case agentsOnly
    /// Alle, også mennesker (git-gulvet).
    case everyone
}

public enum GuardRule: String, CaseIterable, Sendable, Hashable, Codable {
    case executableNode = "executable-node"
    case protectApproved = "protect-approved"
    case noMachinePaths = "no-machine-paths"

    public var scope: RuleScope {
        switch self {
        case .executableNode, .protectApproved: .agentsOnly
        case .noMachinePaths: .everyone
        }
    }
}

public enum GuardDecision: Sendable, Hashable {
    case allow
    /// `rule` er `nil` når stien eller øyeblikksbildet ikke kan vurderes sikkert.
    case deny(rule: GuardRule?, reason: String)
}

/// Feil i inndata eller oppslag. Fører alltid til nekt (fail-closed).
public struct GuardFailure: Error, Sendable, Hashable {
    public let message: String
    public init(_ message: String) { self.message = message }
}

/// Det en adapter skriver tilbake til harnessen.
public struct HarnessOutput: Sendable, Hashable {
    public let stdout: String?
    public let stderr: String?
    public let exitCode: Int32

    public init(stdout: String? = nil, stderr: String? = nil, exitCode: Int32) {
        self.stdout = stdout
        self.stderr = stderr
        self.exitCode = exitCode
    }
}
