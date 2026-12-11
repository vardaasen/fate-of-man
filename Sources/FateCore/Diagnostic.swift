/// Reglene i `docs/schema/plan-node.md`.
public enum Rule: String, CaseIterable, Sendable, Hashable, Codable {
    /// Filregler for felt og verdier (JSON Schema).
    case field = "F"
    case i1 = "I1"
    case g1 = "G1", g2 = "G2", g3 = "G3", g4 = "G4", g5 = "G5"

    public static let fileRules: [Rule] = [.field, .i1]
    public static let graphRules: [Rule] = [.g1, .g2, .g3, .g4, .g5]
}

/// Ett regelbrudd.
public struct Diagnostic: Sendable, Hashable, Codable {
    public let rule: Rule
    public let file: String?
    public let node: NodeID?
    public let line: Int?
    public let message: String

    public init(rule: Rule, file: String? = nil, node: NodeID? = nil, line: Int? = nil, message: String) {
        self.rule = rule
        self.file = file
        self.node = node
        self.line = line
        self.message = message
    }

    private enum CodingKeys: String, CodingKey { case rule, file, node, line, message }

    /// Tomme felt skrives som `null`, så Nushell får like kolonner i hver rad.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(rule, forKey: .rule)
        try c.encode(file, forKey: .file)
        try c.encode(node, forKey: .node)
        try c.encode(line, forKey: .line)
        try c.encode(message, forKey: .message)
    }
}
