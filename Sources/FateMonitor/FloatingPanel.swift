import AppKit
import SwiftUI

/// Flytende panel som ligger over andre vinduer på alle Spaces, uten å aktivere appen. Klikk i
/// panelet gjør det til key-vindu, men Rex forblir den aktive appen.
final class FloatingPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.nonactivatingPanel, .titled, .closable, .resizable, .fullSizeContentView, .utilityWindow],
                   backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isFloatingPanel = true
        isMovableByWindowBackground = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class PanelController {
    private let panel: FloatingPanel

    init(rootView: some View) {
        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 480))
        panel.contentView = NSHostingView(rootView: rootView)
        panel.minSize = NSSize(width: 300, height: 200)
        // Posisjon og størrelse lagres i lokal app-tilstand (UserDefaults), aldri i repoet.
        if !panel.setFrameUsingName("FateMonitorPanel") {
            placeTopRight()
        }
        panel.setFrameAutosaveName("FateMonitorPanel")
    }

    var isVisible: Bool { panel.isVisible }

    func show() { panel.orderFrontRegardless() }

    func toggle() {
        if panel.isVisible { panel.orderOut(nil) } else { show() }
    }

    private func placeTopRight() {
        guard let screen = NSScreen.main?.visibleFrame else { return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: screen.maxX - size.width - 16, y: screen.maxY - size.height - 16))
    }
}
