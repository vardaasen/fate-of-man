// Norske visningsnavn som deles av flatene (FateMonitor og `fate tui`).

extension HumanAction {
    public var label: String {
        switch self {
        case .approve: "Godkjenn"
        case .pause: "Pause"
        case .resume: "Gjenoppta"
        case .revoke: "Tilbakekall"
        }
    }
}

extension ControlLayer {
    public var name: String {
        switch self {
        case .l1: "Intensjon"
        case .l2: "Godkjenning"
        case .l3: "Plan & front"
        case .l4: "Runtime-port"
        case .l5: "Verifikasjon"
        }
    }
}

extension Enforcement {
    public var label: String {
        switch self {
        case .hardPort: "Hard port"
        case .mykRegel: "Myk regel"
        case .mangler: "Mangler"
        }
    }

    /// Til smale flater (under ~28 kolonner i `fate tui`).
    public var shortLabel: String {
        switch self {
        case .hardPort: "Hard"
        case .mykRegel: "Myk"
        case .mangler: "Mangler"
        }
    }
}

extension HarnessID {
    public var displayName: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .agy: "agy"
        case .copilot: "Copilot"
        case .git: "Git-gulv"
        default: rawValue
        }
    }
}

extension PlanWriteError {
    /// Melding til mennesket når en handling ikke ble skrevet.
    public var userMessage: String {
        switch self {
        case .read(let e): "Kunne ikke lese \(e.path): \(e.message)"
        case .planInvalid(let d): "Planen har \(d.count) regelbrudd, så ingenting ble skrevet. Kjør `fate check`."
        case .nodeMissing(let id): "\(id) finnes ikke lenger i planen."
        case .stale: "Filen er endret på disk siden visningen ble lastet. Lastet på nytt – prøv igjen."
        case .notEligible(let id): "\(id) er ikke Eligible, så den kan ikke gjenopptas."
        case .transition(let e): "Overgangen er ikke tillatt: \(e.message)"
        case .patch(let m): "Frontmatter kunne ikke endres trygt: \(m)"
        case .graph(let d): "Endringen ville brutt grafreglene: \(d.map(\.message).joined(separator: "; "))"
        case .write(let e): "Skrivingen feilet (\(e.path)): \(e.message)"
        }
    }
}
