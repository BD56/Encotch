import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NotchWindow?
    var state: NotchState?
    let hudController = HUDController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let screen = NSScreen.main else { return }

        // Hauteur de l'encoche (safe area). On garde un repli raisonnable.
        let notchHeight = screen.safeAreaInsets.top > 0 ? screen.safeAreaInsets.top : 32
        var notchWidth: CGFloat = 200
        if let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            notchWidth = screen.frame.width - left.width - right.width
        }

        let state = NotchState()
        let triggerSize = CGSize(width: notchWidth + 30, height: notchHeight + 6)
        let window = NotchWindow(screen: screen, triggerSize: triggerSize)

        window.isOpenProvider = { [weak state] in state?.isExpanded ?? false }
        window.expandedSizeProvider = { [weak state] in
            state?.expandedSize ?? CGSize(width: 540, height: 185)
        }
        window.livePopupSizeProvider = { [weak state] in
            guard let state, state.liveNotif != nil else { return nil }
            let replying = state.replyTarget?.key == "live"
            return CGSize(width: 380, height: notchHeight + (replying ? 96 : 52))
        }
        window.pillHitSizeProvider = { [weak state] in
            guard let state, state.pillMode, state.pillTab != nil else { return nil }
            let extra: CGFloat = state.showsPillAction ? 34 : 0
            return CGSize(width: PillMetrics.width(notchWidth: notchWidth), height: notchHeight + extra)
        }
        window.setHover = { [weak state] value in
            state?.hovering = value
        }
        window.setPillHover = { [weak state] value in
            if state?.pillHovered != value { state?.pillHovered = value }
        }
        window.topBandHeight = notchHeight
        window.onSwipe = { [weak state] direction, topBand in
            state?.handleSwipe(direction, topBand: topBand)
        }
        // Clic hors de l'île → on désépingle (referme si plus survolée).
        window.onOutsideClick = { [weak state] in
            if state?.pinned == true { state?.pinned = false }
        }
        // Réponse aux notifications : prend le focus clavier pendant la saisie
        // (la fenêtre est non-activante, il faut la rendre « key » explicitement).
        state.onKeyboardFocus = { [weak window] focus in
            guard let window else { return }
            if focus {
                NSApp.activate(ignoringOtherApps: true)
                window.makeKeyAndOrderFront(nil)
            } else {
                window.resignKey()
                NSApp.deactivate()
            }
        }

        let view = NotchView(state: state, media: state.media, timer: state.timer,
                             calendar: state.calendar, weather: state.weather,
                             notchWidth: notchWidth, notchHeight: notchHeight)
        let hosting = NotchHostingView(rootView: view)
        hosting.safeAreaRegions = []   // dessiner par-dessus l'encoche, pas en dessous
        window.contentView = hosting
        window.orderFrontRegardless()
        window.startTracking()

        // HUD volume / luminosité (remplace celui du système).
        hudController.onChange = { [weak state] hud in state?.showHUD(hud) }
        hudController.onNeedsPermission = { [weak state] in
            state?.show(.message("Autorise Encotch dans Réglages › Accessibilité"))
        }
        hudController.start()

        // Au tout premier lancement, on active le démarrage automatique.
        if !UserDefaults.standard.bool(forKey: "encotch.loginConfigured") {
            LoginItem.enable()
            UserDefaults.standard.set(true, forKey: "encotch.loginConfigured")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak state] in
                state?.show(.message("Lancement auto au démarrage activé ✓"))
            }
        }

        self.window = window
        self.state = state
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
