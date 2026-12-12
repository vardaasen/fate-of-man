/// Reglene for fate-innhold i kontrollen av et øyeblikksbilde (`docs/schema/content.md`).
///
/// CB-reglene i `fate gate` er ikke her. De bygges i noden «fate gate for innhold» (ADR-006).
public enum ContentRule: String, CaseIterable, Sendable, Hashable, Codable {
    case cl1 = "CL1"
    case cdSchema = "CD-*", cd1 = "CD1", cd2 = "CD2", cd3 = "CD3"
    case cfSchema = "CF-*", cf1 = "CF1", cf2 = "CF2", cf3 = "CF3", cf4 = "CF4"
    case ceSchema = "CE-*", ce1 = "CE1", ce2 = "CE2", ce3 = "CE3"
    case cg1 = "CG1", cg2 = "CG2", cg3 = "CG3"
    case ct1 = "CT1", ct2 = "CT2", ct3 = "CT3", ct4 = "CT4", ct5 = "CT5"
    case cp1 = "CP1"

    /// Gruppen regelen hører til, i rekkefølgen reglene sjekkes i.
    public var group: ContentRuleGroup {
        switch self {
        case .cl1: .cl
        case .cdSchema, .cd1, .cd2, .cd3: .cd
        case .cfSchema, .cf1, .cf2, .cf3, .cf4: .cf
        case .ceSchema, .ce1, .ce2, .ce3: .ce
        case .cg1, .cg2, .cg3: .cg
        case .ct1, .ct2, .ct3, .ct4, .ct5: .ct
        case .cp1: .cp
        }
    }
}

/// Gruppene i rekkefølgen fra «Rekkefølgen reglene sjekkes i».
public enum ContentRuleGroup: String, CaseIterable, Sendable, Hashable, Codable {
    case cl = "CL", cd = "CD", cf = "CF", ce = "CE", cg = "CG", ct = "CT", cp = "CP"

    public var rules: [ContentRule] { ContentRule.allCases.filter { $0.group == self } }
}

/// Ett regelbrudd i fate-innhold.
public struct ContentDiagnostic: Sendable, Hashable, Codable {
    public let rule: ContentRule
    /// Stien relativt til prosjektets rot, når bruddet gjelder én fil.
    public let file: String?
    /// Innholds-id-en, når den er kjent.
    public let id: String?
    /// Linjen i filen (frontmatter eller logg), når den er kjent.
    public let line: Int?
    public let message: String

    public init(rule: ContentRule, file: String? = nil, id: String? = nil, line: Int? = nil, message: String) {
        self.rule = rule
        self.file = file
        self.id = id
        self.line = line
        self.message = message
    }

    private enum CodingKeys: String, CodingKey { case rule, file, id, line, message }

    /// Tomme felt skrives som `null`, så Nushell får like kolonner i hver rad.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(rule, forKey: .rule)
        try c.encode(file, forKey: .file)
        try c.encode(id, forKey: .id)
        try c.encode(line, forKey: .line)
        try c.encode(message, forKey: .message)
    }
}
