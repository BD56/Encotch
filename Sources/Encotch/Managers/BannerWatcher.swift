import AppKit
import ApplicationServices

// Trampoline C de l'AXObserver (signature imposée ; ne peut pas capturer → free function).
private func bannerAXCallback(_ observer: AXObserver,
                              _ element: AXUIElement,
                              _ notification: CFString,
                              _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    Unmanaged<BannerWatcher>.fromOpaque(refcon).takeUnretainedValue().handleEvent()
}

/// Petits accesseurs typés au-dessus de l'API d'accessibilité (Apple).
private extension AXUIElement {
    func value<T>(_ attribute: String) -> T? {
        var raw: AnyObject?
        return AXUIElementCopyAttributeValue(self, attribute as CFString, &raw) == .success ? raw as? T : nil
    }
    var subrole: String?             { value(kAXSubroleAttribute as String) }
    var axRole: String?              { value(kAXRoleAttribute as String) }
    var axDescription: String?       { value(kAXDescriptionAttribute as String) }
    var childElements: [AXUIElement]  { value(kAXChildrenAttribute as String) ?? [] }
    var windowElements: [AXUIElement] { value(kAXWindowsAttribute as String) ?? [] }

    var position: CGPoint? {
        guard let v: AXValue = value(kAXPositionAttribute as String), AXValueGetType(v) == .cgPoint else { return nil }
        var pt = CGPoint.zero
        AXValueGetValue(v, .cgPoint, &pt)
        return pt
    }

    /// Repositionne l'origine de l'élément ; renvoie true si l'API l'accepte.
    @discardableResult
    func setOrigin(_ origin: CGPoint) -> Bool {
        var pt = origin
        guard let v = AXValueCreate(.cgPoint, &pt) else { return false }
        return AXUIElementSetAttributeValue(self, kAXPositionAttribute as CFString, v) == .success
    }
}

/// Surveille les bannières de notification système (processus NotificationCenter)
/// et remonte leur contenu en temps réel pour les « mirrorer » dans l'encoche.
/// Optionnellement, déplace la fenêtre hôte hors écran pour ne garder que la copie
/// dans l'encoche. Nécessite la permission Accessibilité.
final class BannerWatcher {
    /// (nom d'app, titre, corps) à l'apparition d'une bannière.
    var onBanner: ((String, String, String) -> Void)?

    private static let bannerSubroles: Set<String> = [
        "AXNotificationCenterBanner", "AXNotificationCenterAlert",
        "AXNotificationCenterNotification", "AXNotificationCenterBannerWindow",
    ]

    private var observer: AXObserver?
    private var appElement: AXUIElement?
    private var observedPID: pid_t = 0
    private var observedWindows = Set<String>()
    private var seenKeys = Set<String>()   // notifs déjà mirrorées (présentes)
    private var primed = false             // l'existant au démarrage est marqué « vu »
    private var retryTimer: Timer?
    private var pollTimer: Timer?

    func start() {
        setupObserver()
        // NotificationCenter peut ne pas tourner / redémarrer → on retente.
        retryTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.setupObserver()
        }
        // Filet de sécurité : l'AXObserver cesse parfois (silencieusement) de
        // délivrer ses événements. Un polling léger garantit qu'on capte quand
        // même la bannière (l'observer reste là pour la réaction instantanée).
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            self?.process()
        }
    }

    private var ncApp: NSRunningApplication? {
        NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
    }

    private func setupObserver() {
        guard Settings.shared.notificationsEnabled else { return }
        guard let app = ncApp else { observer = nil; observedPID = 0; return }
        if observer != nil && app.processIdentifier == observedPID { refreshWindowObservers(); return }

        observedWindows.removeAll()
        var obs: AXObserver?
        guard AXObserverCreate(app.processIdentifier, bannerAXCallback, &obs) == .success,
              let obs else { return }
        observer = obs
        observedPID = app.processIdentifier
        let appEl = AXUIElementCreateApplication(app.processIdentifier)
        appElement = appEl
        CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(obs), .defaultMode)

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(obs, appEl, kAXWindowCreatedNotification as CFString, ctx)
        AXObserverAddNotification(obs, appEl, "AXChildrenChanged" as CFString, ctx)
        refreshWindowObservers()
    }

    private var windows: [AXUIElement] { appElement?.windowElements ?? [] }

    private func refreshWindowObservers() {
        guard let obs = observer else { return }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        for w in windows {
            let key = windowKey(w)
            guard observedWindows.insert(key).inserted else { continue }
            AXObserverAddNotification(obs, w, "AXChildrenChanged" as CFString, ctx)
            AXObserverAddNotification(obs, w, kAXUIElementDestroyedNotification as CFString, ctx)
        }
    }

    private func windowKey(_ w: AXUIElement) -> String {
        let p = w.position ?? .zero
        return "\(w.axRole ?? "?")|\(w.subrole ?? "?")|\(p.x)|\(p.y)"
    }

    /// Appelé par le trampoline C à chaque événement AX de NotificationCenter.
    func handleEvent() {
        refreshWindowObservers()
        process()
    }

    /// Tous les groupes « bannière » d'une fenêtre (plusieurs notifs peuvent être
    /// empilées). Chaque groupe a une description auto-suffisante « App, Titre, Corps ».
    private func allBanners(_ element: AXUIElement, depth: Int = 0) -> [AXUIElement] {
        var found: [AXUIElement] = []
        if let sub = element.subrole, Self.bannerSubroles.contains(sub) { found.append(element) }
        if depth < 16 {
            for child in element.childElements { found += allBanners(child, depth: depth + 1) }
        }
        return found
    }

    /// (app, titre, corps) depuis la description d'un groupe bannière.
    private func parseBanner(_ group: AXUIElement) -> (String, String, String) {
        let parts = (group.axDescription ?? "").components(separatedBy: ", ")
        guard parts.count >= 2 else { return ("", "", "") }
        return (parts[0], parts[1], parts.count > 2 ? parts[2...].joined(separator: ", ") : "")
    }

    private func process() {
        guard Settings.shared.notificationsEnabled else { seenKeys.removeAll(); primed = false; return }

        // Toutes les bannières actuellement présentes (toutes fenêtres).
        var entries: [(window: AXUIElement, key: String, app: String, title: String, body: String)] = []
        for w in windows {
            for group in allBanners(w) {
                let (app, title, body) = parseBanner(group)
                guard !title.isEmpty else { continue }
                entries.append((w, app + "|" + title + "|" + body, app, title, body))
            }
        }
        let currentKeys = Set(entries.map(\.key))
        seenKeys.formIntersection(currentKeys)   // oublie celles qui ont disparu

        // Amorçage : au 1er passage, on marque l'existant comme « vu » sans l'afficher
        // (évite de mirrorer une alerte de MAJ déjà présente, etc.).
        if !primed {
            primed = true
            seenKeys = currentKeys
            return
        }

        // Affiche la 1ʳᵉ bannière NON encore vue (les nouvelles).
        for e in entries where !seenKeys.contains(e.key) {
            seenKeys.insert(e.key)
            if Settings.shared.hideSystemBanner { hideBanner(e.window) }
            DispatchQueue.main.async { self.onBanner?(e.app, e.title, e.body) }
            break
        }
    }

    /// Déplace la fenêtre hôte de la bannière hors écran → seule la copie dans
    /// l'encoche reste visible. La notification reste dans le Centre (non effacée).
    private func hideBanner(_ window: AXUIElement) {
        window.setOrigin(CGPoint(x: -20000, y: -20000))
    }
}
