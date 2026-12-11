/// Tekst til en celle med fast bredde i terminalen. Bredden regnes i grafemklynger (`Character`).
/// Det holder for teksten flatene viser: norsk tekst og glyfene i ``TerminalGlyphs``, som alle er
/// smale. Brede tegn (CJK, emoji) blir ikke regnet dobbelt.
public enum TextCell {
    public static func width(_ text: String) -> Int { text.count }

    /// Gjør tekst trygg å vise: plan-innhold og feilmeldinger kan ellers styre terminalen (ESC-
    /// sekvenser, BEL), bryte linjer eller snu tekstretningen (bidi-overstyringer). Linjeskift og
    /// andre blanke kontrolltegn blir mellomrom; øvrige kontrolltegn blir `�` (`?` i ASCII-modus).
    /// Hvert tegn erstattes med nøyaktig ett, så bredden er uendret.
    public static func sanitize(_ text: String, ascii: Bool = false) -> String {
        guard text.unicodeScalars.contains(where: isUnsafe) else { return text }
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for character in text {
            let scalars = character.unicodeScalars
            if scalars.contains(where: isBreaking) {
                out.append(" ")
            } else if scalars.contains(where: isUnsafe) {
                out.append(ascii ? "?" : "\u{FFFD}")
            } else {
                out.append(character)
            }
        }
        return out
    }

    /// Linjeskift, tabulator og andre kontrolltegn som betyr et blankt skille.
    static func isBreaking(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x09...0x0D, 0x85, 0x2028, 0x2029: true
        default: false
        }
    }

    /// Kontrolltegn (C0, DEL, C1), linje- og avsnittsseparatorer og eksplisitte bidi-tegn.
    static func isUnsafe(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator: return true
        default: return (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
        }
    }

    /// Kutter til `width` tegn og markerer kuttet med `…` (eller `~` i ASCII-modus).
    public static func truncate(_ text: String, to width: Int, ascii: Bool = false) -> String {
        guard width > 0 else { return "" }
        guard text.count > width else { return text }
        return String(text.prefix(width - 1)) + (ascii ? "~" : "…")
    }
}
