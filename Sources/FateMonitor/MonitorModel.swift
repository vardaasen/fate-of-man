import FateCore
import Foundation
import Observation

/// Fanene i panelet. `front` er standard, så handlingene er synlige uten å scrolle.
enum MonitorTab: String, CaseIterable, Hashable {
    case front = "Front"
    case graf = "Graf"
    case helse = "Helse"
}

@Observable
@MainActor
final class MonitorModel {
    private(set) var repo: URL?
    private(set) var snapshot: RepoSnapshot?
    private(set) var loadError: String?
    private(set) var recentRepos: [URL] = []
    /// Sann mens en handling ikke kan starte (se `SurfaceActivity`).
    var busy: Bool { activity.isBusy }
    var banner: String?
    /// Node valgt i Hasse-grafen; vises i detaljkortet og markeres i den taktiske listen.
    var selected: NodeID?
    var tab: MonitorTab = .front

    @ObservationIgnored private let store: RepoStore
    @ObservationIgnored private var watcher: RepoWatcher?
    private var activity = SurfaceActivity()

    init(store: RepoStore) { self.store = store }

    var menuBarSymbol: String {
        guard repo != nil else { return "circle.dashed" }
        if loadError != nil || (snapshot != nil && snapshot?.graph == nil) { return "exclamationmark.triangle" }
        // Samlet helse: skanningen (L1–L5, kontraktsdrift, Avoid-termer) må være OK.
        if case .success(let scan)? = snapshot?.scan, !scan.ok { return "exclamationmark.circle" }
        if case .failure? = snapshot?.scan { return "exclamationmark.circle" }
        return "point.3.connected.trianglepath.dotted"
    }

    func start() {
        recentRepos = store.recent
        if let url = store.initialRepo() { open(url) }
    }

    func stop() {
        watcher?.stop()
        watcher = nil
    }

    /// Bytter repo og husker valget i lokal app-tilstand.
    func select(_ url: URL) {
        store.remember(url)
        recentRepos = store.recent
        banner = nil
        open(url)
    }

    private func open(_ url: URL) {
        watcher?.stop()
        repo = url
        snapshot = nil
        selected = nil
        loadError = nil
        do throws(RepoWatcherError) {
            watcher = try RepoWatcher(root: url, queue: .main) { [weak self] in
                MainActor.assumeIsolated { self?.reload() }
            }
        } catch {
            watcher = nil
            banner = error.message
        }
        reload()
    }

    /// Laster repoet på nytt utenfor hovedtråden. Svar fra eldre innlastinger forkastes.
    func reload() {
        load(generation: activity.beginReload())
    }

    /// Laster for `generation` og viser svaret bare hvis det er det nyeste (`SurfaceActivity`).
    private func load(generation current: Int) {
        guard let repo else { return }
        Task {
            let result = await Task.detached { RepoSnapshot.load(root: repo) }.value
            guard repo == self.repo, activity.reloadFinished(generation: current) else { return }
            switch result {
            case .success(let snap):
                snapshot = snap
                loadError = nil
            case .failure(let failure):
                snapshot = nil
                loadError = failure.message
            }
        }
    }

    /// Utfører en menneskehandling og skriver filen atomisk. Bruker avtrykket fra visningen.
    func perform(_ action: HumanAction, on id: NodeID) {
        guard !busy, let snap = snapshot, let path = snap.graph?.path(id), let fingerprint = snap.fingerprints[path],
              activity.beginWrite() else { return }
        let planDir = snap.planDir
        Task {
            let result = await Task.detached { () -> Result<PlanWriteResult, PlanWriteError> in
                do throws(PlanWriteError) {
                    return .success(try PlanWriter.apply(action, to: id, planDir: planDir, expecting: fingerprint))
                } catch {
                    return .failure(error)
                }
            }.value
            switch result {
            case .success: banner = nil
            case .failure(let error): banner = error.userMessage
            }
            load(generation: activity.finishWrite())
        }
    }
}
