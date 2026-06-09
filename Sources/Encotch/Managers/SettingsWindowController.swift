import AppKit
import SwiftUI

/// Gère l'unique fenêtre de Réglages (vraie fenêtre macOS, où les contrôles
/// natifs fonctionnent). Réutilise la même instance.
final class SettingsWindowController {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingController(rootView: SettingsRootView())
        let w = NSWindow(contentViewController: hosting)
        w.title = "Réglages Encotch"
        w.styleMask = [.titled, .closable, .miniaturizable]
        w.isReleasedWhenClosed = false
        w.center()
        window = w

        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
