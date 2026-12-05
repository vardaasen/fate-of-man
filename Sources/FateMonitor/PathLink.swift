import AppKit
import SwiftUI

/// Repo-roten, så stier kan vises relativt og åpnes absolutt.
private struct RepoRootKey: EnvironmentKey {
    static let defaultValue: URL? = nil
}

extension EnvironmentValues {
    var repoRoot: URL? {
        get { self[RepoRootKey.self] }
        set { self[RepoRootKey.self] = newValue }
    }
}

/// En filsti med handlingsmeny (klikk eller høyreklikk). Den er editor-agnostisk: Åpne fil bruker
/// macOS' standardprogram for filtypen.
struct PathLink: View {
    /// Relativ til repo-roten eller absolutt.
    let path: String
    var font: Font = .caption.monospaced()
    @Environment(\.repoRoot) private var root

    var body: some View {
        Menu {
            actions
        } label: {
            Text(relative).font(font).lineLimit(1).truncationMode(.middle)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: false, vertical: true)
        .contextMenu { actions }
        .help("Åpne, kopier eller vis i Finder")
    }

    @ViewBuilder private var actions: some View {
        Button("Åpne fil") { NSWorkspace.shared.open(url) }
        Button("Kopier relativ sti") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(relative, forType: .string)
        }
        Button("Vis i Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    private var url: URL {
        if path.hasPrefix("/") { return URL(fileURLWithPath: path) }
        return (root ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath)).appending(path: path)
    }

    private var relative: String {
        guard path.hasPrefix("/"), let root else { return path }
        let prefix = root.standardizedFileURL.path(percentEncoded: false)
        let base = prefix.hasSuffix("/") ? prefix : prefix + "/"
        let full = URL(fileURLWithPath: path).standardizedFileURL.path(percentEncoded: false)
        return full.hasPrefix(base) ? String(full.dropFirst(base.count)) : path
    }
}
