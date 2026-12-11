import Foundation
import Testing
@testable import FateCore

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func increment() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
}

/// FOM-19 Snitt 2 (R5): watcheren leverer endringer, og en watcher som slippes uten `stop()`,
/// stopper selv og leverer ikke mer.
@Suite("RepoWatcher: start og levetid", .serialized)
struct RepoWatcherTests {
    private func waitUntil(_ condition: () -> Bool, timeout: Duration) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() {
            if clock.now > deadline { return false }
            try await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    @Test func levererEndringIRepoet() async throws {
        let repo = try TempRepo()
        let queue = DispatchQueue(label: "fate.test.watcher")
        let counter = Counter()
        let watcher = try RepoWatcher(root: repo.root, queue: queue, debounce: .milliseconds(50)) { counter.increment() }
        defer { queue.sync { watcher.stop() } }

        // Hendelser fra opprettelsen av temp-repoet kan komme først; mål mot verdien etterpå.
        try await Task.sleep(for: .milliseconds(500))
        let baseline = counter.value
        try repo.write("plan/01-a.md", planFile("A-1"))
        #expect(try await waitUntil({ counter.value > baseline }, timeout: .seconds(5)))
    }

    @Test func sluppetUtenStopLevererIkkeMer() async throws {
        let repo = try TempRepo()
        let queue = DispatchQueue(label: "fate.test.watcher")
        let counter = Counter()
        var watcher: RepoWatcher? = try RepoWatcher(root: repo.root, queue: queue, debounce: .milliseconds(50)) { counter.increment() }
        try await Task.sleep(for: .milliseconds(500))
        #expect(watcher != nil)
        watcher = nil
        let baseline = counter.value

        try repo.write("plan/01-a.md", planFile("A-1"))
        try await Task.sleep(for: .seconds(1))
        #expect(counter.value == baseline)
    }
}
