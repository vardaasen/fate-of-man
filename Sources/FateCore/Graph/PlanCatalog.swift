/// Noder fra én plan-katalog som hver for seg har bestått filreglene (F, I1), men som ennå
/// ikke er sjekket mot grafreglene. Bare ``PlanGraph`` gir tilgang til Hasse-kanter og front.
public struct PlanCatalog: Sendable, Hashable {
    public struct Entry: Sendable, Hashable {
        /// Stien slik den vises til brukeren.
        public let path: String
        public let node: PlanNode

        public init(path: String, node: PlanNode) {
            self.path = path
            self.node = node
        }

        /// Filnavnet (siste stikomponent), brukt av G5.
        public var fileName: Substring {
            path.split(separator: "/", omittingEmptySubsequences: false).last ?? Substring(path)
        }
    }

    public let entries: [Entry]

    public init(entries: [Entry]) {
        self.entries = entries
    }
}
