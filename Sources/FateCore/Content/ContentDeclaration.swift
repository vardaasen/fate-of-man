/// Hvem som skriver en hendelse.
public enum ContentActor: String, CaseIterable, Sendable, Hashable, Codable {
    case owner, agent
}

/// Handlingen i en hendelse.
public enum ContentAction: String, CaseIterable, Sendable, Hashable, Codable {
    case create, set
}

/// Om `state.writers` kan flytte innholdet til en tidligere tilstand.
public enum ContentBackward: String, CaseIterable, Sendable, Hashable {
    case anyEarlier = "any_earlier"
    case none
}

/// Slaget til et felt, i rekkefølgen fra `content-types.schema.json`.
public enum ContentFieldKind: String, CaseIterable, Sendable, Hashable {
    case plain, edge, state, value, control, computed, accepted

    /// Slagene som bor i loggen og projiseres i frontmatter.
    public var isProjected: Bool { [.state, .value, .control, .accepted].contains(self) }
}

/// Et felt i en innholdstype.
public enum ContentField: Sendable, Hashable {
    public enum PlainType: String, Sendable, Hashable { case string, integer }
    public enum ValueType: Sendable, Hashable {
        case enumeration([String])
        case enumList([String])
        case integer
    }

    case plain(PlainType, required: Bool)
    case edge(targetTypes: [String], acyclic: Bool)
    case state(writers: Set<ContentActor>)
    case value(ValueType, writers: Set<ContentActor>)
    case control(values: [String], reset: String, writers: Set<ContentActor>)
    case accepted(controls: [String], writers: Set<ContentActor>)
    case computed(from: String)

    public var kind: ContentFieldKind {
        switch self {
        case .plain: .plain
        case .edge: .edge
        case .state: .state
        case .value: .value
        case .control: .control
        case .accepted: .accepted
        case .computed: .computed
        }
    }

    /// Hvem som kan skrive en hendelse som setter feltet. `nil` for felt som ikke settes med en hendelse.
    public var writers: Set<ContentActor>? {
        switch self {
        case .state(let w), .value(_, let w), .control(_, _, let w), .accepted(_, let w): w
        case .plain, .edge, .computed: nil
        }
    }
}

/// Et ledd i en klausul i `requires`.
public enum ContentRequirement: Sendable, Hashable {
    /// Den effektive verdien av feltet er en av verdiene.
    case field(String, in: [String])
    /// Feltet står i den effektive verdien av `accepted`.
    case accepted(String)
}

/// Et steg fremover. `requires` er klausuler som alle må være oppfylt; i hver klausul må minst ett ledd være det.
public struct ContentStep: Sendable, Hashable {
    public let from: String
    public let to: String
    public let requires: [[ContentRequirement]]
}

public struct ContentCreate: Sendable, Hashable {
    public struct ActorField: Sendable, Hashable {
        public let field: String
        public let values: [ContentActor: String]
    }

    public let states: [String]
    public let writers: Set<ContentActor>
    public let actorField: ActorField?
}

public struct ContentReading: Sendable, Hashable {
    public let wordsPerMinute: Int
    public let tolerancePercent: Int
}

/// En innholdstype fra deklarasjonen.
public struct ContentType: Sendable, Hashable {
    public let name: String
    public let dirs: [String]
    public let idPrefix: String
    public let heading: String
    public let fields: [String: ContentField]
    public let states: [String]
    public let create: ContentCreate
    public let forward: [ContentStep]
    public let backward: ContentBackward
    public let regress: [String: String]
    public let reading: ContentReading?

    /// Feltnavnene sortert, så rekkefølgen i rapporter er stabil.
    public var fieldNames: [String] { fields.keys.sorted() }

    /// Navnet på feltet av slaget `computed`, når typen har et.
    public var computedField: String? { fieldNames.first { fields[$0]?.kind == .computed } }
}

/// Deklarasjonen `fate-content.json`.
public struct ContentDeclaration: Sendable, Hashable {
    public let logDir: String
    /// Typene sortert etter navn.
    public let types: [ContentType]

    public func type(named name: String) -> ContentType? { types.first { $0.name == name } }

    /// Typen for en innholdsfil etter katalogen den står direkte i (`tekster/TX-7.md` → typen med
    /// `tekster` i `dirs`).
    func type(forFileAt path: String) -> ContentType? {
        let dir = String(path[..<(path.lastIndex(of: "/") ?? path.startIndex)])
        return types.first { $0.dirs.contains(dir) }
    }

