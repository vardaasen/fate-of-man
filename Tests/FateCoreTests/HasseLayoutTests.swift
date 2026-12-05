import Foundation
import Testing
@testable import FateCore

@Suite("HasseLayout: rang og rad")
struct HasseLayoutTests {
    typealias P = HasseLayout.Position

    @Test func diamanten() throws {
        let report = try PlanChecker.check(at: examplesDir.appending(path: "valid/graph-diamond").path(percentEncoded: false))
        let layout = HasseLayout(try #require(report.graph))
        #expect(layout.ranks == [ids(["DIA-1"]), ids(["DIA-2", "DIA-3"]), ids(["DIA-4"])])
        #expect(layout.positions[NodeID("DIA-3")!] == P(rank: 1, row: 1))
        #expect(layout.width == 2)
    }

    /// Rangen er lengste sti, ikke korteste: C avhenger av både A og B (A → B), så C havner under B.
    @Test func lengsteStiOgFrieNoder() throws {
        let g = try graph([
            "1-a.md": planFile("X-1", status: "done", approved: true),
            "2-b.md": planFile("X-2", deps: ["X-1"]),
            "3-c.md": planFile("X-3", deps: ["X-1", "X-2"]),
            "4-d.md": planFile("X-4"),
        ])
        let layout = HasseLayout(g)
        #expect(layout.ranks == [ids(["X-1", "X-4"]), ids(["X-2"]), ids(["X-3"])])
        for edge in g.hasseEdges {
            #expect(layout.positions[edge.from]!.rank < layout.positions[edge.to]!.rank)
        }
    }

    @Test func alleNoderFårPlassIDettePlanen() throws {
        let report = try PlanChecker.check(at: repoRoot.appending(path: "plan").path(percentEncoded: false))
        let g = try #require(report.graph)
        let layout = HasseLayout(g)
        #expect(Set(layout.positions.keys) == Set(g.order))
        #expect(layout.ranks.flatMap { $0 }.count == g.order.count)
        #expect(layout.positions[NodeID("FOM-00")!] == P(rank: 0, row: 0))
    }
}
