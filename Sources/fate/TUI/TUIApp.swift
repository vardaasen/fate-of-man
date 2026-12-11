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
    private var activity = SurfaceActivity()
    private var watcher: RepoWatcher?
    private var signals: [Int32: any DispatchSourceSignal] = [:]
    private var input: (any DispatchSourceRead)?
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
        startWatcher()
        draw()
        reload()
    }

    private func startWatcher() {
        do throws(RepoWatcherError) {
            watcher = try RepoWatcher(root: root, queue: .main) { [weak self] in
                MainActor.assumeIsolated { self?.reload() }
            }
        } catch {
            watcher = nil
            state.status = TerminalStatus(error.message + " (planen lastes bare ved oppstart og etter handlinger)", isError: true)
        }
    }

    private func listen() {
        let input = DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: .main)
        input.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.readInput() }
        }
        input.resume()
        self.input = input

        for sig in [SIGWINCH, SIGINT, SIGTERM, SIGHUP] { installSignal(sig) }
    }

    /// Signalet ignoreres av prosessen og leveres i stedet som `DispatchSource` på hovedkøen.
    private func installSignal(_ sig: Int32) {
        signal(sig, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                if sig == SIGWINCH { self?.draw() } else { self?.quit(code: 128 + sig) }
            }
        }
        source.resume()
        signals[sig] = source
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
        guard let command = TerminalCommand.command(for: key) else { return }
        // En kvittering eller feil står til neste tast.
        state.status = nil
        let list = snapshot?.graph.map { TerminalScreen.selectable(state.view, in: $0) } ?? []
        switch command {
        case .quit:
            quit(code: 0)
        case .move(let delta) where state.view == .helse:
            let (width, height) = Terminal.size()
            state.scroll = TerminalScreen.clampScroll(state.scroll + delta, snapshot: snapshot, loadError: loadError,
                                                      state: state, width: width, height: height)
        case .move(let delta):
            state.selected = TerminalScreen.move(state.selected, by: delta, in: list)
        case .view(let view):
            state.view = view
            normalizeSelection()
        case .act(let action):
            perform(action)
        case .edit:
            edit()
        }
    }

    /// Utfører en menneskehandling på valgt node med avtrykket fra visningen (stale-vern), som
    /// `MonitorModel.perform` i FateMonitor. En handling som ikke er lovlig nå, skriver ingenting.
    private func perform(_ action: HumanAction) {
        guard !activity.isBusy else {
            state.status = TerminalStatus("Venter på at planen lastes på nytt – prøv igjen", isError: true)
            return
        }
        guard state.view != .helse, let snap = snapshot, let graph = snap.graph,
              let id = state.selected, let path = graph.path(id), let fingerprint = snap.fingerprints[path] else { return }
        guard graph.availableActions(for: id).contains(action) else {
            state.status = TerminalStatus("\(action.label) er ikke lovlig for \(id) nå", isError: true)
            return
        }
        guard activity.beginWrite() else { return }
        let planDir = snap.planDir
        DispatchQueue.global(qos: .userInitiated).async {
            let result: Result<PlanWriteResult, PlanWriteError>
            do throws(PlanWriteError) {
                result = .success(try PlanWriter.apply(action, to: id, planDir: planDir, expecting: fingerprint))
            } catch {
                result = .failure(error)
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.performed(action, on: id, result) }
            }
        }
    }

    /// Handlingen står som pågående til innlastingen etter skrivingen er ferdig (`SurfaceActivity`).
    /// Ellers ville neste handling bruke det gamle avtrykket og bli avvist som `stale`.
    private func performed(_ action: HumanAction, on id: NodeID, _ result: Result<PlanWriteResult, PlanWriteError>) {
        switch result {
        case .success(let written):
            state.status = TerminalStatus("\(id): \(action.label) – nå \(written.node.state.status.rawValue)", isError: false)
        case .failure(let error):
            state.status = TerminalStatus(error.userMessage, isError: true)
        }
        load(generation: activity.finishWrite())
        draw()
    }

    /// Åpner valgt nodefil i editoren (`VISUAL` → `EDITOR` → `vi`). Terminalen gis helt tilbake
    /// mens editoren kjører: stdin og watcheren settes på pause, raw mode og alternativ skjerm
    /// slås av. Etterpå settes alt på igjen, og planen lastes på nytt.
    private func edit() {
        guard state.view != .helse, let id = state.selected, let path = snapshot?.graph?.path(id) else { return }
        let editor = EditorChoice.resolve(ProcessInfo.processInfo.environment)

        input?.suspend()
        // Ctrl-C går til hele forgrunnsgruppen, også TUI-en. Mens editoren kjører, er det
        // editorens: uten kilde forkaster kjernen signalet (SIG_IGN), så TUI-en ikke avslutter.
        signals.removeValue(forKey: SIGINT)?.cancel()
        watcher?.stop()
        watcher = nil
        Terminal.restore()

        let code = Editor.run(EditorChoice.shellArguments(editor: editor, file: path))

        Terminal.enter()
        installSignal(SIGINT)
        input?.resume()
        startWatcher()
        if let code, code != 0 {
            state.status = TerminalStatus("Editoren (\(editor)) avsluttet med kode \(code)", isError: true)
        } else if code == nil {
            state.status = TerminalStatus("Kunne ikke starte editoren (\(editor))", isError: true)
        }
        reload()
    }

    /// Laster repoet på nytt i bakgrunnen. Svar fra eldre innlastinger forkastes.
    private func reload() {
        load(generation: activity.beginReload())
    }

    private func load(generation current: Int) {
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
        guard activity.reloadFinished(generation: generation) else { return }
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