    /// Leser deklarasjonen etter `content-types.schema.json` (CD-*) og sjekker CD1–CD3.
    public static func parse(_ bytes: [UInt8], file: String) -> Result<ContentDeclaration, ContentViolations> {
        let json: JSONValue
        switch JSONValue.parse(bytes) {
        case .success(let value): json = value
        case .failure(let error):
            return .failure(ContentViolations([ContentDiagnostic(rule: .cdSchema, file: file, message: error.message)]))
        }
        var walker = SchemaWalker()
        guard let declaration = decode(json, &walker), walker.errors.isEmpty else {
            let messages = walker.errors.isEmpty ? ["deklarasjonen følger ikke skjemaet"] : walker.errors
            return .failure(ContentViolations(messages.map { ContentDiagnostic(rule: .cdSchema, file: file, message: $0) }))
        }
        let lookups = declaration.lookupViolations(file: file)
        return lookups.isEmpty ? .success(declaration) : .failure(ContentViolations(lookups))
    }
}

/// Brudd som stopper kontrollen (deklarasjonen).
public struct ContentViolations: Error, Sendable, Hashable {
    public let diagnostics: [ContentDiagnostic]
    public init(_ diagnostics: [ContentDiagnostic]) { self.diagnostics = diagnostics }
}

// MARK: - CD-*: skjemaet

extension ContentDeclaration {
    static func decode(_ json: JSONValue, _ w: inout SchemaWalker) -> ContentDeclaration? {
        guard let root = w.object(json, "", required: ["version", "log_dir", "types"], allowed: ["version", "log_dir", "types"]) else {
            return nil
        }
        if let version = root["version"], version != .int(1) { w.fail("version", "må være 1") }
        let logDir = w.string(root["log_dir"], "log_dir", pattern: ContentSchema.relDirPattern)
        guard case .object(let rawTypes)? = root["types"] else {
            w.fail("types", "må være et objekt")
            return nil
        }
        if rawTypes.isEmpty { w.fail("types", "må ha minst én type") }
        var types: [ContentType] = []
        for name in rawTypes.keys.sorted() {
            guard w.string(.string(name), "types", pattern: ContentSchema.namePattern) != nil else { continue }
            if let type = ContentType.decode(name: name, rawTypes[name], &w) { types.append(type) }
        }
        guard let logDir, w.errors.isEmpty else { return nil }
        return ContentDeclaration(logDir: logDir, types: types)
    }
}

extension ContentType {
    static let keys: [String] = ["dirs", "id_prefix", "fate_text", "fields", "states", "create", "forward", "backward", "regress"]

    static func decode(name: String, _ json: JSONValue?, _ w: inout SchemaWalker) -> ContentType? {
        let p = "types.\(name)"
        guard let o = w.object(json, p, required: keys, allowed: Set(keys + ["reading"])) else { return nil }
        let dirs = w.strings(o["dirs"], "\(p).dirs", pattern: ContentSchema.relDirPattern)
        let idPrefix = w.string(o["id_prefix"], "\(p).id_prefix", pattern: ContentSchema.idPrefixPattern)
        var heading: String?
        if let ft = w.object(o["fate_text"], "\(p).fate_text", required: ["heading"], allowed: ["heading"]) {
            heading = w.string(ft["heading"], "\(p).fate_text.heading", pattern: ContentSchema.headingPattern)
        }
        var fields: [String: ContentField] = [:]
        if case .object(let rawFields)? = o["fields"] {
            if rawFields.isEmpty { w.fail("\(p).fields", "må ha minst ett felt") }
            for field in rawFields.keys.sorted() {
                guard w.string(.string(field), "\(p).fields", pattern: ContentSchema.namePattern) != nil else { continue }
                if let decoded = ContentField.decode(rawFields[field], "\(p).fields.\(field)", &w) { fields[field] = decoded }
            }
        } else if o["fields"] != nil {
            w.fail("\(p).fields", "må være et objekt")
        }
        let states = w.strings(o["states"], "\(p).states", pattern: ContentSchema.valuePattern)
        let create = ContentCreate.decode(o["create"], "\(p).create", &w)
        var forward: [ContentStep] = []
        if case .array(let steps)? = o["forward"] {
            for (i, step) in steps.enumerated() {
                if let s = ContentStep.decode(step, "\(p).forward[\(i)]", &w) { forward.append(s) }
            }
        } else if o["forward"] != nil {
            w.fail("\(p).forward", "må være en liste")
        }
        var backward: ContentBackward?
        if case .string(let b)? = o["backward"], let value = ContentBackward(rawValue: b) {
            backward = value
        } else if o["backward"] != nil {
            w.fail("\(p).backward", "må være any_earlier eller none")
        }
        var regress: [String: String] = [:]
        if case .object(let r)? = o["regress"] {
            for key in r.keys.sorted() {
                if let k = w.string(.string(key), "\(p).regress", pattern: ContentSchema.valuePattern),
                   let v = w.string(r[key], "\(p).regress.\(key)", pattern: ContentSchema.valuePattern) {
                    regress[k] = v
                }
            }
        } else if o["regress"] != nil {
            w.fail("\(p).regress", "må være et objekt")
        }
        var reading: ContentReading?
        if o["reading"] != nil,
           let r = w.object(o["reading"], "\(p).reading", required: ["words_per_minute", "tolerance_percent"],
                            allowed: ["words_per_minute", "tolerance_percent"]),
           let wpm = w.integer(r["words_per_minute"], "\(p).reading.words_per_minute", in: 1...Int.max),
           let tolerance = w.integer(r["tolerance_percent"], "\(p).reading.tolerance_percent", in: 0...100) {
            reading = ContentReading(wordsPerMinute: wpm, tolerancePercent: tolerance)
        }
        guard let dirs, let idPrefix, let heading, let states, let create, let backward else { return nil }
        return ContentType(name: name, dirs: dirs, idPrefix: idPrefix, heading: heading, fields: fields, states: states,
                           create: create, forward: forward, backward: backward, regress: regress, reading: reading)
    }
}

