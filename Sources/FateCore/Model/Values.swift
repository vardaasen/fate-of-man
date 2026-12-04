// Validerte verdityper. Etter grensen (NodeValidator) finnes ingen løse strenger.

/// Plannivå (`level`).
public enum PlanLevel: String, CaseIterable, Sendable, Hashable, Codable {
    case strategic, tactical
}

/// Statustaggen slik den står i filen. Selve tilstanden modelleres av ``NodeState``.
public enum NodeStatus: String, CaseIterable, Sendable, Hashable, Codable {
    case backlog, active, paused, done

    /// I1: disse statusene krever `approved == true`.
    public var requiresApproval: Bool { self == .active || self == .done }
}

/// Kapabilitet en node trenger (`tools`).
public enum Tool: String, CaseIterable, Sendable, Hashable, Codable, Comparable {
    case read, edit, bash, web

    public static func < (a: Tool, b: Tool) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

/// Feltene i frontmatter. Alle er påkrevd, og ingen andre er tillatt.
public enum FrontmatterKey: String, CaseIterable, Sendable, Hashable {
    case id, title, level, status, approved
    case dependsOn = "depends_on"
    case tools
}

/// Node-id, for eksempel `FOM-04`.
public struct NodeID: Sendable, Hashable, Comparable, Codable, CustomStringConvertible {
    /// Samme mønster som `$defs.nodeId.pattern` i `plan-node.schema.json` (sjekket av SchemaDriftTests).
    public static let pattern = "^[A-Z][A-Z0-9]*-[0-9]+$"

    public let rawValue: String

    public init?(_ raw: String) {
        guard raw.range(of: Self.pattern, options: .regularExpression) != nil else { return nil }
        rawValue = raw
    }

    /// Tallet etter siste `-`, brukt av G5. `nil` bare ved overflyt.
    public var number: Int? {
        rawValue.split(separator: "-").last.flatMap { Int($0) }
    }

    public var description: String { rawValue }
    public static func < (a: NodeID, b: NodeID) -> Bool { a.rawValue < b.rawValue }

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let id = NodeID(raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "ugyldig node-id `\(raw)`"))
        }
        self = id
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
}

/// Streng med minst ett tegn (`title`).
public struct NonEmptyString: Sendable, Hashable, CustomStringConvertible {
    public let rawValue: String

    public init?(_ raw: String) {
        guard !raw.isEmpty else { return nil }
        rawValue = raw
    }

    public var description: String { rawValue }
}

/// `depends_on`: unike node-id-er i filens rekkefølge. Kan være tom.
public struct Dependencies: Sendable, Hashable, Sequence {
    public let ids: [NodeID]

    public init?(_ ids: [NodeID]) {
        guard Set(ids).count == ids.count else { return nil }
        self.ids = ids
    }

    public static let none = Dependencies(uncheckedIDs: [])
    private init(uncheckedIDs: [NodeID]) { ids = uncheckedIDs }

    public func makeIterator() -> IndexingIterator<[NodeID]> { ids.makeIterator() }
}

/// `tools`: minst én kapabilitet, alle unike.
public struct ToolSet: Sendable, Hashable {
    public let tools: [Tool]

    public init?(_ tools: [Tool]) {
        guard !tools.isEmpty, Set(tools).count == tools.count else { return nil }
        self.tools = tools
    }
}
