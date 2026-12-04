/// Streng parser for YAML-frontmatter i plan-noder.
///
/// Støtter bare delmengden skjemaet trenger:
/// - toppnivå `nøkkel: verdi` uten innrykk,
/// - skalarer som er rene, i `"doble"` eller `'enkle'` anførselstegn,
/// - flytlister `[a, "b"]` og blokklister (`nøkkel:` fulgt av `- x`-linjer),
/// - `#`-kommentarer.
///
/// Alt annet (ankre, aliaser, tags, flerlinjeskalarer, flyt-mapper, nøstede lister,
/// dupliserte nøkler, tabulator-innrykk) avvises med en presis melding.
public enum FrontmatterParser {
    public static func parse(_ text: String) throws(FrontmatterError) -> RawFrontmatter {
        var normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        if normalized.hasPrefix("\u{FEFF}") { normalized.removeFirst() }
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        guard lines.first == "---" else {
            throw FrontmatterError(line: 1, message: "filen må starte med en linje som bare inneholder ---")
        }
        guard let close = lines.indices.dropFirst().first(where: { lines[$0] == "---" }) else {
            throw FrontmatterError(line: 1, message: "frontmatter er ikke avsluttet med ---")
        }

        var entries: [FrontmatterEntry] = []
        var seen: Set<String> = []
        var i = 1
        while i < close {
            let line = lines[i]
            let lineNo = i + 1
            i += 1
            if isBlankOrComment(line) { continue }
            if line.first == "\t" || line.first == " " {
                throw FrontmatterError(line: lineNo, message: "uventet innrykk på toppnivå")
            }
            if line.hasPrefix("-") {
                throw FrontmatterError(line: lineNo, message: "listeelement uten nøkkel")
            }
            guard let colon = line.firstIndex(of: ":") else {
                throw FrontmatterError(line: lineNo, message: "forventet `nøkkel: verdi`")
            }
            let key = String(line[..<colon])
            guard isValidKey(key) else {
                throw FrontmatterError(line: lineNo, message: "ugyldig nøkkel `\(key)`")
            }
            let after = line[line.index(after: colon)...]
            guard after.isEmpty || after.first == " " else {
                throw FrontmatterError(line: lineNo, message: "mangler mellomrom etter `\(key):`")
            }
            guard seen.insert(key).inserted else {
                throw FrontmatterError(line: lineNo, message: "duplisert nøkkel `\(key)`")
            }

            let rest = String(after)
            if isBlankOrComment(rest) {
                // Blokkliste eller null.
                var items: [YAMLValue] = []
                while i < close {
                    let itemLine = lines[i]
                    if isBlankOrComment(itemLine) { i += 1; continue }
                    let stripped = itemLine.drop(while: { $0 == " " })
                    if stripped.first == "\t" || itemLine.prefix(while: { $0 == " " || $0 == "\t" }).contains("\t") {
                        throw FrontmatterError(line: i + 1, message: "tabulator i innrykk er ikke tillatt")
                    }
                    guard stripped == "-" || stripped.hasPrefix("- ") else { break }
                    let itemText = String(stripped.dropFirst())
                    let value = try parseInline(itemText, line: i + 1, context: .blockItem)
                    items.append(value)
                    i += 1
                }
                entries.append(FrontmatterEntry(key: key, value: items.isEmpty ? .null : .sequence(items), line: lineNo))
            } else {
                let value = try parseInline(rest, line: lineNo, context: .mappingValue)
                entries.append(FrontmatterEntry(key: key, value: value, line: lineNo))
            }
        }
        return RawFrontmatter(entries: entries)
    }

    // MARK: - Inline-verdier

    private enum Context { case mappingValue, blockItem }

    private static func parseInline(_ text: String, line: Int, context: Context) throws(FrontmatterError) -> YAMLValue {
        var cursor = Cursor(Array(text), line: line)
        cursor.skipSpaces()
        guard let first = cursor.peek else { return .null }

        let value: YAMLValue
        switch first {
        case "\"": value = .string(try cursor.doubleQuoted())
        case "'": value = .string(try cursor.singleQuoted())
        case "[":
            if context == .blockItem {
                throw FrontmatterError(line: line, message: "nøstede lister er ikke støttet")
            }
            value = .sequence(try cursor.flowSequence())
        case "#": return .null
        default:
            try cursor.rejectIndicator(first)
            let plain = cursor.plain(inFlow: false)
            if plain.contains(": ") || plain.hasSuffix(":") {
                throw FrontmatterError(line: line, message: "nøstede mapper er ikke støttet (bruk anførselstegn rundt `: `)")
            }
            value = resolvePlain(plain)
        }
        try cursor.expectEndOfLine()
        return value
    }

    /// YAML 1.2 core schema for rene skalarer, med én innstramming: bare de små literalene
    /// `true` og `false` er boolske («bare disse to literalene», plan-node.md). `True`/`TRUE` blir strenger.
    static func resolvePlain(_ s: String) -> YAMLValue {
        switch s {
        case "", "~", "null", "Null", "NULL": return .null
        case "true": return .bool(true)
        case "false": return .bool(false)
        default: break
        }
        if s.range(of: "^[-+]?[0-9]+$", options: .regularExpression) != nil, let n = Int(s) {
            return .int(n)
        }
        if s.range(of: "^[-+]?(\\.[0-9]+|[0-9]+(\\.[0-9]*)?)([eE][-+]?[0-9]+)?$", options: .regularExpression) != nil,
           let d = Double(s) {
            return .float(d)
        }
        return .string(s)
    }