extension ContentField {
    static func decode(_ json: JSONValue?, _ p: String, _ w: inout SchemaWalker) -> ContentField? {
        guard case .object(let raw)? = json else {
            w.fail(p, "må være et objekt")
            return nil
        }
        guard case .string(let k)? = raw["kind"], let kind = ContentFieldKind(rawValue: k) else {
            w.fail(p, "`kind` må være en av \(ContentFieldKind.allCases.map(\.rawValue).joined(separator: ", "))")
            return nil
        }
        switch kind {
        case .plain:
            guard let o = w.object(json, p, required: ["kind", "type"], allowed: ["kind", "type", "required"]) else { return nil }
            guard case .string(let t)? = o["type"], let type = PlainType(rawValue: t) else {
                w.fail("\(p).type", "må være string eller integer")
                return nil
            }
            let required = o["required"] == nil ? false : w.bool(o["required"], "\(p).required")
            return required.map { .plain(type, required: $0) }
        case .edge:
            guard let o = w.object(json, p, required: ["kind", "target_types", "acyclic"], allowed: ["kind", "target_types", "acyclic"]),
                  let targets = w.strings(o["target_types"], "\(p).target_types", pattern: ContentSchema.namePattern),
                  let acyclic = w.bool(o["acyclic"], "\(p).acyclic") else { return nil }
            return .edge(targetTypes: targets, acyclic: acyclic)
        case .state:
            guard let o = w.object(json, p, required: ["kind", "writers"], allowed: ["kind", "writers"]),
                  let writers = w.writers(o["writers"], "\(p).writers") else { return nil }
            return .state(writers: writers)
        case .value:
            guard let o = w.object(json, p, required: ["kind", "type", "writers"], allowed: ["kind", "type", "values", "writers"]),
                  let writers = w.writers(o["writers"], "\(p).writers") else { return nil }
            switch o["type"] {
            case .string("integer")?:
                if o["values"] != nil {
                    w.fail("\(p).values", "et felt med type integer har ikke values")
                    return nil
                }
                return .value(.integer, writers: writers)
            case .string("enum")?, .string("enum_list")?:
                guard o["values"] != nil else {
                    w.fail(p, "mangler `values`")
                    return nil
                }
                guard let values = w.strings(o["values"], "\(p).values", pattern: ContentSchema.valuePattern) else { return nil }
                return .value(o["type"] == .string("enum") ? .enumeration(values) : .enumList(values), writers: writers)
            default:
                w.fail("\(p).type", "må være enum, enum_list eller integer")
                return nil
            }
        case .control:
            guard let o = w.object(json, p, required: ["kind", "values", "reset", "writers"], allowed: ["kind", "values", "reset", "writers"]),
                  let values = w.strings(o["values"], "\(p).values", pattern: ContentSchema.valuePattern),
                  let reset = w.string(o["reset"], "\(p).reset", pattern: ContentSchema.valuePattern),
                  let writers = w.writers(o["writers"], "\(p).writers") else { return nil }
            return .control(values: values, reset: reset, writers: writers)
        case .computed:
            guard let o = w.object(json, p, required: ["kind", "values", "from"], allowed: ["kind", "values", "from"]) else { return nil }
            guard o["values"] == .array(ContentSchema.computedValues.map(JSONValue.string)) else {
                w.fail("\(p).values", "må være \(ContentSchema.computedValues)")
                return nil
            }
            return w.string(o["from"], "\(p).from", pattern: ContentSchema.namePattern).map { .computed(from: $0) }
        case .accepted:
            guard let o = w.object(json, p, required: ["kind", "controls", "writers"], allowed: ["kind", "controls", "writers"]),
                  let controls = w.strings(o["controls"], "\(p).controls", pattern: ContentSchema.namePattern),
                  let writers = w.writers(o["writers"], "\(p).writers") else { return nil }
            return .accepted(controls: controls, writers: writers)
        }
    }
}

