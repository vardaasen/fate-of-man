import Foundation

/// Kontraktsdrift: pekerfilene (`CLAUDE.md`, `.github/copilot-instructions.md`) skal bare peke til
/// `AGENTS.md` og ikke ha eget regelinnhold (AGENTS.md §3, begreper.md «Pekerfil»).
enum ContractDriftCheck {
    static let pointerFiles = ["CLAUDE.md", ".github/copilot-instructions.md"]
    /// Tittel, én pekersetning og litt slingringsmonn.
    static let maxNonBlankLines = 5
    /// Kortere linjer gir for mange tilfeldige treff i duplikatsjekken.
    static let minDuplicateLength = 30

    static func check(_ repo: some RepoReader) -> [ContractDrift] {
        guard let agents = repo.text("AGENTS.md") else {
            return [ContractDrift(file: "AGENTS.md", kind: .agentsMissing, detail: "AGENTS.md mangler, så pekerfilene har ingen kontrakt å peke til")]
        }
        let agentLines = Set(agents.split(separator: "\n").map(normalize).filter { $0.count >= minDuplicateLength })

        var drift: [ContractDrift] = []
        for file in pointerFiles {
            guard let text = repo.text(file) else {
                drift.append(ContractDrift(file: file, kind: .missingPointer, detail: "pekerfilen mangler"))
                continue
            }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            let nonBlank = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }

            if !pointsToAgents(text) {
                drift.append(ContractDrift(file: file, kind: .missingAgentsLink, detail: "ingen lenke eller @-import til AGENTS.md"))
            }
            let sections = lines.filter { $0.range(of: "^#{2,6} ", options: .regularExpression) != nil }
            if !sections.isEmpty {
                drift.append(ContractDrift(file: file, kind: .hasSections,
                                           detail: "\(sections.count) underoverskrift(er), for eksempel «\(sections[0].trimmingCharacters(in: .whitespaces))»"))
            }
            let lists = lines.filter { $0.range(of: "^\\s*([-*+]|[0-9]+\\.)\\s", options: .regularExpression) != nil }
            if !lists.isEmpty {
                drift.append(ContractDrift(file: file, kind: .hasList, detail: "\(lists.count) listepunkt(er) med eget innhold"))
            }
            if nonBlank.count > maxNonBlankLines {
                drift.append(ContractDrift(file: file, kind: .tooLong,
                                           detail: "\(nonBlank.count) ikke-tomme linjer (maks \(maxNonBlankLines) for en pekerfil)"))
            }
            let duplicates = lines.filter { let n = normalize($0); return n.count >= minDuplicateLength && agentLines.contains(n) }
            if !duplicates.isEmpty {
                drift.append(ContractDrift(file: file, kind: .duplicatesAgents,
                                           detail: "\(duplicates.count) linje(r) duplisert fra AGENTS.md, for eksempel «\(excerpt(duplicates[0]))»"))
            }
        }
        return drift
    }

    static func pointsToAgents(_ text: String) -> Bool {
        text.range(of: "\\]\\((\\./|(\\.\\./)+)?AGENTS\\.md(#[^)]*)?\\)", options: .regularExpression) != nil
            || text.range(of: "(^|\\s)@(\\./|(\\.\\./)+)?AGENTS\\.md\\b", options: .regularExpression) != nil
    }

    /// Små bokstaver, uten Markdown-tegn og med sammenslått whitespace.
    static func normalize(_ line: some StringProtocol) -> String {
        let stripped = line.lowercased().filter { !"*_`#>[]()".contains($0) }
        let noBullet = stripped.replacingOccurrences(of: "^\\s*([-+]|[0-9]+\\.)\\s+", with: "", options: .regularExpression)
        return noBullet.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func excerpt(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        return t.count > 60 ? String(t.prefix(57)) + "…" : t
    }
}
