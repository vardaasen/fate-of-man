/// Ett-klikks menneskehandlinger i FateMonitor. Hver handling blir en ``Transition`` som utføres
/// med `Actor.human`. Witnesses hentes fra den validerte grafen.
public enum HumanAction: String, CaseIterable, Sendable, Hashable, Codable {
    /// `approved: false → true` på `backlog`/`paused`.
    case approve
    /// `active → paused`.
    case pause
    /// `paused → active`. Krever at noden er Eligible og godkjent.
    case resume
    /// Tilbakekalling av godkjenning. På `active` blir noden `paused`, så den blir stående synlig.
    case revoke
}

extension PlanGraph {
    /// Overgangen handlingen betyr for noden, eller `nil` når grafen ikke kan gi et nødvendig bevis
    /// (eller noden ikke finnes).
    public func transition(for action: HumanAction, on id: NodeID) -> Transition? {
        guard let node = node(id) else { return nil }
        switch action {
        case .approve: return .approve
        case .pause: return .pause
        case .resume: return eligibleWitness(for: id).map(Transition.resume)
        case .revoke:
            switch node.state {
            case .active, .paused: return .revoke(into: .paused)
            case .backlog, .done: return .revoke(into: .backlog)
            }
        }
    }

    /// Handlingene mennesket lovlig kan utføre på noden nå, i fast rekkefølge.
    public func availableActions(for id: NodeID) -> [HumanAction] {
        guard let node = node(id) else { return [] }
        return HumanAction.allCases.filter { action in
            guard let transition = transition(for: action, on: id) else { return false }
            return (try? node.applying(transition, by: .human)) != nil
        }
    }
}
