/// Hva en flate med live-innlasting (FateMonitor og `fate tui`) holder på med: om en
/// menneskehandling kan starte, og hvilket innlastingssvar som er det nyeste. Ren verdi uten
/// tråder; flaten eier den på hovedaktøren og starter selv skriving og innlasting.
public struct SurfaceActivity: Sendable, Equatable {
    public private(set) var generation = 0
    private var busy = false

    public init() {}

    /// Sann mens en handling ikke kan starte.
    public var isBusy: Bool { busy }

    /// Starter en skriving. Usann når en handling allerede pågår; da skal ingenting skrives.
    public mutating func beginWrite() -> Bool {
        guard !busy else { return false }
        busy = true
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
        beginReload()
    }

    /// Et svar fra innlastingen `generation` er klart. Sann når det er det nyeste og skal vises.
    public mutating func reloadFinished(generation: Int) -> Bool {
        guard generation == self.generation else { return false }
        busy = false
        return true
    }
}
