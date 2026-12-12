/// Én hendelse i en fate-hendelseslogg.
public struct ContentEvent: Sendable, Hashable {
    public let actor: ContentActor
    public let action: ContentAction
    public let id: String
    /// Feltet som settes. `nil` ved `create`.
    public let field: String?
    public let value: ContentValue
    public let textHash: TextHash
    /// Linjen i loggen, fra 1.
    public let line: Int
}

/// En logg etter CE.
struct ParsedContentLog: Sendable {
    let id: String
    let path: String
    var events: [ContentEvent] = []
    var diagnostics: [ContentDiagnostic] = []

    var ok: Bool { diagnostics.isEmpty }

    static let keys: Set<String> = ["actor", "action", "id", "field", "value", "text_hash"]

    /// CE-*, CE1 og CE3 for én logg. `id` er filnavnet uten `.jsonl`.
    static func check(id: String, path: String, bytes: [UInt8]) -> ParsedContentLog {
        var log = ParsedContentLog(id: id, path: path)
        func add(_ rule: ContentRule, line: Int? = nil, _ message: String) {
            log.diagnostics.append(ContentDiagnostic(rule: rule, file: path, id: id, line: line, message: message))
        }
        // CE3: tom, eller slutter med LF, uten tomme linjer og uten CR. JSONSerialization godtar
        // CR som blanktegn, så CRLF ville ellers sluppet gjennom.
        if let cr = bytes.firstIndex(of: FateText.cr) {
            let line = bytes[..<cr].filter { $0 == FateText.lf }.count + 1
            add(.ce3, line: line, "loggen har vognretur (CR); linjeskiftet er LF")
            return log
        }
        if !bytes.isEmpty {
            let lines = bytes.split(separator: FateText.lf, omittingEmptySubsequences: false)
            if bytes.last != FateText.lf {
                add(.ce3, "loggen slutter ikke med linjeskift (LF)")
                return log
            }
            if let blank = lines.dropLast().firstIndex(where: \.isEmpty) {
                add(.ce3, line: blank + 1, "loggen har en tom linje")
                return log
            }
        }
        // CE-*: hver linje følger content-event.schema.json.
        for (i, raw) in bytes.split(separator: FateText.lf).enumerated() {
            let line = i + 1
            switch event(Array(raw), line: line) {
            case .success(let e): log.events.append(e)
            case .failure(let error):
                add(.ceSchema, line: line, error.message)
                return log
            }
        }
        // CE1
        for e in log.events where e.id != id {
            add(.ce1, line: e.line, "hendelsen gjelder `\(e.id)`, men loggen heter \(id).jsonl")
        }
        return log
    }

    static func event(_ bytes: [UInt8], line: Int) -> Result<ContentEvent, JSONParseError> {
        let json: JSONValue
        switch JSONValue.parse(bytes) {
        case .success(let v): json = v
        case .failure(let e): return .failure(e)
        }
        func fail(_ m: String) -> Result<ContentEvent, JSONParseError> { .failure(JSONParseError(message: m)) }
        guard case .object(let o) = json else { return fail("linjen er ikke et JSON-objekt") }
        if let extra = o.keys.sorted().first(where: { !keys.contains($0) }) { return fail("ukjent nøkkel `\(extra)`") }
        guard case .string(let a)? = o["actor"], let actor = ContentActor(rawValue: a) else { return fail("`actor` må være owner eller agent") }
        guard case .string(let h)? = o["action"], let action = ContentAction(rawValue: h) else { return fail("`action` må være create eller set") }
        guard case .string(let id)? = o["id"], ContentSchema.matches(id, ContentSchema.idPattern) else {
            return fail("`id` må følge \(ContentSchema.idPattern)")
        }
        guard case .string(let hash)? = o["text_hash"], ContentSchema.matches(hash, ContentSchema.textHashPattern) else {
            return fail("`text_hash` må følge \(ContentSchema.textHashPattern)")
        }
        var field: String?
        if let raw = o["field"] {
            guard case .string(let f) = raw, ContentSchema.matches(f, ContentSchema.namePattern) else {
                return fail("`field` må følge \(ContentSchema.namePattern)")
            }
            field = f
        }
        guard let rawValue = o["value"] else { return fail("mangler `value`") }
        let value: ContentValue
        switch rawValue {
        case .string(let s) where ContentSchema.matches(s, ContentSchema.valuePattern): value = .string(s)
        case .int(let n) where n >= 0: value = .int(n)
        case .array(let items):
            var strings: [String] = []
            for item in items {
                guard case .string(let s) = item, ContentSchema.matches(s, ContentSchema.listItemPattern) else {
                    return fail("elementene i `value` må følge \(ContentSchema.listItemPattern)")
                }
                strings.append(s)
            }
            guard Set(strings).count == strings.count else { return fail("elementene i `value` må være unike") }
            value = .list(strings)
        default:
            return fail("`value` må være en verdi, et heltall ≥ 0 eller en liste")
        }
        switch action {
        case .create:
            if field != nil { return fail("`create` har ikke `field`") }
            guard case .string = value else { return fail("`value` ved `create` må være en tilstand") }
        case .set:
            if field == nil { return fail("`set` mangler `field`") }
        }
        return .success(ContentEvent(actor: actor, action: action, id: id, field: field, value: value,
                                     textHash: TextHash(rawValue: hash), line: line))
    }
}
