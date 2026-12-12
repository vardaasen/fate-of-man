/// Avspillingen av en logg mot innholdsfilen: CT1–CT5, projeksjonen, den effektive verdien og
/// lesetiden («Projeksjon, effektiv verdi og tilbakegang» i `docs/schema/content.md`).
struct ContentReplay {
    let type: ContentType
    let events: [ContentEvent]
    /// Avtrykket av `fate_text` nå.
    let current: TextHash
    /// Den normaliserte `fate_text` nå, for lesetiden.
    let normalized: [UInt8]

    /// Den effektive verdien av et felt. `skipped` betyr et felt av slaget `computed` ved et
    /// annet avtrykk enn teksten nå: et krav på det regnes som oppfylt (CT3).
    enum Effective: Equatable {
        case value(ContentValue?)
        case skipped
    }

    /// Den siste hendelsen som satte feltet. `create` setter `state` og feltet i `create.actor_field`.
    func lastSetter(_ prior: ArraySlice<ContentEvent>, _ field: String) -> ContentEvent? {
        prior.last { e in
            switch e.action {
            case .set: e.field == field
            case .create: field == "state" || type.create.actorField?.field == field
            }
        }
    }

    /// Verdien hendelsen gir feltet.
    func value(of e: ContentEvent, for field: String) -> ContentValue {
        if e.action == .create, field != "state", let af = type.create.actorField, af.field == field {
            return .string(af.values[e.actor] ?? "")
        }
        return e.value
    }

    func effective(_ prior: ArraySlice<ContentEvent>, _ field: String, at hash: TextHash) -> Effective {
        guard let spec = type.fields[field] else { return .value(nil) }
        switch spec {
        case .computed(let from):
            guard hash == current else { return .skipped }
            guard case .value(.int(let target)?) = effective(prior, from, at: hash) else { return .value(nil) }
            return .value(.string(readingTime(target: target)))
        case .plain, .edge:
            return .value(nil)
        default:
            break
        }
        guard let e = lastSetter(prior, field) else {
            switch spec {
            case .control(_, let reset, _): return .value(.string(reset))
            case .accepted: return .value(.list([]))
            default: return .value(nil)
            }
        }
        let v = value(of: e, for: field)
        if case .value = spec { return .value(v) }
        if e.textHash == hash { return .value(v) }
        switch spec {
        case .state:
            if case .string(let s) = v { return .value(.string(type.regress[s] ?? s)) }
            return .value(v)
        case .control(_, let reset, _): return .value(.string(reset))
        default: return .value(.list([]))
        }
    }

    /// `innenfor`, `under` eller `over` for målet i minutter, regnet i heltall.
    func readingTime(target: Int) -> String {
        guard let reading = type.reading else { return "innenfor" }
        let n = FateText.words(normalized)
        let w = reading.wordsPerMinute, p = reading.tolerancePercent
        // Målet kommer fra loggen og `w` fra deklarasjonen, så produktene kan bli større enn `Int`.
        // Alle faktorene er ≥ 0, og et produkt som ikke får plass, er større enn `n · 100`.
        let words = Self.product([n, 100])
        let lower = Self.product([target, w, 100 - p])
        let upper = Self.product([target, w, 100 + p])
        if Self.less(words, lower) { return "under" }
        if !Self.less(upper, words) { return "innenfor" }
        return "over"
    }

    /// Produktet av ikke-negative heltall, eller `nil` når det ikke får plass i `Int`.
    static func product(_ factors: [Int]) -> Int? {
        if factors.contains(0) { return 0 }
        var result = 1
        for f in factors {
            let (r, overflow) = result.multipliedReportingOverflow(by: f)
            if overflow { return nil }
            result = r
        }
        return result
    }

    /// `a < b`, der `nil` er større enn alle heltall.
    static func less(_ a: Int?, _ b: Int?) -> Bool {
        switch (a, b) {
        case (let a?, let b?): a < b
        case (_?, nil): true
        case (nil, _): false
        }
    }

