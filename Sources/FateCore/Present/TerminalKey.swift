/// En tast fra terminalen i raw mode.
public enum TerminalKey: Sendable, Hashable {
    case up, down
    case char(Character)
    /// Ctrl-C. I raw mode kommer den som byte 0x03, ikke som SIGINT.
    case interrupt

    /// Tolker bytene fra én `read(2)`. Ukjente escape-sekvenser og kontrolltegn forkastes.
    public static func decode(_ bytes: [UInt8]) -> [TerminalKey] {
        var keys: [TerminalKey] = []
        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            if b == 0x1B {
                // CSI (`ESC [`) og SS3 (`ESC O`) brukes begge for piltaster.
                // Parametere (som `1;5`) hoppes over frem til avslutningsbyten i 0x40–0x7E.
                if i + 1 < bytes.count, bytes[i + 1] == 0x5B || bytes[i + 1] == 0x4F {
                    var j = i + 2
                    while j < bytes.count, !(0x40...0x7E).contains(bytes[j]) { j += 1 }
                    if j < bytes.count {
                        if bytes[j] == 0x41 { keys.append(.up) }
                        if bytes[j] == 0x42 { keys.append(.down) }
                    }
                    i = j + 1
                } else {
                    i += 1
                }
                continue
            }
            if b == 0x03 {
                keys.append(.interrupt)
            } else if b >= 0x20, b < 0x7F {
                keys.append(.char(Character(Unicode.Scalar(b))))
            }
            i += 1
        }
        return keys
    }
}
