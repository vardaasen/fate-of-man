import Darwin
import FateCore

/// Terminalen i raw mode på alternativ skjerm. Den opprinnelige tilstanden lagres én gang og
/// gjenopprettes ved `q`, ved signaler og ved `exit` (via `atexit`), så skallet aldri blir
/// liggende i raw mode.
enum Terminal {
    /// Satt mens TUI-en eier terminalen. Leses fra `atexit`, som ikke har noen aktør.
    nonisolated(unsafe) private static var saved: termios?
    nonisolated(unsafe) private static var atexitRegistered = false

    static var isInteractive: Bool { isatty(STDIN_FILENO) == 1 && isatty(STDOUT_FILENO) == 1 }

    /// Raw mode, alternativ skjerm og skjult markør.
    static func enter() {
        var original = termios()
        guard tcgetattr(STDIN_FILENO, &original) == 0 else { return }
        if saved == nil { saved = original }
        if !atexitRegistered {
            atexitRegistered = true
            atexit { Terminal.restore() }
        }
        var raw = original
        cfmakeraw(&raw)
        tcsetattr(STDIN_FILENO, TCSAFLUSH, &raw)
        write("\u{1B}[?1049h\u{1B}[?25l\u{1B}[H\u{1B}[2J")
    }

    /// Viser markøren, forlater alternativ skjerm og setter tilbake termios. Trygg å kalle flere ganger.
    static func restore() {
        guard var original = saved else { return }
        write("\u{1B}[0m\u{1B}[?25h\u{1B}[?1049l")
        tcsetattr(STDIN_FILENO, TCSAFLUSH, &original)
        saved = nil
    }

    static func size() -> (width: Int, height: Int) {
        var ws = winsize()
        guard ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0, ws.ws_col > 0, ws.ws_row > 0 else { return (80, 24) }
        return (Int(ws.ws_col), Int(ws.ws_row))
    }

    /// Tegner hele bildet i ett `write` (se ``TerminalFrame`` om VT100-kantene).
    static func draw(_ lines: [TerminalLine]) {
        write(TerminalFrame.encode(lines))
    }

    static func write(_ text: String) {
        var bytes = Array(text.utf8)
        var offset = 0
        while offset < bytes.count {
            let n = bytes.withUnsafeMutableBytes { Darwin.write(STDOUT_FILENO, $0.baseAddress! + offset, $0.count - offset) }
            if n < 0 {
                if errno == EINTR { continue }
                return
            }
            offset += n
        }
    }
}
