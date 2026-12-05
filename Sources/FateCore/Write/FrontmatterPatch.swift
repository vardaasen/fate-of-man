/// Kirurgisk endring av `status:` og `approved:` i frontmatter.
///
/// Bare verditokenet på de to toppnivålinjene byttes. Alt annet i filen beholdes byte for byte:
/// nøkkelrekkefølge, kommentarer etter verdien, anførselsstil, CRLF/LF, BOM og brødtekst.
/// Patchen feiler lukket. Resultatet skal uansett valideres på nytt av den som skriver.
public enum FrontmatterPatch {
    public struct Failure: Error, Sendable, Hashable {
        public let message: String
    }

    public static func patch(_ text: String, status: NodeStatus, approved: Bool) throws(Failure) -> String {
        // Del på LF og behold en eventuell CR i hver linje. Swift ser `\r\n` som ett tegn, så
        // splitten skjer på Unicode-skalarer.
        var lines = text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map { String(String.UnicodeScalarView($0)) }
        guard let first = lines.first, isFence(first, allowBOM: true) else {
            throw Failure(message: "filen må starte med ---")
        }
        guard let close = lines.indices.dropFirst().first(where: { isFence(lines[$0], allowBOM: false) }) else {
            throw Failure(message: "frontmatter er ikke avsluttet med ---")
        }

        for (key, value) in [("status", status.rawValue), ("approved", approved ? "true" : "false")] {
            let hits = (1..<close).filter { lines[$0].hasPrefix(key + ":") }
            guard hits.count == 1, let index = hits.first else {
                throw Failure(message: hits.isEmpty ? "mangler `\(key):`" : "`\(key):` står flere ganger")
            }
            lines[index] = try replaceValue(in: lines[index], key: key, with: value)
        }
        return lines.joined(separator: "\n")
    }

    private static func isFence(_ line: String, allowBOM: Bool) -> Bool {
        var s = Substring(line)
        if allowBOM, s.unicodeScalars.first == "\u{FEFF}" { s = Substring(s.unicodeScalars.dropFirst()) }
        if s.unicodeScalars.last == "\r" { s = Substring(s.unicodeScalars.dropLast()) }
        return s == "---"
    }

    /// Bytter verditokenet i `key: verdi   # kommentar\r` og beholder resten.
    private static func replaceValue(in line: String, key: String, with value: String) throws(Failure) -> String {
        let scalars = Array(line.unicodeScalars)
        var end = scalars.count
        if end > 0, scalars[end - 1] == "\r" { end -= 1 }

        var start = key.unicodeScalars.count + 1 // etter `key:`
        guard start < end, scalars[start] == " " else { throw Failure(message: "`\(key):` mangler verdi") }
        while start < end, scalars[start] == " " { start += 1 }
        guard start < end, scalars[start] != "#" else { throw Failure(message: "`\(key):` mangler verdi") }

        var tokenEnd = start
        let quote: Unicode.Scalar? = (scalars[start] == "\"" || scalars[start] == "'") ? scalars[start] : nil
        if let quote {
            tokenEnd = start + 1
            while tokenEnd < end, scalars[tokenEnd] != quote { tokenEnd += 1 }
            guard tokenEnd < end else { throw Failure(message: "`\(key):` har en uavsluttet streng") }
            tokenEnd += 1
        } else {
            while tokenEnd < end, !(scalars[tokenEnd] == "#" && scalars[tokenEnd - 1] == " ") { tokenEnd += 1 }
            while tokenEnd > start, scalars[tokenEnd - 1] == " " { tokenEnd -= 1 }
        }

        // `approved` skal alltid være en ren boolsk literal (YAML 1.2 core), aldri en streng.
        let replacement = key == "approved" || quote == nil ? value : "\(quote!)\(value)\(quote!)"
        var out = String.UnicodeScalarView()
        out.append(contentsOf: scalars[..<start])
        out.append(contentsOf: replacement.unicodeScalars)
        out.append(contentsOf: scalars[tokenEnd...])
        return String(out)
    }
}
