import CoreServices
import Foundation

/// Live filovervåking av repo-roten med FSEvents. Hendelser samles med debounce, så en serie
/// endringer (for eksempel en `git checkout`) gir én innlasting.
@MainActor
final class RepoWatcher {
    private var stream: FSEventStreamRef?
    private var pending: Task<Void, Never>?
    private let debounce: Duration
    private let onChange: @MainActor () -> Void

    init(root: URL, debounce: Duration = .milliseconds(300), onChange: @escaping @MainActor () -> Void) {
        self.debounce = debounce
        self.onChange = onChange

        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, eventPaths, _, _ in
            guard let info else { return }
            let paths = (unsafeBitCast(eventPaths, to: NSArray.self) as? [String]) ?? []
            // Strømmen leveres på hovedkøen (se FSEventStreamSetDispatchQueue under).
            MainActor.assumeIsolated {
                Unmanaged<RepoWatcher>.fromOpaque(info).takeUnretainedValue().received(paths)
            }
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents
                                             | kFSEventStreamCreateFlagNoDefer)
        guard let stream = FSEventStreamCreate(nil, callback, &context, [root.path] as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.2, flags) else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    /// Må kalles før watcheren slippes, siden strømmen peker på den uten å holde den.
    func stop() {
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
        pending = Task { [debounce, onChange] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            onChange()
        }
    }

    /// Byggeprodukter, git-objekter og temp-filer fra den atomiske skrivingen gir ingen innlasting.
    static func isRelevant(_ path: String) -> Bool {
        let ignored = ["/.build/", "/.git/objects/", "/.git/logs/", "/.swiftpm/"]
        return !ignored.contains(where: path.contains) && !path.hasSuffix(".tmp")
    }
}
