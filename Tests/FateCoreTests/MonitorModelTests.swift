import Foundation
import Testing
@testable import FateCore
@testable import FateMonitor

/// FOM-19 Snitt 2 (F2): FateMonitor skal ikke slippe neste handling før planen er lastet på nytt.
/// Ellers bruker den avtrykket fra før skrivingen og blir avvist som `stale`, som `fate tui` allerede unngår.
@Suite("FateMonitor: busy og stale-vern", .serialized)
@MainActor
struct MonitorModelTests {
    /// Venter til `condition` er sann, uten å sove: hver runde gir hovedaktøren fra seg én gang.
    private func waitUntil(_ condition: () -> Bool, timeout: Duration = .seconds(10)) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() {
            if clock.now > deadline { return false }
            await Task.yield()
        }
        return true
    }

    @Test func busyStarTilInnlastingenEtterHandlingenErFerdig() async throws {
        let repo = try TempRepo()
        try repo.write("plan/01-a.md", planFile("A-1", status: "backlog", approved: false))
        let suite = "fate-monitor-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let model = MonitorModel(store: RepoStore(defaults: defaults))
        defer { model.stop() }
        model.select(repo.root)
        #expect(await waitUntil { model.snapshot != nil })

        let id = try #require(NodeID("A-1"))
        let path = try #require(model.snapshot?.graph?.path(id))
        model.perform(.approve, on: id)
        #expect(model.busy)

        #expect(await waitUntil { !model.busy })
        // Når neste handling slippes til, må avtrykket i visningen være det for fila slik den står nå.
        let onDisk = try String(contentsOfFile: path, encoding: .utf8)
        #expect(onDisk.contains("approved: true"))
        #expect(model.snapshot?.fingerprints[path] == FileFingerprint(text: onDisk))
        #expect(model.banner == nil)
    }

    /// Revisorens scenario: en innlasting som starter rett før handlingen, må ikke slippe `busy`
    /// mens skrivingen pågår.
    @Test func innlastingRettForHandlingenSlipperIkkeBusyForSkrivingenErFerdig() async throws {
        let repo = try TempRepo()
        try repo.write("plan/01-a.md", planFile("A-1", status: "backlog", approved: false))
        let suite = "fate-monitor-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let model = MonitorModel(store: RepoStore(defaults: defaults))
        defer { model.stop() }
        model.select(repo.root)
        #expect(await waitUntil { model.snapshot != nil })

        let id = try #require(NodeID("A-1"))
        let path = try #require(model.snapshot?.graph?.path(id))
        model.reload()
        model.perform(.approve, on: id)
        #expect(model.busy)

        #expect(await waitUntil { !model.busy })
        let onDisk = try String(contentsOfFile: path, encoding: .utf8)
        #expect(onDisk.contains("approved: true"))
        #expect(model.snapshot?.fingerprints[path] == FileFingerprint(text: onDisk))
    }
}
