import FateCore
import Foundation
import Observation

/// Ett øyeblikksbilde av repoet: plan-sjekk, skanning og fingeravtrykk per plan-fil. Knappene
/// bruker avtrykkene, så en handling på en utdatert visning avvises (`stale`).
struct Snapshot: Sendable {
    let planDir: String
    let report: CheckReport
    let scan: Result<ScanReport, ScanError>
    let fingerprints: [String: FileFingerprint]

    var graph: PlanGraph? { report.graph }

    static func load(root: URL) -> Result<Snapshot, LoadFailure> {
        let planDir = root.appending(path: "plan").path(percentEncoded: false)
        let report: CheckReport
        do throws(ReadError) { report = try PlanChecker.check(at: planDir) }
        catch { return .failure(LoadFailure(message: "\(error.path): \(error.message)")) }

        var fingerprints: [String: FileFingerprint] = [:]
        for file in report.files {
            if let text = try? FileSystemReader().read(file.path) {
                fingerprints[file.path] = FileFingerprint(text: text)
            }
        }
        let scan: Result<ScanReport, ScanError>
        do throws(ScanError) { scan = .success(try Scanner.scan(root: root.path(percentEncoded: false))) }
        catch { scan = .failure(error) }
        return .success(Snapshot(planDir: planDir, report: report, scan: scan, fingerprints: fingerprints))
    }
}

struct LoadFailure: Error, Sendable { let message: String }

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
    private(set) var snapshot: Snapshot?
    private(set) var loadError: String?
    private(set) var recentRepos: [URL] = []
    private(set) var busy = false
    var banner: String?
    /// Node valgt i Hasse-grafen; vises i detaljkortet og markeres i den taktiske listen.
    var selected: NodeID?
    var tab: MonitorTab = .front

    @ObservationIgnored private let store: RepoStore
    @ObservationIgnored private var watcher: RepoWatcher?
    @ObservationIgnored private var generation = 0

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
        watcher = RepoWatcher(root: url) { [weak self] in self?.reload() }
        reload()
    }

    /// Laster repoet på nytt utenfor hovedtråden. Svar fra eldre innlastinger forkastes.
    func reload() {
        guard let repo else { return }
        generation += 1
        let current = generation
        Task {
            let result = await Task.detached { Snapshot.load(root: repo) }.value
            guard current == generation, repo == self.repo else { return }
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
        guard !busy, let snap = snapshot, let path = snap.graph?.path(id), let fingerprint = snap.fingerprints[path] else { return }
        busy = true
        let planDir = snap.planDir
        Task {
            let result = await Task.detached { () -> Result<PlanWriteResult, PlanWriteError> in
                do throws(PlanWriteError) {
                    return .success(try PlanWriter.apply(action, to: id, planDir: planDir, expecting: fingerprint))
                } catch {
                    return .failure(error)
                }
            }.value
            busy = false
            switch result {
            case .success: banner = nil
            case .failure(let error): banner = error.userMessage
            }
            reload()
        }
    }
}

extension HumanAction {
    var label: String {
        switch self {
        case .approve: "Godkjenn"
        case .pause: "Pause"
        case .resume: "Gjenoppta"
        case .revoke: "Tilbakekall"
        }
    }
}

extension PlanWriteError {
    var userMessage: String {
        switch self {
        case .read(let e): "Kunne ikke lese \(e.path): \(e.message)"
        case .planInvalid(let d): "Planen har \(d.count) regelbrudd, så ingenting ble skrevet. Kjør `fate check`."
        case .nodeMissing(let id): "\(id) finnes ikke lenger i planen."
        case .stale: "Filen er endret på disk siden visningen ble lastet. Lastet på nytt – prøv igjen."
        case .notEligible(let id): "\(id) er ikke Eligible, så den kan ikke gjenopptas."
        case .transition(let e): "Overgangen er ikke tillatt: \(e)"
        case .patch(let m): "Frontmatter kunne ikke endres trygt: \(m)"
        case .graph(let d): "Endringen ville brutt grafreglene: \(d.map(\.message).joined(separator: "; "))"
        case .write(let e): "Skrivingen feilet (\(e.path)): \(e.message)"
        }
    }
}
