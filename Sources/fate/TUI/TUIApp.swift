import Darwin
import FateCore
import Foundation

/// `fate tui`: en kompakt, tastaturstyrt visning av planen for en smal Rex-pane. Alt kjører på
/// hovedkøen: stdin, signaler (SIGWINCH, SIGINT, SIGTERM, SIGHUP) og filovervåking leveres dit
/// som `DispatchSource`-er, og innlastingen gjøres i bakgrunnen.
@MainActor
final class TUIApp {
    private let root: URL
    private var state: TerminalScreenState
    private var snapshot: RepoSnapshot?
    private var loadError: String?
    private var generation = 0
    private var watcher: RepoWatcher?
    private var sources: [any DispatchSourceProtocol] = []
    private static var running: TUIApp?

    init(root: URL, ascii: Bool) {
        self.root = root
        state = TerminalScreenState(glyphs: ascii ? .plain : .unicode, repoName: root.lastPathComponent)
    }

    /// Starter TUI-en. Returnerer bare ved bruksfeil; `q` og signaler avslutter prosessen.
    nonisolated static func run(repo: String, ascii: Bool) -> Int32 {
        guard Terminal.isInteractive else {
            printError("fate: `tui` krever en interaktiv terminal (stdin og stdout må være en TTY)")
            return 2
        }
        let root = URL(fileURLWithPath: repo).standardizedFileURL
        guard FileSystemReader().kind(of: root.path(percentEncoded: false)) == .directory else {
            printError("fate: `\(repo)` er ikke en katalog")
            return 2
        }
        // `run` kalles fra toppnivåkoden i main.swift, altså på hovedtråden.
        // Instansen holdes av `running`; kildene og watcheren holder den bare svakt.
        MainActor.assumeIsolated {
            running = TUIApp(root: root, ascii: ascii)
            running?.start()
        }
        // Ikke `dispatchMain()`: den parkerer hovedtråden, og hovedkøen tømmes da av en
        // arbeidertråd, så `MainActor.assumeIsolated` slår ut. Run loopen tømmer den på hovedtråden.
        while true { RunLoop.main.run() }
    }

    private func start() {
        Terminal.enter()
        listen()
        watcher = RepoWatcher(root: root, queue: .main) { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
        draw()
        reload()
    }

    private func listen() {
        let input = DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: .main)
        input.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.readInput() }
        }
        input.resume()
        sources.append(input)

        for sig in [SIGWINCH, SIGINT, SIGTERM, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    if sig == SIGWINCH { self?.draw() } else { self?.quit(code: 128 + sig) }
                }
            }
            source.resume()
            sources.append(source)
        }
    }

    private func readInput() {
        var buffer = [UInt8](repeating: 0, count: 64)
        let n = buffer.withUnsafeMutableBytes { read(STDIN_FILENO, $0.baseAddress, $0.count) }
        if n < 0, errno == EINTR || errno == EAGAIN { return }
        // EOF eller lesefeil: terminalen er borte.
        guard n > 0 else { quit(code: 0) }
        for key in TerminalKey.decode(Array(buffer.prefix(n))) { handle(key) }
        draw()
    }

    private func handle(_ key: TerminalKey) {
        let list = snapshot?.graph.map { TerminalScreen.selectable(state.view, in: $0) } ?? []
        switch key {
        case .interrupt, .char("q"):
            quit(code: 0)
        case .down, .char("j"):
            state.selected = TerminalScreen.move(state.selected, by: 1, in: list)
        case .up, .char("k"):
            state.selected = TerminalScreen.move(state.selected, by: -1, in: list)
        case .char(let c):
            if let n = c.wholeNumberValue, let view = TerminalView(rawValue: n) {
                state.view = view
                normalizeSelection()
            }
        }
    }

    /// Laster repoet på nytt i bakgrunnen. Svar fra eldre innlastinger forkastes.
    private func reload() {
        generation += 1
        let current = generation
        let root = root
        DispatchQueue.global(qos: .userInitiated).async {
            let result = RepoSnapshot.load(root: root)
            // Appen lever til prosessen avslutter, så en sterk referanse er riktig her.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.loaded(result, generation: current) }
            }
        }
    }

    private func loaded(_ result: Result<RepoSnapshot, RepoLoadFailure>, generation: Int) {
        guard generation == self.generation else { return }
        switch result {
        case .success(let snap):
            snapshot = snap
            loadError = nil
        case .failure(let failure):
            snapshot = nil
            loadError = failure.message
        }
        normalizeSelection()
        draw()
    }

    private func normalizeSelection() {
        guard let graph = snapshot?.graph, state.view != .helse else { return }
        state.selected = TerminalScreen.normalize(state.selected, in: TerminalScreen.selectable(state.view, in: graph))
    }

    private func draw() {
        let (width, height) = Terminal.size()
        Terminal.draw(TerminalScreen.render(snapshot: snapshot, loadError: loadError, state: state,
                                            width: width, height: height))
    }

    private func quit(code: Int32) -> Never {
        watcher?.stop()
        Terminal.restore()
        exit(code)
    }
}
