/// Om mennesket har godkjent noden (menneske-godkjenning).
public enum ApprovalState: Sendable, Hashable, CaseIterable {
    case approved, unapproved

    public init(_ approved: Bool) { self = approved ? .approved : .unapproved }
    public var isApproved: Bool { self == .approved }
}

/// Typestate for en node. I1 (`status ∈ {active, done} ⇒ approved`) kan ikke uttrykkes feil:
/// `active` og `done` bærer ingen godkjenningsverdi, fordi de alltid er godkjent.
public enum NodeState: Sendable, Hashable {
    case backlog(ApprovalState)
    case paused(ApprovalState)
    case active
    case done

    /// Lager en tilstand fra feltene i filen. `nil` betyr brudd på I1.
    public init?(status: NodeStatus, approved: Bool) {
        switch (status, approved) {
        case (.backlog, _): self = .backlog(ApprovalState(approved))
        case (.paused, _): self = .paused(ApprovalState(approved))
        case (.active, true): self = .active
        case (.done, true): self = .done
        case (.active, false), (.done, false): return nil
        }
    }

    public var status: NodeStatus {
        switch self {
        case .backlog: .backlog
        case .paused: .paused
        case .active: .active
        case .done: .done
        }
    }

    public var approval: ApprovalState {
        switch self {
        case .backlog(let a), .paused(let a): a
        case .active, .done: .approved
        }
    }

    public var approved: Bool { approval.isApproved }

    /// Alle tilstander som kan representeres (brukes av tester).
    public static let allCases: [NodeState] = [
        .backlog(.approved), .backlog(.unapproved),
        .paused(.approved), .paused(.unapproved),
        .active, .done,
    ]
}

/// En validert plan-node.
public struct PlanNode: Sendable, Hashable {
    public let id: NodeID
    public let title: NonEmptyString
    public let level: PlanLevel
    public let state: NodeState
    public let dependsOn: Dependencies
    public let tools: ToolSet

    public init(id: NodeID, title: NonEmptyString, level: PlanLevel, state: NodeState,
                dependsOn: Dependencies, tools: ToolSet) {
        self.id = id
        self.title = title
        self.level = level
        self.state = state
        self.dependsOn = dependsOn
        self.tools = tools
    }

    func with(state: NodeState) -> PlanNode {
        PlanNode(id: id, title: title, level: level, state: state, dependsOn: dependsOn, tools: tools)
    }
}
