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

    public static func validate(_ raw: RawFrontmatter, file: String? = nil) -> NodeValidation {
        var diags: [Diagnostic] = []
        let idEntry = raw[FrontmatterKey.id.rawValue]
        var id: NodeID?
        if case .string(let s)? = idEntry?.value { id = NodeID(s) }

        func fail(_ entry: FrontmatterEntry?, _ message: String, rule: Rule = .field) {
            diags.append(Diagnostic(rule: rule, file: file, node: id, line: entry?.line, message: message))
        }

        let known = Set(FrontmatterKey.allCases.map(\.rawValue))
        for entry in raw.entries where !known.contains(entry.key) {
            fail(entry, "ukjent felt `\(entry.key)`")
        }
        for key in FrontmatterKey.allCases where raw[key.rawValue] == nil {
            fail(nil, "mangler påkrevd felt `\(key.rawValue)`")
        }

        // id
        if let e = idEntry, id == nil {
            fail(e, "`id` må være en streng som matcher \(NodeID.pattern), fant \(describe(e.value))")
        }

        // title
        var title: NonEmptyString?
        if let e = raw[FrontmatterKey.title.rawValue] {
            if case .string(let s) = e.value, let t = NonEmptyString(s) { title = t }
            else { fail(e, "`title` må være en streng med minst ett tegn, fant \(describe(e.value))") }
        }

        // level
        let level: PlanLevel? = enumValue(raw, .level, &diags, file: file, id: id)

        // status
        let status: NodeStatus? = enumValue(raw, .status, &diags, file: file, id: id)

        // approved
        var approved: Bool?
        if let e = raw[FrontmatterKey.approved.rawValue] {
            if case .bool(let b) = e.value { approved = b }
            else { fail(e, "`approved` må være literalen true eller false (YAML 1.2 core), fant \(describe(e.value))") }
        }

        // depends_on
        var deps: Dependencies?
        if let e = raw[FrontmatterKey.dependsOn.rawValue] {
            if case .sequence(let items) = e.value {
                var ids: [NodeID] = []
                var ok = true
                for item in items {
                    if case .string(let s) = item, let d = NodeID(s) { ids.append(d) }
                    else { ok = false; fail(e, "`depends_on` inneholder ugyldig id \(describe(item))") }
                }
                if ok {
                    if let d = Dependencies(ids) { deps = d }
                    else { fail(e, "`depends_on` har dupliserte verdier") }
                }
            } else {
                fail(e, "`depends_on` må være en liste, fant \(describe(e.value))")
            }
        }

        // tools
        var tools: ToolSet?
        if let e = raw[FrontmatterKey.tools.rawValue] {
            if case .sequence(let items) = e.value {
                var list: [Tool] = []
                var ok = true
                for item in items {
                    if case .string(let s) = item, let t = Tool(rawValue: s) { list.append(t) }
                    else {
                        ok = false
                        fail(e, "`tools` har ukjent verdi \(describe(item)); tillatt: \(Tool.allCases.map(\.rawValue).joined(separator: ", "))")
                    }
                }
                if ok {
                    if let t = ToolSet(list) { tools = t }
                    else if list.isEmpty { fail(e, "`tools` må ha minst én verdi") }
                    else { fail(e, "`tools` har dupliserte verdier") }
                }
            } else {
                fail(e, "`tools` må være en liste, fant \(describe(e.value))")
            }
        }

        // I1 + typestate
        var state: NodeState?
        if let status, let approved {
            state = NodeState(status: status, approved: approved)
            if state == nil {
                fail(raw[FrontmatterKey.approved.rawValue],
                     "I1: status `\(status.rawValue)` krever approved: true", rule: .i1)
            }
        }

        guard diags.isEmpty, let id, let title, let level, let state, let deps, let tools else {
            // Hvert manglende felt har gitt et brudd over; den tomme lista er bare et sikkerhetsnett.
            return .invalid(diags.isEmpty
                ? [Diagnostic(rule: .field, file: file, message: "F: noden mangler påkrevde felt")]
                : diags)
        }
        return .valid(PlanNode(id: id, title: title, level: level, state: state, dependsOn: deps, tools: tools))
    }

    private static func enumValue<E: RawRepresentable & CaseIterable>(
        _ raw: RawFrontmatter, _ key: FrontmatterKey, _ diags: inout [Diagnostic], file: String?, id: NodeID?
    ) -> E? where E.RawValue == String {
        guard let e = raw[key.rawValue] else { return nil }
        if case .string(let s) = e.value, let v = E(rawValue: s) { return v }
        let allowed = E.allCases.map(\.rawValue).joined(separator: " | ")
        diags.append(Diagnostic(rule: .field, file: file, node: id, line: e.line,
                                message: "`\(key.rawValue)` må være \(allowed), fant \(describe(e.value))"))
        return nil
    }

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
