import Foundation
import Testing
@testable import FateCore

/// Leser som gir neste versjon av en fil for hver lesing, slik det ser ut når fila skrives om
/// mellom to lesinger. Alt annet går til filsystemet.
private final class ChangingReader: RepoReader, @unchecked Sendable {
    let path: String
    let versions: [String]
    private let lock = NSLock()
    private var reads = 0

    init(path: String, versions: [String]) {
        self.path = path
        self.versions = versions
    }

    func kind(of path: String) -> PathKind { FileSystemReader().kind(of: path) }
    func list(_ directory: String) throws(ReadError) -> [String] { try FileSystemReader().list(directory) }
    func isExecutable(_ path: String) -> Bool { FileSystemReader().isExecutable(path) }

    func read(_ path: String) throws(ReadError) -> String {
        guard path == self.path else { return try FileSystemReader().read(path) }
        let index = lock.withLock {
            defer { reads += 1 }
            return min(reads, versions.count - 1)
        }
        return versions[index]
    }
}

/// FOM-19 Snitt 2 (R4): avtrykket skal høre til den teksten som ble validert og vises.
@Suite("RepoSnapshot: avtrykk av de validerte bytene")
struct RepoSnapshotTests {
    @Test func avtrykketTilhorerTekstenSomBleValidert() throws {
        let repo = try TempRepo()
        let before = planFile("A-1", status: "backlog", approved: false)
        let after = planFile("A-1", status: "backlog", approved: true)
        try repo.write("plan/01-a.md", before)
        let path = repo.root.appending(path: "plan/01-a.md").path(percentEncoded: false)

        let snapshot = try RepoSnapshot.load(root: repo.root, reader: ChangingReader(path: path, versions: [before, after])).get()
        let node = try #require(snapshot.report.files.first?.node)
        #expect(node.state.approved == false)
        // Visningen viser `before`; en handling på den må avvises hvis fila nå er `after`.
        #expect(snapshot.fingerprints[path] == FileFingerprint(text: before))
    }
}