extension ContentCreate {
    static func decode(_ json: JSONValue?, _ p: String, _ w: inout SchemaWalker) -> ContentCreate? {
        guard let o = w.object(json, p, required: ["states", "writers"], allowed: ["states", "writers", "actor_field"]),
              let states = w.strings(o["states"], "\(p).states", pattern: ContentSchema.valuePattern),
              let writers = w.writers(o["writers"], "\(p).writers") else { return nil }
        var actorField: ActorField?
        if o["actor_field"] != nil {
            guard let af = w.object(o["actor_field"], "\(p).actor_field", required: ["field", "values"], allowed: ["field", "values"]),
                  let field = w.string(af["field"], "\(p).actor_field.field", pattern: ContentSchema.namePattern),
                  let v = w.object(af["values"], "\(p).actor_field.values", required: ["owner", "agent"], allowed: ["owner", "agent"]),
                  let owner = w.string(v["owner"], "\(p).actor_field.values.owner", pattern: ContentSchema.valuePattern),
                  let agent = w.string(v["agent"], "\(p).actor_field.values.agent", pattern: ContentSchema.valuePattern)
            else { return nil }
            actorField = ActorField(field: field, values: [.owner: owner, .agent: agent])
        }
        return ContentCreate(states: states, writers: writers, actorField: actorField)
    }
}

extension ContentStep {
    static func decode(_ json: JSONValue?, _ p: String, _ w: inout SchemaWalker) -> ContentStep? {
        guard let o = w.object(json, p, required: ["from", "to"], allowed: ["from", "to", "requires"]),
              let from = w.string(o["from"], "\(p).from", pattern: ContentSchema.valuePattern),
              let to = w.string(o["to"], "\(p).to", pattern: ContentSchema.valuePattern) else { return nil }
        var clauses: [[ContentRequirement]] = []
        if let raw = o["requires"] {
            guard case .array(let rawClauses) = raw else {
                w.fail("\(p).requires", "må være en liste")
                return nil
            }
            for (i, rawClause) in rawClauses.enumerated() {
                let cp = "\(p).requires[\(i)]"
                guard case .array(let legs) = rawClause, !legs.isEmpty else {
                    w.fail(cp, "må være en liste med minst ett ledd")
                    return nil
                }
                var clause: [ContentRequirement] = []
                for (j, leg) in legs.enumerated() {
                    let lp = "\(cp)[\(j)]"
                    guard case .object(let l) = leg else {
                        w.fail(lp, "må være et objekt")
                        return nil
                    }
                    if l["accepted"] != nil {
                        guard let a = w.object(leg, lp, required: ["accepted"], allowed: ["accepted"]),
                              let field = w.string(a["accepted"], "\(lp).accepted", pattern: ContentSchema.namePattern) else { return nil }
                        clause.append(.accepted(field))
                    } else {
                        guard let f = w.object(leg, lp, required: ["field", "in"], allowed: ["field", "in"]),
                              let field = w.string(f["field"], "\(lp).field", pattern: ContentSchema.namePattern),
                              let values = w.strings(f["in"], "\(lp).in", pattern: ContentSchema.valuePattern) else { return nil }
                        clause.append(.field(field, in: values))
                    }
                }
                clauses.append(clause)
            }
        }
        return ContentStep(from: from, to: to, requires: clauses)
    }
}

// MARK: - CD1–CD3: oppslag mellom delene

