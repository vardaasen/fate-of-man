import CoreServices
import Foundation

/// Live filovervåking av repo-roten med FSEvents. Hendelser samles med debounce, så en serie
/// endringer (for eksempel en `git checkout`) gir én `onChange`.
///
/// All tilstand berøres bare på `queue`: FSEvents leverer dit, `onChange` kjøres der, og
/// `stop()` må kalles der. FateMonitor bruker hovedkøen, og det gjør også `fate tui`.
public final class RepoWatcher: @unchecked Sendable {
    private let queue: DispatchQueue
    private let debounce: DispatchTimeInterval
    private let onChange: @Sendable () -> Void
    private var stream: FSEventStreamRef?
    private var pending: DispatchWorkItem?

    public init(root: URL, queue: DispatchQueue, debounce: DispatchTimeInterval = .milliseconds(300),
                onChange: @escaping @Sendable () -> Void) {
        self.queue = queue
        self.debounce = debounce
        self.onChange = onChange

        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, eventPaths, _, _ in
            guard let info else { return }
            let paths = (unsafeBitCast(eventPaths, to: NSArray.self) as? [String]) ?? []
            Unmanaged<RepoWatcher>.fromOpaque(info).takeUnretainedValue().received(paths)
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents
                                             | kFSEventStreamCreateFlagNoDefer)
        guard let stream = FSEventStreamCreate(nil, callback, &context, [root.path] as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.2, flags) else { return }
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    /// Må kalles (på `queue`) før watcheren slippes, siden strømmen peker på den uten å holde den.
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
