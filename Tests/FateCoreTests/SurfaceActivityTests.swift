import Testing
@testable import FateCore

/// FOM-19 Snitt 2: en handling er ikke ferdig før skrivingen og innlastingen etter den er ferdige.
/// Gjelder både FateMonitor (`MonitorModel`) og `fate tui` (`TUIApp`), som bruker samme type.
@Suite("SurfaceActivity: busy gjennom skriving og innlasting etter skriving")
struct SurfaceActivityTests {
    @Test func innlastingSomStartetForSkrivingenSlipperIkkeBusy() {
        var activity = SurfaceActivity()
        let early = activity.beginReload()       // FSEvents eller «Last inn på nytt» rett før handlingen
        let started = activity.beginWrite()
        #expect(started)
        let shown = activity.reloadFinished(generation: early)
        #expect(shown)                           // nyeste svar vises
        #expect(activity.isBusy)                 // men skrivingen pågår fortsatt
        let after = activity.finishWrite()
        #expect(activity.isBusy)
        let done = activity.reloadFinished(generation: after)
        #expect(done)
        #expect(!activity.isBusy)
    }

    @Test func innlastingSomStartetUnderSkrivingenSlipperIkkeBusy() {
        var activity = SurfaceActivity()
        _ = activity.beginWrite()
        let during = activity.beginReload()
        let shown = activity.reloadFinished(generation: during)
        #expect(shown)
        #expect(activity.isBusy)
        let after = activity.finishWrite()
        let done = activity.reloadFinished(generation: after)
        #expect(done)
        #expect(!activity.isBusy)
    }

    @Test func nyereInnlastingEtterSkrivingenSlipperBusy() {
        var activity = SurfaceActivity()
        _ = activity.beginWrite()
        let after = activity.finishWrite()
        let newer = activity.beginReload()       // FSEvents fra selve skrivingen
        let stale = activity.reloadFinished(generation: after)
        #expect(!stale)                          // utdatert svar forkastes
        #expect(activity.isBusy)
        let done = activity.reloadFinished(generation: newer)
        #expect(done)                            // leser fila etter skrivingen
        #expect(!activity.isBusy)
    }

    @Test func handlingAvvisesMensEnAnnenPagar() {
        var activity = SurfaceActivity()
        let first = activity.beginWrite()
        let second = activity.beginWrite()
        #expect(first)
        #expect(!second)
        let after = activity.finishWrite()
        _ = activity.reloadFinished(generation: after)
        let third = activity.beginWrite()
        #expect(third)
    }
}
