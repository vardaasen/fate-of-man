// Statusoverganger fra `docs/schema/plan-node.md`. Overgangene kan ikke sjekkes fra ett
// øyeblikksbilde, så de håndheves her av den som skriver filen (FOM-05) og testes med enhetstester.

/// Bevis fra plan-grafen for at en node er Eligible. Kan bare lages av FateCore (grafen, snitt 2).
public struct EligibleWitness: Sendable, Hashable {
    public let node: NodeID
    init(node: NodeID) { self.node = node }
}

/// Bevis fra plan-grafen for at en node er Executable. Kan bare lages av FateCore (grafen, snitt 2).
public struct ExecutableWitness: Sendable, Hashable {
    public let node: NodeID
    init(node: NodeID) { self.node = node }
}

/// Hvem som utfører overgangen.
public enum Actor: Sendable, Hashable, CaseIterable {
    case human
    case agent
}

/// Status en tilbakekalling kan ende i. `active` er ikke et alternativ, så I1 holder.
public enum RevokeTarget: Sendable, Hashable, CaseIterable {
    case paused, backlog

    var status: NodeStatus { self == .paused ? .paused : .backlog }
}

public enum Transition: Sendable, Hashable {
    /// `backlog → active`. Krever at noden er Executable.
    case start(ExecutableWitness)
    /// `active → paused`.
    case pause
    /// `paused → active`. Krever at noden er Eligible og godkjent.
    case resume(EligibleWitness)
    /// `active → done`. Mennesket har godtatt leveransen.
    case complete
    /// Menneske-godkjenning: `approved false → true` på `backlog`/`paused`.
    case approve
    /// Tilbakekalling av godkjenning. På `active` må statusen samtidig bli `paused` eller `backlog`;
    /// ellers må målet være nodens nåværende status.
    case revoke(into: RevokeTarget)
}

public enum TransitionError: Error, Sendable, Hashable {
    case doneIsTerminal
    case actorNotAllowed(Actor)
    case invalidSource(NodeStatus)
    case witnessMismatch(expected: NodeID, got: NodeID)
    case notApproved
    case alreadyApproved

    /// Melding til mennesket om hvorfor overgangen ikke er tillatt.
    public var message: String {
        switch self {
        case .doneIsTerminal: "noden er done, og done er en sluttilstand"
        case .actorNotAllowed(.agent): "bare mennesket kan gjøre denne overgangen"
        case .actorNotAllowed(.human): "mennesket kan ikke gjøre denne overgangen"
        case .invalidSource(let status): "overgangen gjelder ikke fra status `\(status.rawValue)`"
        case .witnessMismatch(let expected, let got): "beviset gjelder \(got), ikke \(expected)"
        case .notApproved: "noden er ikke godkjent (approved: false)"
        case .alreadyApproved: "noden er allerede godkjent"
        }
    }
}

extension PlanNode {
    /// Utfører en overgang, eller kaster grunnen til at den ikke er tillatt.
    public func applying(_ transition: Transition, by actor: Actor) throws(TransitionError) -> PlanNode {
        with(state: try state.applying(transition, by: actor, node: id))
    }
}

extension NodeState {
    func applying(_ transition: Transition, by actor: Actor, node: NodeID) throws(TransitionError) -> NodeState {
        if self == .done { throw .doneIsTerminal }

        switch transition {
        case .start(let witness):
            guard case .backlog(let approval) = self else { throw .invalidSource(status) }
            guard witness.node == node else { throw .witnessMismatch(expected: node, got: witness.node) }
            guard approval.isApproved else { throw .notApproved }
            return .active

        case .pause:
            guard actor == .human else { throw .actorNotAllowed(actor) }
            guard self == .active else { throw .invalidSource(status) }
            return .paused(.approved)

        case .resume(let witness):
            guard actor == .human else { throw .actorNotAllowed(actor) }
            guard case .paused(let approval) = self else { throw .invalidSource(status) }
            guard witness.node == node else { throw .witnessMismatch(expected: node, got: witness.node) }
            guard approval.isApproved else { throw .notApproved }
            return .active

        case .complete:
            guard actor == .human else { throw .actorNotAllowed(actor) }
            guard self == .active else { throw .invalidSource(status) }
            return .done

        case .approve:
            guard actor == .human else { throw .actorNotAllowed(actor) }
            switch self {
            case .backlog(.unapproved): return .backlog(.approved)
            case .paused(.unapproved): return .paused(.approved)
            default: throw .alreadyApproved
            }

        case .revoke(let target):
            guard actor == .human else { throw .actorNotAllowed(actor) }
            switch self {
            case .active:
                return target == .paused ? .paused(.unapproved) : .backlog(.unapproved)
            case .backlog(.approved) where target == .backlog:
                return .backlog(.unapproved)
            case .paused(.approved) where target == .paused:
                return .paused(.unapproved)
            case .backlog(.approved), .paused(.approved):
                throw .invalidSource(status) // statusbytte uten aktiv node er ikke en lovlig overgang
            default:
                throw .notApproved
            }
        }
    }
}
