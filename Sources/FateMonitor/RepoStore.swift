import AppKit
import Foundation

/// Valgt repo og nylige repoer i lokal app-tilstand (UserDefaults). Stier skrives aldri til repoet.
@MainActor
struct RepoStore {
    private let defaults: UserDefaults
    private let selectedKey = "FateMonitor.selectedRepo"
    private let recentKey = "FateMonitor.recentRepos"
    private let maxRecent = 6

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// Lagret repo hvis det fortsatt finnes; ellers arbeidskatalogen hvis den har `plan/`
    /// (så `swift run FateMonitor` fra rot virker). Arbeidskatalogen lagres ikke.
    func initialRepo() -> URL? {
        if let path = defaults.string(forKey: selectedKey), Self.isDirectory(path) {
            return URL(fileURLWithPath: path)
        }
        let cwd = FileManager.default.currentDirectoryPath
        return Self.isDirectory(cwd + "/plan") ? URL(fileURLWithPath: cwd) : nil
    }

    var recent: [URL] {
        (defaults.stringArray(forKey: recentKey) ?? []).filter(Self.isDirectory).map { URL(fileURLWithPath: $0) }
    }

    func remember(_ url: URL) {
        let path = url.standardizedFileURL.path
        defaults.set(path, forKey: selectedKey)
        let list = [path] + (defaults.stringArray(forKey: recentKey) ?? []).filter { $0 != path }
        defaults.set(Array(list.prefix(maxRecent)), forKey: recentKey)
    }

    private static func isDirectory(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }
}

@MainActor
enum RepoPicker {
    static func pick(startingAt current: URL?) -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Velg repo for FateMonitor"
        panel.prompt = "Overvåk"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = current
        return panel.runModal() == .OK ? panel.url : nil
    }
}
