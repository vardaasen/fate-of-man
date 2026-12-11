import CoreServices
import Foundation

/// Watcheren kunne ikke starte; flaten må si fra at live-oppdatering er av.
public struct RepoWatcherError: Error, Sendable, Hashable {
    public let path: String
    public var message: String { "live-oppdatering er av: kunne ikke overvåke \(path)" }
}

/// Live filovervåking av repo-roten med FSEvents. Hendelser samles med debounce, så en serie
/// endringer (for eksempel en `git checkout`) gir én `onChange`.
///
/// All tilstand berøres bare på `queue`: FSEvents leverer dit, `onChange` kjøres der, og
/// `stop()` må kalles der. FateMonitor bruker hovedkøen, og det gjør også `fate tui`.
/// Strømmen stoppes også i `deinit`, så en watcher som slippes uten `stop()`, leverer ikke mer.
public final class RepoWatcher: @unchecked Sendable {
    /// Det strømmen peker på. Strømmen holder mottakeren (retain/release i konteksten), og
    /// mottakeren holder watcheren svakt, så en hendelse etter `deinit` treffer ingenting.
    /// `watcher` settes bare i `init`, før strømmen finnes, og leses deretter bare på `queue`.
    private final class Receiver: @unchecked Sendable {
        weak var watcher: RepoWatcher?
        init(watcher: RepoWatcher) { self.watcher = watcher }
    }

    private let queue: DispatchQueue
    private let debounce: DispatchTimeInterval
    private let onChange: @Sendable () -> Void
    private var stream: FSEventStreamRef?
    private var pending: DispatchWorkItem?

    public init(root: URL, queue: DispatchQueue, debounce: DispatchTimeInterval = .milliseconds(300),
                onChange: @escaping @Sendable () -> Void) throws(RepoWatcherError) {
        self.queue = queue
        self.debounce = debounce
        self.onChange = onChange

        // Alle lagrede egenskaper har verdi (`stream` og `pending` er nil), så `self` kan gis
        // videre her: mottakeren er ferdig før FSEvents kan levere noe til `queue`.
        let receiver = Receiver(watcher: self)
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(receiver).toOpaque(),
            retain: { info in
                guard let info else { return nil }
                _ = Unmanaged<Receiver>.fromOpaque(info).retain()
                return info
            },
            release: { info in
                guard let info else { return }
                Unmanaged<Receiver>.fromOpaque(info).release()
            },
            copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, eventPaths, _, _ in
            guard let info else { return }
            let paths = (unsafeBitCast(eventPaths, to: NSArray.self) as? [String]) ?? []
            Unmanaged<Receiver>.fromOpaque(info).takeUnretainedValue().watcher?.received(paths)
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents
                                             | kFSEventStreamCreateFlagNoDefer)
        let path = root.path(percentEncoded: false)
        guard let stream = FSEventStreamCreate(nil, callback, &context, [path] as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.2, flags) else {
            throw RepoWatcherError(path: path)
        }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, queue)
        // Ingen skriving til `self` etter at strømmen er startet: hendelser kan da alt gå på `queue`.
        guard FSEventStreamStart(stream) else {
            self.stream = nil
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            throw RepoWatcherError(path: path)
        }
    }

    deinit {
        stop()
    }

    /// Stopper strømmen og en ventende `onChange`. Kalles på `queue`; trygt å kalle flere ganger.
    public func stop() {
        pending?.cancel()
        pending = nil
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    private func received(_ paths: [String]) {
        guard paths.contains(where: Self.isRelevant) else { return }
        pending?.cancel()
        let item = DispatchWorkItem { [onChange] in onChange() }
        pending = item
        queue.asyncAfter(deadline: .now() + debounce, execute: item)
    }

    /// Byggeprodukter, git-objekter og temp-filer fra den atomiske skrivingen gir ingen innlasting.
    public static func isRelevant(_ path: String) -> Bool {
        let ignored = ["/.build/", "/.git/objects/", "/.git/logs/", "/.swiftpm/"]
        return !ignored.contains(where: path.contains) && !path.hasSuffix(".tmp")
    }
}
