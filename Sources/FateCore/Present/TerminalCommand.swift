import Foundation

/// Det en tast betyr i `fate tui`. Holdt rent, så tastaturkartet kan testes uten terminal.
public enum TerminalCommand: Sendable, Hashable {
    case quit
    /// `j`/`k` og piltastene: flytt valget, eller rull i Helse.
    case move(Int)
    case view(TerminalView)
    /// Menneskehandling på valgt node via ``PlanWriter``.
    case act(HumanAction)
    /// Åpne valgt nodefil i editoren.
    case edit

    /// Tastene for menneskehandlingene. `revoke` har bevisst ingen tast, og `complete` finnes
    /// ikke som handling (ADR-003).
    public static let actionKeys: [(key: Character, action: HumanAction)] = [
        ("a", .approve), ("p", .pause), ("r", .resume),
    ]

    public static func command(for key: TerminalKey) -> TerminalCommand? {
        switch key {
        case .interrupt, .char("q"): return .quit
        case .down, .char("j"): return .move(1)
        case .up, .char("k"): return .move(-1)
        case .char("e"): return .edit
        case .char(let c):
            if let n = c.wholeNumberValue, let view = TerminalView(rawValue: n) { return .view(view) }
            return actionKeys.first { $0.key == c }.map { .act($0.action) }
        }
    }
}

/// Editoren `e` åpner: `VISUAL`, så `EDITOR`, så `vi`. En variabel som mangler eller bare er
/// blanke tegn, hoppes over. Verdien kan ha argumenter (`code -w`), så den kjøres via `sh -c`.
public enum EditorChoice {
    public static func resolve(_ environment: [String: String]) -> String {
        for name in ["VISUAL", "EDITOR"] {
            if let value = environment[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                return value
            }
        }
        return "vi"
    }

    /// `sh -c`-argumentene. Filstien sendes som `$1` og blir aldri tolket av skallet.
    public static func shellArguments(editor: String, file: String) -> [String] {
        ["/bin/sh", "-c", "\(editor) \"$1\"", "sh", file]
    }
}
