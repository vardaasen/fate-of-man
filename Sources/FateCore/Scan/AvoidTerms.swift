import Foundation

/// _Avoid_-termer fra `docs/begreper.md`, funnet maskinelt i `docs/` (unntatt `docs/research/`) og `plan/`.
///
/// - Termene er `«…»` i første kolonne av tabellen under overskriften med «Avoid»/«Unngå».
/// - En rad sjekkes leksikalsk bare når kvalifikatoren er tom eller «alene». Rader med
///   kontekstkvalifikator («om plan-enheter» og lignende) kan ikke avgjøres uten å forstå teksten,
///   og rapporteres som `unchecked` i stedet for å gi støy.
/// - Bindestrek hører til ordet: `kontroll-lag` og `5-lags` treffer ikke `lag`.
/// - Kodeblokker, inline-kode, lenkemål, URL-er, HTML-kommentarer og `«…»`-sitater (omtale, ikke
///   bruk) hoppes over, og det samme gjør selve _Avoid_-tabellen.
enum AvoidTerms {
    struct Rule: Sendable, Hashable {
        let term: String
        let tokens: [String]
        let useInstead: String
    }

    struct Table: Sendable, Hashable {
        let rules: [Rule]
        let unchecked: [String]
        /// Linjenumrene (0-basert) til tabellen i begreper.md.
        let lines: Set<Int>
    }

    static let begreperPath = "docs/begreper.md"
    static let excludedPrefixes = ["docs/research/"]

    static func parseTable(_ text: String) -> Table? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard let heading = lines.firstIndex(where: {
            $0.hasPrefix("#") && ($0.localizedCaseInsensitiveContains("avoid") || $0.localizedCaseInsensitiveContains("unngå"))
        }) else { return nil }
        guard let start = lines.indices.dropFirst(heading + 1).first(where: { lines[$0].hasPrefix("|") }) else { return nil }
        let end = lines.indices.dropFirst(start).first(where: { !lines[$0].hasPrefix("|") }) ?? lines.count

        var rules: [Rule] = []
        var unchecked: [String] = []
        guard start + 2 <= end else { return nil } // halvferdig tabell (bare overskriftsrad) i et fremmed repo
        for i in (start + 2)..<end { // hopp over overskrifts- og skillerad
            let cells = lines[i].split(separator: "|", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard cells.count >= 3 else { continue }
            let first = cells[1]
            let useInstead = plainText(cells[2])
            let terms = quoted(first)
            let qualifier = first.replacingOccurrences(of: "«[^»]*»", with: "", options: .regularExpression)
                .replacingOccurrences(of: ",", with: "")
                .trimmingCharacters(in: .whitespaces)
            let lexical = qualifier.isEmpty || qualifier.lowercased() == "alene"
            for term in terms {
                if lexical {
                    rules.append(Rule(term: term, tokens: tokens(term), useInstead: useInstead))
                } else {
                    unchecked.append(term)
                }
            }
        }
        return Table(rules: rules, unchecked: unchecked, lines: Set(heading..<end))
    }

    static func scan(_ repo: some RepoReader, table: Table) -> [AvoidHit] {
        let files = (repo.walk("docs") + repo.walk("plan")).filter { path in
            path.hasSuffix(".md") && !excludedPrefixes.contains { path.hasPrefix($0) }
        }
        var hits: [AvoidHit] = []
        for file in files {
            guard let text = repo.text(file) else { continue }
            let skip = file == begreperPath ? table.lines : []
            hits += scan(text: text, file: file, rules: table.rules, skipLines: skip)
        }
        return hits
    }

    static func scan(text: String, file: String, rules: [Rule], skipLines: Set<Int> = []) -> [AvoidHit] {
        var hits: [AvoidHit] = []
        var inFence = false
        for (i, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") { inFence.toggle(); continue }
            if inFence || skipLines.contains(i) { continue }
            let words = tokens(stripIgnored(String(line)))
            for rule in rules where contains(words, rule.tokens) {
                hits.append(AvoidHit(file: file, line: i + 1, term: rule.term, useInstead: rule.useInstead))
            }
        }
        return hits
    }

    /// Fjerner det som ikke er løpende tekst.
    static func stripIgnored(_ line: String) -> String {
        var s = line
        for pattern in ["<!--.*?-->", "`[^`]*`", "\\]\\([^)]*\\)", "https?://\\S+", "«[^»]*»"] {
            s = s.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        return s
    }

    /// Ord med bokstaver, sifre, `-` og `_`, i små bokstaver.
    static func tokens(_ s: String) -> [String] {
        s.lowercased()
            .split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
            .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: "-_")) }
            .filter { !$0.isEmpty }
    }

    static func contains(_ words: [String], _ needle: [String]) -> Bool {
        guard !needle.isEmpty, words.count >= needle.count else { return false }
        return (0...(words.count - needle.count)).contains { Array(words[$0..<($0 + needle.count)]) == needle }
    }

    static func quoted(_ s: String) -> [String] {
        var out: [String] = []
        var rest = Substring(s)
        while let open = rest.firstIndex(of: "«"), let close = rest[open...].firstIndex(of: "»") {
            out.append(String(rest[rest.index(after: open)..<close]))
            rest = rest[rest.index(after: close)...]
        }
        return out
    }

    static func plainText(_ s: String) -> String {
        s.replacingOccurrences(of: "\\[([^\\]]*)\\]\\([^)]*\\)", with: "$1", options: .regularExpression)
            .replacingOccurrences(of: "`", with: "")
    }
}
