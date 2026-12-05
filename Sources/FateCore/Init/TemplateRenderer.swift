import Foundation

/// Feil i profilmarkørene i en mal. Linjenumrene begynner på 1.
public enum RenderError: Error, Sendable, Hashable {
    /// `<!-- fom:profil … -->` uten tilhørende `<!-- /fom:profil -->`.
    case unclosedBlock(line: Int)
    /// En ny `fom:profil`-blokk før den forrige er lukket.
    case nestedBlock(line: Int)
    /// `<!-- /fom:profil -->` uten åpen blokk.
    case unexpectedClose(line: Int)
    /// `<!-- fom:profil -->` uten profilnavn.
    case emptyProfileList(line: Int)

    public var message: String {
        switch self {
        case .unclosedBlock(let l): "linje \(l): fom:profil-blokken lukkes aldri"
        case .nestedBlock(let l): "linje \(l): fom:profil-blokker kan ikke nestes"
        case .unexpectedClose(let l): "linje \(l): /fom:profil uten åpen blokk"
        case .emptyProfileList(let l): "linje \(l): fom:profil uten profilnavn"
        }
    }
}

/// Gjør en mal fra `pool/templates/` om til en fil for én profil:
/// - beholder `<!-- fom:profil a b -->…<!-- /fom:profil -->`-blokker som nevner profilen, og fjerner de andre
/// - fjerner alle markørlinjer og `<!-- fate-of-man-mal: … -->`-linjen
/// - erstatter `{{NAVN}}` for de gitte variablene; andre `{{…}}`-felt står igjen for mennesket
public enum TemplateRenderer {
    static let open = "<!-- fom:profil"
    static let close = "<!-- /fom:profil -->"
    static let banner = "<!-- fate-of-man-mal:"

    /// Linjetype i en mal.
    private enum Line {
        case open(profiles: Set<String>)
        case close
        case banner
        case text
    }

    private static func classify(_ line: Substring, number: Int) throws(RenderError) -> Line {
        let t = line.trimmingCharacters(in: .whitespaces)
        if t == close { return .close }
        if t.hasPrefix(banner), t.hasSuffix("-->") { return .banner }
        if t.hasPrefix(open + " ") || t.hasPrefix(open + "-->"), t.hasSuffix("-->") {
            let names = t.dropFirst(open.count).dropLast(3).split(separator: " ").map(String.init)
            guard !names.isEmpty else { throw RenderError.emptyProfileList(line: number) }
            return .open(profiles: Set(names))
        }
        return .text
    }

    public static func render(_ text: String, profile: String, variables: [String: String] = [:]) throws(RenderError) -> String {
        var out: [Substring] = []
        var block: (line: Int, keep: Bool)?
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (i, line) in lines.enumerated() {
            switch try classify(line, number: i + 1) {
            case .banner:
                continue
            case .open(let profiles):
                guard block == nil else { throw RenderError.nestedBlock(line: i + 1) }
                block = (i + 1, profiles.contains(profile))
            case .close:
                guard block != nil else { throw RenderError.unexpectedClose(line: i + 1) }
                block = nil
            case .text:
                if block?.keep ?? true { out.append(line) }
            }
        }
        if let block { throw RenderError.unclosedBlock(line: block.line) }
        var result = out.joined(separator: "\n")
        for (name, value) in variables {
            result = result.replacingOccurrences(of: "{{\(name)}}", with: value)
        }
        return result
    }

    /// `{{…}}`-feltene som står igjen, i rekkefølge og uten duplikater.
    public static func unfilled(_ text: String) -> [String] {
        var seen = Set<String>()
        var fields: [String] = []
        var rest = text[...]
        while let start = rest.range(of: "{{"), let end = rest[start.upperBound...].range(of: "}}") {
            let field = String(rest[start.lowerBound..<end.upperBound])
            if !field.contains("\n"), seen.insert(field).inserted { fields.append(field) }
            rest = rest[end.upperBound...]
        }
        return fields
    }
}
