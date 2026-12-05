import AppKit
import FateCore
import SwiftUI

/// FateMonitor: lett float/hide-monitor ved siden av Rex. Menylinje-ikon + flytende panel som
/// vises/skjules med ⌃⌥⌘F. Appen kjører som `.accessory` (ingen Dock-ikon) og tar ikke fokus fra Rex.
@main
struct FateMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(delegate: delegate, model: delegate.model)
        } label: {
            Image(systemName: delegate.model.menuBarSymbol)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = MonitorModel(store: RepoStore())
    private var panel: PanelController?
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let panel = PanelController(rootView: MonitorView(model: model, chooseRepo: { [weak self] in self?.chooseRepo() }))
        self.panel = panel
        hotKey = HotKey(keyCode: HotKey.defaultKeyCode, modifiers: HotKey.defaultModifiers) { [weak self] in
            self?.togglePanel()
        }
        if hotKey?.isRegistered != true {
            model.banner = "Hurtigtasten ⌃⌥⌘F kunne ikke registreres (brukt av en annen app?). Bruk menylinjen."
        }
        model.start()
        panel.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey?.unregister()
        model.stop()
    }

    func togglePanel() { panel?.toggle() }

    var isPanelVisible: Bool { panel?.isVisible ?? false }

    /// `.accessory`-apper er ikke aktive, så dialogen må hentes frem foran Rex før den åpnes.
    func chooseRepo() {
        NSApp.activate(ignoringOtherApps: true)
        if let url = RepoPicker.pick(startingAt: model.repo) {
            model.select(url)
            panel?.show()
        }
    }
}

/// Menyen bak menylinje-ikonet.
struct MenuContent: View {
    let delegate: AppDelegate
    let model: MonitorModel

    var body: some View {
        Button("Vis/skjul panel  (⌃⌥⌘F)") { delegate.togglePanel() }
        Divider()
        if let repo = model.repo {
            Text("Repo: \(repo.lastPathComponent)")
        }
        Button("Velg repo…") { delegate.chooseRepo() }
        let recent = model.recentRepos.filter { $0 != model.repo }
        if !recent.isEmpty {
            Menu("Nylige repoer") {
                ForEach(recent, id: \.self) { url in
                    Button(url.lastPathComponent) { model.select(url) }
                }
            }
        }
        Button("Last inn på nytt") { model.reload() }
        Divider()
        Button("Avslutt FateMonitor") { NSApp.terminate(nil) }
    }
}
