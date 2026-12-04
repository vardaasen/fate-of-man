import Testing
@testable import FateCore

/// Hele matrisen tilstand × overgang × aktør mot tabellen «Statusoverganger» i `plan-node.md`.
@Suite("Typestate: statusoverganger")
struct TransitionTests {
    static let id = NodeID("T-1")!
    static let other = NodeID("T-2")!

    enum Kind: CaseIterable, CustomStringConvertible {
        case start, startWrongWitness, pause, resume, resumeWrongWitness, complete, approve, revokeToPaused, revokeToBacklog

        var transition: Transition {
            switch self {
            case .start: .start(ExecutableWitness(node: TransitionTests.id))
            case .startWrongWitness: .start(ExecutableWitness(node: TransitionTests.other))
            case .pause: .pause
            case .resume: .resume(EligibleWitness(node: TransitionTests.id))
            case .resumeWrongWitness: .resume(EligibleWitness(node: TransitionTests.other))
            case .complete: .complete
            case .approve: .approve
            case .revokeToPaused: .revoke(into: .paused)
            case .revokeToBacklog: .revoke(into: .backlog)
            }
        }

        var description: String { "\(transition)" }
    }

    struct Key: Hashable { let from: NodeState; let kind: Kind; let actor: Actor }

    /// Forventningstabellen, skrevet rett fra plan-node.md. Alt som ikke står her, skal avvises.
    static let allowed: [Key: NodeState] = {
        var t: [Key: NodeState] = [:]
        // backlog → active: noden er Executable (agent; vi stenger ikke mennesket ute).
        for a in Actor.allCases { t[Key(from: .backlog(.approved), kind: .start, actor: a)] = .active }
        // active → paused: menneske.
        t[Key(from: .active, kind: .pause, actor: .human)] = .paused(.approved)
        // paused → active: Eligible og approved, menneske.
        t[Key(from: .paused(.approved), kind: .resume, actor: .human)] = .active
        // active → done: menneske, eller agent på menneskets uttrykkelige beskjed.
        t[Key(from: .active, kind: .complete, actor: .human)] = .done
        t[Key(from: .active, kind: .complete, actor: .agentOnHumanInstruction)] = .done
        // approved false → true: bare mennesket.
        t[Key(from: .backlog(.unapproved), kind: .approve, actor: .human)] = .backlog(.approved)
        t[Key(from: .paused(.unapproved), kind: .approve, actor: .human)] = .paused(.approved)
        // Tilbakekalling: bare mennesket. På active må statusen bli paused eller backlog.
        t[Key(from: .active, kind: .revokeToPaused, actor: .human)] = .paused(.unapproved)
        t[Key(from: .active, kind: .revokeToBacklog, actor: .human)] = .backlog(.unapproved)
        t[Key(from: .paused(.approved), kind: .revokeToPaused, actor: .human)] = .paused(.unapproved)
        t[Key(from: .backlog(.approved), kind: .revokeToBacklog, actor: .human)] = .backlog(.unapproved)
        return t
    }()

    func node(_ state: NodeState) -> PlanNode {
        PlanNode(id: Self.id, title: NonEmptyString("T")!, level: .tactical, state: state,
                 dependsOn: .none, tools: ToolSet([.read])!)
    }

    @Test func helMatrise() {
        var checked = 0
        for from in NodeState.allCases {
            for kind in Kind.allCases {
                for actor in Actor.allCases {
                    checked += 1
                    let result = Result { () throws(TransitionError) -> NodeState in
                        try node(from).applying(kind.transition, by: actor).state
                    }
                    let label = "\(from) –\(kind)→ av \(actor)"
                    if let expected = Self.allowed[Key(from: from, kind: kind, actor: actor)] {
                        #expect(result == .success(expected), "\(label)")
                    } else {
                        #expect(throws: TransitionError.self, "\(label) skulle vært avvist") { try result.get() }
                    }
                }
            }
        }
        #expect(checked == NodeState.allCases.count * Kind.allCases.count * Actor.allCases.count)
        #expect(checked == 6 * 9 * 3)
    }

    @Test func doneErTerminal() {
        for kind in Kind.allCases {
            for actor in Actor.allCases {
                #expect(throws: TransitionError.doneIsTerminal) {
                    try node(.done).applying(kind.transition, by: actor)
                }
            }
        }
    }

    @Test func presiseFeil() {
        #expect(throws: TransitionError.notApproved) {
            try node(.backlog(.unapproved)).applying(Kind.start.transition, by: .agent)
        }
        #expect(throws: TransitionError.witnessMismatch(expected: Self.id, got: Self.other)) {
            try node(.backlog(.approved)).applying(Kind.startWrongWitness.transition, by: .agent)
        }
        #expect(throws: TransitionError.actorNotAllowed(.agent)) {
            try node(.active).applying(.complete, by: .agent)
        }
        #expect(throws: TransitionError.actorNotAllowed(.agent)) {
            try node(.backlog(.unapproved)).applying(.approve, by: .agent)
        }
        #expect(throws: TransitionError.invalidSource(.paused)) {
            try node(.paused(.approved)).applying(.revoke(into: .backlog), by: .human)
        }
    }
}
