/// Hva en flate med live-innlasting (FateMonitor og `fate tui`) holder på med: om en
/// menneskehandling kan starte, og hvilket innlastingssvar som er det nyeste. Ren verdi uten
/// tråder; flaten eier den på hovedaktøren og starter selv skriving og innlasting.
public struct SurfaceActivity: Sendable, Equatable {
    /// En handling går gjennom `writing` og `reloadingAfterWrite` før neste kan starte. Bare et
    /// svar fra innlastingen etter skrivingen, eller en nyere, avslutter den; en innlasting som
    /// startet før eller under skrivingen, kan ha lest fila før den ble skrevet.
    public enum Phase: Sendable, Equatable {
        case idle
        case writing
        case reloadingAfterWrite(generation: Int)
    }

    public private(set) var generation = 0
    public private(set) var phase: Phase = .idle

    public init() {}

    /// Sann mens en handling ikke kan starte.
    public var isBusy: Bool { phase != .idle }

    /// Starter en skriving. Usann når en handling allerede pågår; da skal ingenting skrives.
    public mutating func beginWrite() -> Bool {
        guard phase == .idle else { return false }
        phase = .writing
        return true
    }

    /// Starter en innlasting og gir generasjonen svaret må ha for å bli brukt.
    public mutating func beginReload() -> Int {
        generation += 1
        return generation
    }

    /// Skrivingen er ferdig (lyktes eller ikke). Starter innlastingen etter skrivingen og gir
    /// generasjonen dens.
    public mutating func finishWrite() -> Int {
        let current = beginReload()
        if phase == .writing {
            phase = .reloadingAfterWrite(generation: current)
        }
        return current
    }

    /// Et svar fra innlastingen `generation` er klart. Sann når det er det nyeste og skal vises.
    /// Handlingen avsluttes bare når svaret kommer fra innlastingen etter skrivingen eller senere.
    public mutating func reloadFinished(generation: Int) -> Bool {
        guard generation == self.generation else { return false }
        if case .reloadingAfterWrite(let afterWrite) = phase, generation >= afterWrite {
            phase = .idle
        }
        return true
    }
}
