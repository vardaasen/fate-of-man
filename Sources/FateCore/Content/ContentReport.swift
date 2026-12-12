/// Én innholdsfil i rapporten.
public struct ContentFileResult: Sendable, Hashable {
    public let path: String
    /// Id-en fra frontmatter, når den følger `content-frontmatter.schema.json`.
    public let id: String?
    public let type: String
    /// Projeksjonen av `state` fra loggen. Satt når filen og loggen består.
    public let state: String?
    /// Den effektive tilstanden ved avtrykket av `fate_text` nå.
    public let effectiveState: String?
    /// Verdien av feltet av slaget `computed`, eller `nil` når målet mangler eller typen ikke har et.
    public let readingTime: String?
    /// Feltene av slaget `state`, `control` og `accepted` der den siste hendelsen har et annet
    /// avtrykk enn `fate_text` nå, sortert etter navn.
    public let stale: [String]
    public let ok: Bool

    public init(path: String, id: String?, type: String, state: String?, effectiveState: String?,
                readingTime: String?, stale: [String], ok: Bool) {
        self.path = path
        self.id = id
        self.type = type
        self.state = state
        self.effectiveState = effectiveState
        self.readingTime = readingTime
        self.stale = stale
        self.ok = ok
    }
}

/// Kanten *a* → *b*: *b* har *a* i et felt av slaget `edge`.
public struct ContentEdge: Sendable, Hashable, Comparable {
    public let from: String
    public let to: String

    public init(from: String, to: String) {
        self.from = from
        self.to = to
    }

    public static func < (a: ContentEdge, b: ContentEdge) -> Bool {
        (a.from, a.to) < (b.from, b.to)
    }
}

/// Resultatet av kontrollen av et øyeblikksbilde av fate-innhold.
public struct ContentReport: Sendable, Hashable {
    public let diagnostics: [ContentDiagnostic]
    public let files: [ContentFileResult]
    /// Kantene mellom innholdsfiler som består CF, sortert.
    public let edges: [ContentEdge]
    /// Id-ene uten kanter i noen retning, blant filene der filen og loggen består, sortert.
    public let standalone: [String]
    /// Gruppene som ble sjekket, i rekkefølge.
    public let groupsChecked: [ContentRuleGroup]

    public init(diagnostics: [ContentDiagnostic], files: [ContentFileResult], edges: [ContentEdge],
                standalone: [String], groupsChecked: [ContentRuleGroup]) {
        self.diagnostics = diagnostics
        self.files = files
        self.edges = edges
        self.standalone = standalone
        self.groupsChecked = groupsChecked
    }

    public var rulesChecked: [ContentRule] { groupsChecked.flatMap(\.rules) }
    public var rulesSkipped: [ContentRule] { ContentRule.allCases.filter { !groupsChecked.contains($0.group) } }
    public var ok: Bool { diagnostics.isEmpty }
}