extension ContentDeclaration {
    func lookupViolations(file: String) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        func add(_ rule: ContentRule, _ message: String) {
            out.append(ContentDiagnostic(rule: rule, file: file, message: message))
        }
        let typeNames = Set(types.map(\.name))
        for t in types {
            // CD1: tilstandene er deklarert.
            let states = Set(t.states)
            var named = t.create.states.map { ("create.states", $0) }
            for (i, s) in t.forward.enumerated() { named += [("forward[\(i)].from", s.from), ("forward[\(i)].to", s.to)] }
            for key in t.regress.keys.sorted() { named += [("regress", key), ("regress.\(key)", t.regress[key]!)] }
            for (place, state) in named where !states.contains(state) {
                add(.cd1, "types.\(t.name).\(place): tilstanden `\(state)` står ikke i states")
            }

            // CD2: feltene som nevnes, finnes og har riktig slag.
            func cd2(_ message: String) { add(.cd2, "types.\(t.name): \(message)") }
            if t.fields["id"] != nil { cd2("feltet `id` er reservert i frontmatter") }
            let stateFields = t.fieldNames.filter { t.fields[$0]?.kind == .state }
            if stateFields != ["state"] { cd2("typen må ha nøyaktig ett felt av slaget state, som heter `state`") }
            let acceptedFields = t.fieldNames.filter { t.fields[$0]?.kind == .accepted }
            if !(acceptedFields.isEmpty || acceptedFields == ["accepted"]) {
                cd2("typen kan ha høyst ett felt av slaget accepted, som heter `accepted`")
            }
            var acceptable: Set<String> = []
            if case .accepted(let controls, _)? = t.fields["accepted"] {
                acceptable = Set(controls)
                for c in controls where ![.control, .computed].contains(t.fields[c]?.kind) {
                    cd2("accepted.controls: `\(c)` er ikke et felt av slaget control eller computed")
                }
            }
            for name in t.fieldNames {
                switch t.fields[name]! {
                case .control(let values, let reset, _) where !values.contains(reset):
                    cd2("fields.\(name).reset: `\(reset)` står ikke i values")
                case .edge(let targets, _):
                    for target in targets where !typeNames.contains(target) {
                        cd2("fields.\(name).target_types: typen `\(target)` finnes ikke")
                    }
                case .computed(let from):
                    if case .value(.integer, _)? = t.fields[from] {} else {
                        cd2("fields.\(name).from: `\(from)` er ikke et felt av slaget value med type integer")
                    }
                    if t.reading == nil { cd2("fields.\(name): typen mangler `reading`") }
                default: break
                }
            }
            if let af = t.create.actorField {
                if case .value(.enumeration(let values), _)? = t.fields[af.field] {
                    for v in af.values.values.sorted() where !values.contains(v) {
                        cd2("create.actor_field: `\(v)` står ikke i values for `\(af.field)`")
                    }
                } else {
                    cd2("create.actor_field.field: `\(af.field)` er ikke et felt av slaget value med type enum")
                }
            }
            for (i, step) in t.forward.enumerated() {
                for clause in step.requires {
                    for leg in clause {
                        switch leg {
                        case .field(let f, let values):
                            guard let field = t.fields[f], [.control, .computed, .value].contains(field.kind) else {
                                cd2("forward[\(i)].requires: `\(f)` er ikke et felt av slaget control, computed eller value")
                                continue
                            }
                            let declared = Set(field.declaredValues)
                            for v in values where !declared.contains(v) {
                                cd2("forward[\(i)].requires: `\(v)` står ikke blant verdiene til `\(f)`")
                            }
                        case .accepted(let f) where !acceptable.contains(f):
                            cd2("forward[\(i)].requires: `\(f)` står ikke i accepted.controls")
                        case .accepted: break
                        }
                    }
                }
            }
        }

        // CD3: atskilte kataloger og prefikser.
        let dirs = types.flatMap(\.dirs)
        for dir in Set(dirs).sorted() where dirs.filter({ $0 == dir }).count > 1 {
            add(.cd3, "katalogen `\(dir)` står i dirs for flere typer")
        }
        if dirs.contains(logDir) { add(.cd3, "log_dir `\(logDir)` er også en katalog for innhold") }
        for dir in (dirs + [logDir]).sorted() where dir == "plan" || dir.hasPrefix("plan/") {
            add(.cd3, "`\(dir)` er plan/ eller ligger under plan/")
        }
        let prefixes = types.map(\.idPrefix)
        for prefix in Set(prefixes).sorted() where prefixes.filter({ $0 == prefix }).count > 1 {
            add(.cd3, "id_prefix `\(prefix)` brukes av flere typer")
        }
        return out
    }
}

extension ContentField {
    /// Verdiene feltet kan ha, for oppslag i `requires`.
    var declaredValues: [String] {
        switch self {
        case .value(.enumeration(let v), _), .value(.enumList(let v), _), .control(let v, _, _): v
        case .computed: ContentSchema.computedValues
        default: []
        }
    }
}