    private static func isBlankOrComment(_ s: some StringProtocol) -> Bool {
        let t = s.drop(while: { $0 == " " })
        return t.isEmpty || t.first == "#"
    }

    private static func isValidKey(_ key: String) -> Bool {
        key.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil
    }
}

// MARK: - Cursor

private struct Cursor {
    let chars: [Character]
    let line: Int
    var pos = 0

    init(_ chars: [Character], line: Int) {
        self.chars = chars
        self.line = line
    }

    var peek: Character? { pos < chars.count ? chars[pos] : nil }

    mutating func skipSpaces() {
        while let c = peek, c == " " { pos += 1 }
    }

    func error(_ message: String) -> FrontmatterError {
        FrontmatterError(line: line, message: message)
    }

    /// Etter en verdi tillates bare mellomrom og eventuelt en kommentar.
    mutating func expectEndOfLine() throws(FrontmatterError) {
        skipSpaces()
        guard let c = peek else { return }
        // En kommentar må ha mellomrom foran seg (YAML), også når skalaren har spist det.
        if c == "#" && pos > 0 && chars[pos - 1] == " " { return }
        throw error("uventet tekst etter verdien: `\(String(chars[pos...]))`")
    }

    func rejectIndicator(_ c: Character) throws(FrontmatterError) {
        let next: Character? = pos + 1 < chars.count ? chars[pos + 1] : nil
        switch c {
        case "&", "*": throw error("ankre og aliaser er ikke støttet")
        case "!": throw error("tags er ikke støttet")
        case "|", ">": throw error("flerlinjeskalarer er ikke støttet")
        case "{": throw error("flyt-mapper er ikke støttet")
        case "]", "}", ",", "%", "@", "`": throw error("ugyldig start på skalar: `\(c)`")
        case "-", "?", ":":
            if next == nil || next == " " { throw error("ugyldig start på skalar: `\(c)`") }
        default: break
        }
    }

    mutating func doubleQuoted() throws(FrontmatterError) -> String {
        pos += 1
        var out = ""
        while let c = peek {
            pos += 1
            switch c {
            case "\"": return out
            case "\\":
                guard let e = peek else { throw error("uavsluttet escape i streng") }
                pos += 1
                switch e {
                case "\"": out.append("\"")
                case "\\": out.append("\\")
                case "/": out.append("/")
                case "n": out.append("\n")
                case "t": out.append("\t")
                case "r": out.append("\r")
                case "0": out.append("\0")
                case "u":
                    guard pos + 4 <= chars.count,
                          let code = UInt32(String(chars[pos..<pos + 4]), radix: 16),
                          let scalar = Unicode.Scalar(code)
                    else { throw error("ugyldig \\u-escape") }
                    out.unicodeScalars.append(scalar)
                    pos += 4
                default: throw error("ukjent escape `\\\(e)`")
                }
            default: out.append(c)
            }
        }
        throw error("streng i doble anførselstegn er ikke avsluttet")
    }

    mutating func singleQuoted() throws(FrontmatterError) -> String {
        pos += 1
        var out = ""
        while let c = peek {
            pos += 1
            if c == "'" {
                if peek == "'" { out.append("'"); pos += 1; continue }
                return out
            }
            out.append(c)
        }
        throw error("streng i enkle anførselstegn er ikke avsluttet")
    }

    /// Ren skalar. I flyt-kontekst stopper den ved `,` og `]`. Kommentar starter ved ` #`.
    mutating func plain(inFlow: Bool) -> String {
        var out = ""
        while let c = peek {
            if inFlow && (c == "," || c == "]") { break }
            if c == "#" && (out.last == " ") { break }
            out.append(c)
            pos += 1
        }
        while out.last == " " { out.removeLast() }
        return out
    }

    mutating func flowSequence() throws(FrontmatterError) -> [YAMLValue] {
        pos += 1 // [
        var items: [YAMLValue] = []
        skipSpaces()
        if peek == "]" { pos += 1; return items }
        while true {
            skipSpaces()
            guard let c = peek else { throw error("flytliste er ikke avsluttet med ]") }
            switch c {
            case "\"": items.append(.string(try doubleQuoted()))
            case "'": items.append(.string(try singleQuoted()))
            case "[": throw error("nøstede lister er ikke støttet")
            case ",", "]": throw error("tomt element i flytliste")
            default:
                try rejectIndicator(c)
                let p = plain(inFlow: true)
                if p.contains(": ") || p.hasSuffix(":") { throw error("mapper i flytliste er ikke støttet") }
                items.append(FrontmatterParser.resolvePlain(p))
            }
            skipSpaces()
            guard let sep = peek else { throw error("flytliste er ikke avsluttet med ]") }
            pos += 1
            if sep == "]" { return items }
            guard sep == "," else { throw error("forventet `,` eller `]` i flytliste, fant `\(sep)`") }
            skipSpaces()
            if peek == "]" { pos += 1; return items } // avsluttende komma er lov i YAML
        }
    }
}
