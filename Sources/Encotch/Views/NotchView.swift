import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Vue racine de l'île : choisit quoi afficher (déployé / HUD / bannière / compact)
/// et gère le glisser-déposer vers l'étagère.
struct NotchView: View {
    @ObservedObject var state: NotchState
    @ObservedObject var media: MediaManager   // observé directement pour réagir au play/pause
    @ObservedObject var timer: TimerManager   // pour la pilule live
    @ObservedObject var calendar: CalendarManager   // pour la pilule événement imminent
    @ObservedObject var weather: WeatherManager      // pour le fond dégradé de l'onglet Météo
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    // Le survol vient de l'AppKit (moniteur de souris), pas de SwiftUI → pas de boucle.
    private var isOpen: Bool { state.isExpanded }

    // pillMode est centralisé dans NotchState (utilisé aussi par la fenêtre).
    private var pillMode: Bool { state.pillMode }

    /// Taille de l'île DESSINÉE. Au repos et en compact, la hauteur ne dépasse
    /// jamais la barre de menus (= hauteur de l'encoche).
    private var islandSize: CGSize {
        if isOpen { return state.expandedSize }
        if state.liveNotif != nil {
            let replying = state.replyTarget?.key == "live"
            return CGSize(width: 380, height: notchHeight + (replying ? 96 : 52))
        }
        let pill = CGSize(width: PillMetrics.width(notchWidth: notchWidth),
                          height: PillMetrics.height(notchHeight: notchHeight))
        if state.hud != nil { return pill }
        if let banner = state.banner {
            switch banner {
            case .charging, .unplugged, .lowBattery, .device, .status:
                return pill                                                   // pilules latérales
            case .message:
                return CGSize(width: 360, height: notchHeight + 42)           // se déplie
            }
        }
        if timer.isActive { return pill }
        if calendar.imminentEvent != nil {
            let extra: CGFloat = state.showsPillAction ? 34 : 0
            return CGSize(width: pill.width, height: pill.height + extra)
        }
        let narrow = CGSize(width: notchWidth, height: notchHeight)
        switch state.collapsedMode {
        case .empty: return narrow
        case .shelf: return pill
        case .auto:  return media.showCompact ? pill : narrow
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            islandContainer
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.all)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: islandSize)
    }

    private var islandContainer: some View {
        ZStack(alignment: .top) {
            if pillMode {
                pillContent
                    .contentShape(Rectangle())
                    .onTapGesture { if let t = state.pillTab { state.openTab(t) } }
            } else {
                shapeIsland
            }
        }
        .frame(width: islandSize.width, height: islandSize.height)
        .onDrop(of: [.fileURL, .text],
                isTargeted: Binding(get: { state.dropTargeted },
                                    set: { targeted in
                                        state.dropTargeted = targeted
                                        // Dès qu'on glisse quelque chose, on montre l'Étagère.
                                        if targeted { state.tab = .shelf }
                                    })) { providers in
            handleDrop(providers)
        }
    }

    // MARK: - Mode pilules (compactes latérales détachées)

    @ViewBuilder private var pillContent: some View {
        if let hud = state.hud {
            HUDPill(hud: hud, notchWidth: notchWidth, notchHeight: notchHeight)
        } else if let banner = state.banner {
            switch banner {
            case .charging(let l):
                BatteryCompact(status: "En charge", level: l, charging: true,
                               notchWidth: notchWidth, notchHeight: notchHeight)
            case .unplugged(let l):
                BatteryCompact(status: "Sur batterie", level: l, charging: false,
                               notchWidth: notchWidth, notchHeight: notchHeight)
            case .lowBattery(let l):
                BatteryCompact(status: "Batterie faible", level: l, charging: false, warning: true,
                               notchWidth: notchWidth, notchHeight: notchHeight)
            case .device(let name):
                IconPill(symbol: deviceSymbol(name), text: name,
                         notchWidth: notchWidth, notchHeight: notchHeight)
            case .status(let symbol, let text):
                IconPill(symbol: symbol, text: text,
                         notchWidth: notchWidth, notchHeight: notchHeight)
            case .message:
                EmptyView()
            }
        } else if timer.isActive {
            TimerCompact(timer: timer, notchWidth: notchWidth, notchHeight: notchHeight)
        } else if let ev = calendar.imminentEvent {
            CalendarCompact(event: ev, countdown: calendar.countdown(for: ev),
                            showAction: state.showsPillAction,
                            onFinish: { ev.isReminder ? calendar.complete(ev) : calendar.dismissPill(ev) },
                            notchWidth: notchWidth, notchHeight: notchHeight)
        } else if state.collapsedMode == .shelf {
            ShelfCompact(shelf: state.shelf, notchWidth: notchWidth, notchHeight: notchHeight)
        } else {
            MediaCompact(media: media, notchWidth: notchWidth, notchHeight: notchHeight)
        }
    }

    // MARK: - Mode forme unique (encoche pleine : déployé, HUD, popup, bannières texte)

    /// Dégradé météo (couleurs du temps courant), ou transparent si pas de données.
    @ViewBuilder private var weatherGradient: some View {
        if let now = weather.now {
            WeatherBackground.gradient(code: now.code, isDay: now.isDay)
        } else {
            Color.clear
        }
    }

    private var shapeIsland: some View {
        ZStack(alignment: .top) {
            NotchShape(bottomRadius: isOpen ? 24 : 10)
                .fill(.black)
                // Fond météo (dégradé + effets SpriteKit) en couche FIXE de l'île :
                // jamais recréé pendant les swipes (≠ panneau qui glisse) → pas de
                // flash. Se fond pendant la transition (onglet courant ou visé).
                .overlay {
                    ZStack {
                        weatherGradient
                        if weather.now != nil { WeatherSceneView(weather: weather) }
                    }
                    .clipShape(NotchShape(bottomRadius: isOpen ? 24 : 10))
                    .opacity(state.weatherBackgroundActive ? 1 : 0)
                    .animation(.easeInOut(duration: 0.35), value: state.weatherBackgroundActive)
                }

            Group {
                if isOpen {
                    ExpandedContent(state: state, notchWidth: notchWidth, notchHeight: notchHeight)
                } else if let live = state.liveNotif {
                    LiveNotifView(notif: live, state: state, notchHeight: notchHeight)
                } else if let banner = state.banner, isTextBanner(banner) {
                    BannerView(banner: banner, notchHeight: notchHeight)
                } else {
                    Color.clear   // encoche nue (mode vide / lecteur sans média)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipShape(NotchShape(bottomRadius: isOpen ? 24 : 10))
    }

    private func isTextBanner(_ b: NotchState.Banner) -> Bool {
        switch b {
        case .message: return true
        default:       return false
        }
    }

    /// Symbole SF adapté à l'appareil Bluetooth connecté.
    private func deviceSymbol(_ name: String) -> String {
        let n = name.lowercased()
        if n.contains("airpods pro") || (n.contains("airpods") && n.contains("pro")) { return "airpodspro" }
        if n.contains("airpods max") || (n.contains("airpods") && n.contains("max")) { return "airpodsmax" }
        if n.contains("airpod")   { return "airpods" }
        if n.contains("beats")    { return "beats.headphones" }
        if n.contains("watch")    { return "applewatch" }
        if n.contains("mouse")    { return "magicmouse.fill" }
        if n.contains("keyboard") || n.contains("clavier") { return "keyboard.fill" }
        if n.contains("casque") || n.contains("headphone") || n.contains("phone") { return "headphones" }
        return "wave.3.right.circle.fill"
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.canLoadObject(ofClass: URL.self) {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url, url.isFileURL else { return }
                    DispatchQueue.main.async { state.shelf.addFile(url) }
                }
            } else if provider.canLoadObject(ofClass: String.self) {
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    guard let text, !text.isEmpty else { return }
                    DispatchQueue.main.async { state.shelf.addText(text) }
                }
            }
        }
        return true
    }
}
