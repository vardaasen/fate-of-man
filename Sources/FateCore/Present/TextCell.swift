/// Tekst til en celle med fast bredde i terminalen. Bredden regnes i grafemklynger (`Character`).
/// Det holder for teksten flatene viser: norsk tekst og glyfene i ``TerminalGlyphs``, som alle er
/// smale. Brede tegn (CJK, emoji) blir ikke regnet dobbelt.
public enum TextCell {
    public static func width(_ text: String) -> Int { text.count }

    /// Kutter til `width` tegn og markerer kuttet med `…` (eller `~` i ASCII-modus).
    public static func truncate(_ text: String, to width: Int, ascii: Bool = false) -> String {
        guard width > 0 else { return "" }
        guard text.count > width else { return text }
        return String(text.prefix(width - 1)) + (ascii ? "~" : "…")
    }
}
