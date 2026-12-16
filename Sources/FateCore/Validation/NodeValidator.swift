/// Resultatet av å validere én fil mot filreglene (F, I1): en typet node, eller minst ett brudd.
public enum NodeValidation: Sendable, Hashable {
    case valid(PlanNode)
    /// Aldri tom liste.
    case invalid([Diagnostic])

    public var node: PlanNode? {
        if case .valid(let node) = self { node } else { nil }
    }

    public var diagnostics: [Diagnostic] {
        if case .invalid(let diagnostics) = self { diagnostics } else { [] }
    }
}

/// Grensen mellom rå frontmatter og typede noder. Samler alle brudd i stedet for å stoppe på det første.
public enum NodeValidator {
    public static func validate(text: String, file: String? = nil) -> NodeValidation {
        do throws(FrontmatterError) {
            return validate(try FrontmatterParser.parse(text), file: file)
        } catch {
            return .invalid([
                Diagnostic(rule: .field, file: file, line: error.line, message: "YAML: \(error.message)"),
            ])
        }
    }

    /// Bruddene kommer i rekkefølgen ukjente felt, felt som mangler, feltene i `FrontmatterKey` og I1.
    /// Hvert felt slår opp verdien, gjør den om og gir et brudd på linjen sin når det ikke går.
    public static func validate(_ raw: RawFrontmatter, file: String? = nil) -> NodeValidation {
        var fields = Fields(raw: raw, file: file, id: raw[FrontmatterKey.id.rawValue].flatMap { nodeID($0.value) })
        fields.checkKeys()
        _ = fields.scalar(.id, expected: "en streng som matcher \(NodeID.pattern)", nodeID)
        let title = fields.scalar(.title, expected: "en streng med minst ett tegn") { string($0).flatMap(NonEmptyString.init) }
        let level: PlanLevel? = fields.enumeration(.level)
        let status: NodeStatus? = fields.enumeration(.status)
        let approved = fields.scalar(.approved, expected: "literalen true eller false (YAML 1.2 core)") {
            if case .bool(let b) = $0 { b } else { nil }
        }
        let deps = fields.list(.dependsOn, element: nodeID, invalid: { "inneholder ugyldig id \($0)" }, Dependencies.init)
        let tools = fields.list(.tools, element: { string($0).flatMap(Tool.init(rawValue:)) },
                                invalid: { "har ukjent verdi \($0); tillatt: \(Tool.allCases.map(\.rawValue).joined(separator: ", "))" },
                                ToolSet.init)
        let state = fields.state(status: status, approved: approved)
        guard fields.diagnostics.isEmpty, let id = fields.id, let title, let level, let state, let deps, let tools else {
            // Hvert manglende felt har gitt et brudd over; den tomme lista er bare et sikkerhetsnett.
            return .invalid(fields.diagnostics.isEmpty
                ? [Diagnostic(rule: .field, file: file, message: "F: noden mangler påkrevde felt")]
                : fields.diagnostics)
        }
        return .valid(PlanNode(id: id, title: title, level: level, state: state, dependsOn: deps, tools: tools))
    }

    /// Feltene i én fil og bruddene så langt. Hvert brudd har id-en når den er gyldig.
    private struct Fields {
        let raw: RawFrontmatter
        let file: String?
        let id: NodeID?
        private(set) var diagnostics: [Diagnostic] = []

        init(raw: RawFrontmatter, file: String?, id: NodeID?) {
            self.raw = raw
            self.file = file
            self.id = id
        }

        mutating func fail(_ entry: FrontmatterEntry?, _ message: String, rule: Rule = .field) {
            diagnostics.append(Diagnostic(rule: rule, file: file, node: id, line: entry?.line, message: message))
        }

        /// Ukjente felt på linjen sin, og så felt som mangler, uten linje, i rekkefølgen til `FrontmatterKey`.
        mutating func checkKeys() {
            let known = Set(FrontmatterKey.allCases.map(\.rawValue))
            for entry in raw.entries where !known.contains(entry.key) {
                fail(entry, "ukjent felt `\(entry.key)`")
            }
            for key in FrontmatterKey.allCases where raw[key.rawValue] == nil {
                fail(nil, "mangler påkrevd felt `\(key.rawValue)`")
            }
        }

        /// Verdien av feltet `key` gjort om med `convert`, eller `nil`. Et felt som finnes, men ikke kan
        /// gjøres om, gir bruddet «må være `expected`».
        mutating func scalar<T>(_ key: FrontmatterKey, expected: String, _ convert: (YAMLValue) -> T?) -> T? {
            guard let entry = raw[key.rawValue] else { return nil }
            if let value = convert(entry.value) { return value }
            fail(entry, "`\(key.rawValue)` må være \(expected), fant \(describe(entry.value))")
            return nil
        }

        /// En av verdiene i `E`. Bruddet lister de tillatte verdiene.
        mutating func enumeration<E: RawRepresentable & CaseIterable>(_ key: FrontmatterKey) -> E? where E.RawValue == String {
            scalar(key, expected: E.allCases.map(\.rawValue).joined(separator: " | ")) { string($0).flatMap(E.init(rawValue:)) }
        }

        /// En liste der hvert element gjøres om med `element`, og lista med `collect`. Hvert ugyldig
        /// element gir et brudd på linjen til lista. Er alle gyldige, og `collect` avviser lista, er den
        /// tom eller har duplikater; modellen avgjør om en tom liste er lov.
        mutating func list<Element, Value>(_ key: FrontmatterKey, element: (YAMLValue) -> Element?,
                                           invalid: (String) -> String, _ collect: ([Element]) -> Value?) -> Value? {
            guard let entry = raw[key.rawValue] else { return nil }
            guard case .sequence(let items) = entry.value else {
                fail(entry, "`\(key.rawValue)` må være en liste, fant \(describe(entry.value))")
                return nil
            }
            var elements: [Element] = []
            for item in items {
                if let value = element(item) { elements.append(value) }
                else { fail(entry, "`\(key.rawValue)` \(invalid(describe(item)))") }
            }
            guard elements.count == items.count else { return nil }
            if let value = collect(elements) { return value }
            fail(entry, elements.isEmpty ? "`\(key.rawValue)` må ha minst én verdi" : "`\(key.rawValue)` har dupliserte verdier")
            return nil
        }

        /// I1: tilstanden når både `status` og `approved` er gyldige. Brudd på linjen til `approved`.
        mutating func state(status: NodeStatus?, approved: Bool?) -> NodeState? {
            guard let status, let approved else { return nil }
            if let state = NodeState(status: status, approved: approved) { return state }
            fail(raw[FrontmatterKey.approved.rawValue], "I1: status `\(status.rawValue)` krever approved: true", rule: .i1)
            return nil
        }
    }

    private static func string(_ v: YAMLValue) -> String? {
        if case .string(let s) = v { s } else { nil }
    }

    private static func nodeID(_ v: YAMLValue) -> NodeID? { string(v).flatMap(NodeID.init) }

    private static func describe(_ v: YAMLValue) -> String {
        switch v {
        case .string(let s): "streng \"\(s)\""
        case .bool(let b): "boolsk \(b)"
        case .int(let n): "heltall \(n)"
        case .float(let d): "desimaltall \(d)"
        case .null: "null"
        case .sequence(let xs): "liste med \(xs.count) element(er)"
        }
    }
}