    func satisfied(_ clause: [ContentRequirement], _ prior: ArraySlice<ContentEvent>, at hash: TextHash) -> Bool {
        clause.contains { leg in
            switch leg {
            case .field(let f, let values):
                switch effective(prior, f, at: hash) {
                case .skipped: return true
                case .value(.string(let s)?): return values.contains(s)
                case .value: return false
                }
            case .accepted(let f):
                if case .value(.list(let accepted)?) = effective(prior, "accepted", at: hash) { return accepted.contains(f) }
                return false
            }
        }
    }

    /// CT1–CT5, med én diagnose per hendelse som bryter en regel.
    func check(file: String, id: String) -> [ContentDiagnostic] {
        var out: [ContentDiagnostic] = []
        guard !events.isEmpty else {
            return [ContentDiagnostic(rule: .ct1, file: file, id: id, message: "loggen er tom; den første hendelsen må være create")]
        }
        for (i, e) in events.enumerated() {
            func add(_ rule: ContentRule, _ message: String) {
                out.append(ContentDiagnostic(rule: rule, file: file, id: e.id, line: e.line, message: message))
            }
            let prior = events[..<i]
            if (i == 0) != (e.action == .create) {
                add(.ct1, i == 0 ? "den første hendelsen er ikke create" : "loggen har mer enn én create")
                continue
            }
            if e.action == .create {
                if !type.create.writers.contains(e.actor) { add(.ct4, "\(e.actor.rawValue) står ikke i create.writers") }
                if case .string(let s) = e.value, !type.create.states.contains(s) {
                    add(.ct2, "innholdet kan ikke opprettes i `\(s)` (create.states)")
                }
                continue
            }
            guard let name = e.field, let spec = type.fields[name], let writers = spec.writers else {
                add(.ct4, "`\(e.field ?? "")` er ikke et felt som settes med en hendelse")
                continue
            }
            guard writers.contains(e.actor) else {
                add(.ct4, "\(e.actor.rawValue) står ikke i writers for `\(name)`")
                continue
            }
            guard spec.accepts(e.value, in: type) else {
                add(.ct5, "`\(e.value.display)` er ikke en gyldig verdi for `\(name)`")
                continue
            }
            guard case .state = spec, case .string(let to) = e.value,
                  case .value(.string(let from)?) = effective(prior, "state", at: e.textHash) else { continue }
            let step = type.forward.first { $0.from == from && $0.to == to }
            let earlier = type.backward == .anyEarlier
                && (type.states.firstIndex(of: to) ?? .max) < (type.states.firstIndex(of: from) ?? .min)
            if let step {
                for clause in step.requires where !satisfied(clause, prior, at: e.textHash) {
                    add(.ct3, "kravet \(describe(clause)) for \(from) → \(to) er ikke oppfylt")
                }
            } else if !earlier {
                add(.ct2, "\(from) → \(to) er ikke en lovlig overgang")
            }
        }
        return out
    }

    func describe(_ clause: [ContentRequirement]) -> String {
        clause.map { leg in
            switch leg {
            case .field(let f, let values): "\(f) i [\(values.joined(separator: ", "))]"
            case .accepted(let f): "accepted har \(f)"
            }
        }.joined(separator: " eller ")
    }

    // MARK: Projeksjonen

    /// Projeksjonen av loggen for feltene av slaget `state`, `value`, `control` og `accepted`.
    /// Et felt uten hendelse er `reset` for `control`, tom liste for `accepted` og ellers uten verdi.
    var projection: [String: ContentValue] {
        var out: [String: ContentValue] = [:]
        for name in type.fieldNames {
            guard let spec = type.fields[name], spec.kind.isProjected else { continue }
            if let e = lastSetter(events[...], name) {
                out[name] = value(of: e, for: name)
            } else if case .control(_, let reset, _) = spec {
                out[name] = .string(reset)
            } else if case .accepted = spec {
                out[name] = .list([])
            }
        }
        return out
    }

    /// Feltene av slaget `state`, `control` og `accepted` der den siste hendelsen har et annet
    /// avtrykk enn teksten nå, sortert etter navn.
    var stale: [String] {
        type.fieldNames.filter { name in
            guard let kind = type.fields[name]?.kind, [.state, .control, .accepted].contains(kind),
                  let e = lastSetter(events[...], name) else { return false }
            return e.textHash != current
        }
    }

    func effectiveNow(_ field: String) -> String? {
        if case .value(.string(let s)?) = effective(events[...], field, at: current) { return s }
        return nil
    }
}
