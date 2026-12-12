/// En verdi i et projisert felt: i en hendelse eller i frontmatter.
public enum ContentValue: Sendable, Hashable {
    case string(String)
    case int(Int)
    case list([String])

    /// Verdien i frontmatter, eller `nil` når den ikke har en av de tre formene.
    init?(_ yaml: YAMLValue) {
        switch yaml {
        case .string(let s): self = .string(s)
        case .int(let n): self = .int(n)
        case .sequence(let items):
            var strings: [String] = []
            for item in items {
                guard case .string(let s) = item else { return nil }
                strings.append(s)
            }
            self = .list(strings)
        default: return nil
        }
    }

    var display: String {
        switch self {
        case .string(let s): s
        case .int(let n): String(n)
        case .list(let l): "[" + l.joined(separator: ", ") + "]"
        }
    }
}

extension ContentField {
    /// Om verdien har riktig form for feltet (CF1 for frontmatter, CT5 for hendelser).
    func accepts(_ value: ContentValue, in type: ContentType) -> Bool {
        func uniqueList(_ allowed: [String]) -> Bool {
            guard case .list(let l) = value else { return false }
            return Set(l).count == l.count && Set(l).isSubset(of: allowed)
        }
        switch self {
        case .state:
            if case .string(let s) = value { return type.states.contains(s) }
            return false
        case .control(let values, _, _), .value(.enumeration(let values), _):
            if case .string(let s) = value { return values.contains(s) }
            return false
        case .accepted(let controls, _): return uniqueList(controls)
        case .value(.enumList(let values), _): return uniqueList(values)
        case .value(.integer, _):
            if case .int(let n) = value { return n >= 0 }
            return false
        case .plain, .edge, .computed: return false
        }
    }
}

/// En innholdsfil etter CF.
struct ParsedContentFile: Sendable {
    let path: String
    let type: ContentType
    var id: String?
    var frontmatter: RawFrontmatter?
    var normalized: [UInt8] = []
    var hash: TextHash?
    var diagnostics: [ContentDiagnostic] = []

    var ok: Bool { diagnostics.isEmpty }

    /// Kanter fra frontmatter: feltet og id-ene.
    var edges: [(field: String, targets: [String])] {
        guard let frontmatter else { return [] }
        return type.fieldNames.compactMap { name in
            guard case .edge? = type.fields[name], case .sequence(let items)? = frontmatter[name]?.value else { return nil }
            return (name, items.compactMap { if case .string(let s) = $0 { s } else { nil } })
        }
    }

    /// CF-*, CF1–CF4 for én fil.
    static func check(path: String, bytes: [UInt8], type: ContentType) -> ParsedContentFile {
        var file = ParsedContentFile(path: path, type: type)
        func add(_ rule: ContentRule, line: Int? = nil, _ message: String) {
            file.diagnostics.append(ContentDiagnostic(rule: rule, file: path, id: file.id, line: line, message: message))
        }
        guard let text = String(bytes: bytes, encoding: .utf8) else {
            add(.cf3, "filen er ikke gyldig UTF-8")
            return file
        }
        let frontmatter: RawFrontmatter
        do throws(FrontmatterError) {
            frontmatter = try FrontmatterParser.parse(text)
        } catch {
            add(.cfSchema, line: error.line, "frontmatter: \(error.message)")
            return file
        }
        guard let idEntry = frontmatter["id"] else {
            add(.cfSchema, "frontmatter mangler `id`")
            return file
        }
        guard case .string(let id) = idEntry.value, ContentSchema.matches(id, ContentSchema.idPattern) else {
            add(.cfSchema, line: idEntry.line, "`id` må være en streng som følger \(ContentSchema.idPattern)")
            return file
        }
        file.id = id
        file.frontmatter = frontmatter

        // CF2
        if !id.hasPrefix(type.idPrefix + "-") {
            add(.cf2, line: idEntry.line, "`\(id)` begynner ikke med `\(type.idPrefix)-` for typen \(type.name)")
        }
        // CF1 og CF4
        for entry in frontmatter.entries where entry.key != "id" {
            guard let field = type.fields[entry.key] else {
                add(.cf1, line: entry.line, "`\(entry.key)` er ikke et felt i typen \(type.name)")
                continue
            }
            switch field {
            case .computed:
                add(.cf4, line: entry.line, "`\(entry.key)` er av slaget computed og lagres ikke")
            case .plain(let plainType, _):
                switch (plainType, entry.value) {
                case (.string, .string), (.integer, .int): break
                default: add(.cf1, line: entry.line, "`\(entry.key)` må være \(plainType == .string ? "en streng" : "et heltall")")
                }
            case .edge:
                let ids = ContentValue(entry.value)
                guard case .list(let l)? = ids, Set(l).count == l.count,
                      l.allSatisfy({ ContentSchema.matches($0, ContentSchema.idPattern) }) else {
                    add(.cf1, line: entry.line, "`\(entry.key)` må være en liste av unike id-er (\(ContentSchema.idPattern))")
                    continue
                }
            default:
                guard let value = ContentValue(entry.value), field.accepts(value, in: type) else {
                    add(.cf1, line: entry.line, "`\(entry.key)` har ikke en gyldig verdi for slaget \(field.kind.rawValue)")
                    continue
                }
            }
        }
        for name in type.fieldNames {
            if case .plain(_, true)? = type.fields[name], frontmatter[name] == nil {
                add(.cf1, "det påkrevde feltet `\(name)` mangler")
            }
        }
        // CF3
        switch FateText.extract(bytes, heading: type.heading) {
        case .text(let normalized, let hash):
            file.normalized = normalized
            file.hash = hash
        case .headingNotOnce(let count):
            add(.cf3, "overskriften `\(type.heading)` står \(count) ganger utenfor kodeblokker, ikke én")
        case .invalidUTF8:
            add(.cf3, "filen er ikke gyldig UTF-8")
        }
        return file
    }
}
