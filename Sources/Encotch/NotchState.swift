import SwiftUI
import AppKit

/// État central de l'île : possède les managers et pilote l'affichage.
@MainActor
final class NotchState: ObservableObject {
    @Published var hovering = false
    @Published var dropTargeted = false
    @Published var banner: Banner?
    @Published var hud: HUD?
    @Published var liveNotif: LiveNotif?
    @Published var tab: Tab = .media

    /// Cible de réponse en cours (depuis une ligne de la liste OU la popup live).
    /// `key` = "row-<recid>" ou "live" ; `handle` = destinataire iMessage/SMS.
    struct ReplyTarget: Equatable {
        let key: String
        let handle: String
    }
    @Published var replyTarget: ReplyTarget?
    /// Demande à la fenêtre de (dé)prendre le focus clavier pour la saisie.
    var onKeyboardFocus: ((Bool) -> Void)?

    /// Île « épinglée » ouverte (clic sur un onglet) → reste dépliée même quand la
    /// souris s'éloigne, jusqu'à clic extérieur ou re-clic sur l'onglet actif.
    @Published var pinned = false

    /// Vrai quand l'île doit afficher la vue DÉPLIÉE (survol, dépôt, épinglée, ou
    /// réponse depuis une ligne de liste). Une réponse depuis la popup garde la popup.
    var isExpanded: Bool {
        (hovering && liveNotif == nil)
        || dropTargeted
        || pinned
        || (replyTarget?.key.hasPrefix("row-") ?? false)
    }

    /// Vrai quand l'île affiche des PILULES latérales (collapsées). Utilisé par la
    /// vue ET par la fenêtre (pour rendre les pilules cliquables → dépliage).
    var pillMode: Bool {
        if isExpanded || liveNotif != nil { return false }
        if hud != nil { return true }
        if let b = banner {
            switch b {
            case .charging, .unplugged, .lowBattery, .device, .status: return true
            case .message: return false
            }
        }
        if timer.isActive { return true }
        if calendar.imminentEvent != nil { return true }
        switch collapsedMode {
        case .empty: return false
        case .shelf: return true
        case .auto:  return media.showCompact
        }
    }

    /// Onglet à ouvrir quand on clique la pilule courante (nil = pas de cible).
    var pillTab: Tab? {
        if hud != nil || banner != nil { return nil }   // HUD/statut/appareil : pas d'onglet
        if timer.isActive { return .timer }
        if calendar.imminentEvent != nil { return .calendar }
        switch collapsedMode {
        case .shelf: return .shelf
        case .auto:  return media.showCompact ? .media : nil
        case .empty: return nil
        }
    }

    /// Survol de la pilule interactive (détecté via moniteur souris global).
    @Published var pillHovered = false

    /// Pilule imminente survolée → on révèle son action (Terminer pour un rappel,
    /// OK pour un événement).
    var showsPillAction: Bool {
        pillHovered && calendar.imminentEvent != nil
    }

    /// Ouvre (épinglé) l'île sur un onglet — déclenché en tapant une pilule.
    func openTab(_ t: Tab) {
        tab = t
        pinned = true
    }

    /// Taille de l'île déployée. Plus HAUTE pour l'onglet Agenda (grille mensuelle).
    /// Largeur constante, et on suit l'onglet CIBLE pendant un glissement pour que
    /// l'agrandissement soit raccord avec l'animation de carrousel (pas en 2 temps).
    var expandedSize: CGSize {
        switch navTargetTab {
        case .calendar: return CGSize(width: 540, height: 292)
        case .weather:  return CGSize(width: 540, height: 270)
        default:        return CGSize(width: 540, height: 185)
        }
    }

    /// Onglet visé pendant un glissement (sinon l'onglet courant).
    private var navTargetTab: Tab {
        guard navDir != 0 else { return tab }
        let all = Tab.allCases
        let cur = all.firstIndex(of: tab) ?? 0
        return all[(cur + navDir + all.count) % all.count]
    }

    /// Le fond dégradé météo doit être visible (onglet météo courant OU visé par
    /// le glissement en cours → fondu synchronisé avec la transition).
    var weatherBackgroundActive: Bool {
        isExpanded && (tab == .weather || navTargetTab == .weather)
    }

    func beginReply(_ target: ReplyTarget) {
        liveNotifWork?.cancel()   // garde la popup live affichée pendant la saisie
        replyTarget = target
        onKeyboardFocus?(true)
    }
    func cancelReply() {
        let wasLive = replyTarget?.key == "live"
        replyTarget = nil
        onKeyboardFocus?(false)
        if wasLive { scheduleLiveDismiss(after: 0.2) }
    }
    /// Envoie la réponse au correspondant en cours, puis ferme la saisie.
    func sendReply(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let wasLive = replyTarget?.key == "live"
        guard let handle = replyTarget?.handle, !handle.isEmpty else { cancelReply(); return }
        replyTarget = nil
        onKeyboardFocus?(false)
        if wasLive { scheduleLiveDismiss(after: 0.2) }
        guard !trimmed.isEmpty else { return }
        let error = MessageSender.send(trimmed, to: handle)
        if let error {
            show(.message("Échec : \(error)"))
        } else {
            show(.status("paperplane.fill", "Réponse envoyée"))
        }
    }

    /// Notification système captée en direct (miroir dans l'encoche).
    /// `handle` est résolu depuis la base (pour pouvoir répondre).
    struct LiveNotif: Equatable {
        let app: String
        let title: String
        let body: String
        var handle: String?
    }
    @Published var navDir: Int = 0   // pulse de navigation (±1) consommé par le carrousel
    @Published var collapsedMode: CollapsedMode = .auto

    /// Demande un glissement d'onglet (±1) : le carrousel anime puis valide.
    func navigate(_ direction: Int) {
        guard navDir == 0, direction != 0 else { return }
        navDir = direction
    }

    /// Bouton d'onglet : si l'onglet est adjacent, on glisse (sens le plus court,
    /// avec boucle) ; sinon on saute directement (instantané).
    func selectTab(_ newTab: Tab) {
        // Re-clic sur l'onglet actif : ferme si l'île était épinglée (sinon rien).
        if newTab == tab { if pinned { pinned = false }; return }
        guard navDir == 0 else { return }
        // On NE change PAS `pinned` ici : un simple changement d'onglet suit le survol ;
        // l'épinglage vient du tap sur une pilule (openTab).
        let all = Tab.allCases
        let n = all.count
        let cur = all.firstIndex(of: tab) ?? 0
        let target = all.firstIndex(of: newTab) ?? 0
        let forwardSteps = (target - cur + n) % n
        if min(forwardSteps, n - forwardSteps) == 1 {
            navigate(forwardSteps == 1 ? 1 : -1)
        } else {
            tab = newTab
        }
    }

    /// HUD volume / luminosité (remplace celui du système).
    struct HUD: Equatable {
        enum Kind { case volume, muted, brightness }
        let kind: Kind
        let value: Double   // 0…1
    }

    /// Onglets de l'île déployée.
    enum Tab: String, CaseIterable, Identifiable {
        case media, calendar, weather, timer, shelf, notifications
        var id: String { rawValue }
        var title: String {
            switch self {
            case .media:         return "Lecture"
            case .calendar:      return "Agenda"
            case .weather:       return "Météo"
            case .timer:         return "Minuteur"
            case .shelf:         return "Étagère"
            case .notifications: return "Notifs"
            }
        }
        var icon: String {
            switch self {
            case .media:         return "play.circle.fill"
            case .calendar:      return "calendar"
            case .weather:       return "cloud.sun.fill"
            case .timer:         return "timer"
            case .shelf:         return "tray.full.fill"
            case .notifications: return "bell.fill"
            }
        }
    }

    /// Ce qu'affiche l'île au repos (cyclé par swipe 2 doigts).
    enum CollapsedMode: String, CaseIterable {
        case auto    // lecteur (média si lecture/pause récente)
        case shelf   // aperçu étagère
        case empty   // encoche vide
        var icon: String {
            switch self {
            case .auto:  return "play.circle"
            case .shelf: return "tray.full"
            case .empty: return "minus.circle"
            }
        }
        var label: String {
            switch self {
            case .auto:  return "Lecteur"
            case .shelf: return "Étagère"
            case .empty: return "Vide"
            }
        }
    }

    /// Swipe 2 doigts : sur la bande du haut → cycle le mode plié ;
    /// sur le contenu → change d'onglet.
    func handleSwipe(_ direction: Int, topBand: Bool) {
        if topBand {
            let all = CollapsedMode.allCases
            if let i = all.firstIndex(of: collapsedMode) {
                collapsedMode = all[(i + direction + all.count) % all.count]
            }
        } else {
            navigate(direction)
        }
    }

    let media = MediaManager()
    let shelf = ShelfManager()
    let power = PowerManager()
    let audioOutput = AudioOutputWatcher()
    let timer = TimerManager()
    let notifications = NotificationReader()
    let bannerWatcher = BannerWatcher()
    let calendar = CalendarManager()
    let weather = WeatherManager()
    let clipboard = ClipboardManager()

    private var bannerWork: DispatchWorkItem?

    /// Notification transitoire affichée brièvement dans l'île.
    enum Banner: Equatable {
        case charging(Int)
        case unplugged(Int)
        case lowBattery(Int)
        case device(String)               // appareil Bluetooth/AirPods → pilules
        case status(String, String)       // (symbole SF, texte court) → pilules
        case message(String)              // message long → descente d'encoche
    }

    init() {
        collapsedMode = Settings.shared.defaultCollapsedMode
        media.start()
        notifications.start()
        calendar.start()
        clipboard.start()
        // Confirmation visible au lancement (l'île est invisible au repos).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.show(.status("sparkles", "Prêt"))
        }
        power.onChargeChange = { [weak self] charging in
            guard let self else { return }
            self.show(charging ? .charging(self.power.batteryLevel)
                               : .unplugged(self.power.batteryLevel))
        }
        power.onLowBattery = { [weak self] level in
            self?.show(.lowBattery(level))
        }
        // On affiche la pilule appareil quand la SORTIE audio bascule vers un
        // appareil Bluetooth (= AirPods MIS), pas à la simple connexion Bluetooth.
        audioOutput.onOutputChanged = { [weak self] name, isBluetooth in
            guard isBluetooth else { return }   // retour aux HP internes → rien
            self?.show(.device(name))
        }
        audioOutput.start()
        timer.onComplete = { [weak self] in
            self?.show(.status("timer", "Minuteur terminé"))
            if Settings.shared.timerSound {
                NSSound(named: Settings.shared.timerSoundName)?.play()
            }
        }
        bannerWatcher.onBanner = { [weak self] app, title, body in
            guard let self else { return }
            // Certaines notifs système sont déjà gérées NATIVEMENT en pilule
            // (AirPods via BluetoothManager ; Rappels/Calendrier via la pilule
            // Agenda). On ne les mirrore donc pas en descente (doublon/format).
            let mirrorIgnored = ["headphone", "casque", "rappel", "reminder",
                                 "calendrier", "calendar"]
            if mirrorIgnored.contains(where: { app.localizedCaseInsensitiveContains($0) }) { return }
            self.showLiveNotif(.init(app: app, title: title, body: body, handle: nil))
            // Résout le handle de l'expéditeur (pour répondre). On laisse ~0,4 s à
            // usernoted pour écrire la notif en base, puis lecture fraîche dédiée.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self, self.liveNotif?.title == title else { return }
                self.notifications.resolveHandle(title: title) { [weak self] handle in
                    guard let self, let handle, self.liveNotif?.title == title else { return }
                    self.liveNotif?.handle = handle
                    // Notif à laquelle on peut répondre → popup affichée plus longtemps.
                    if self.replyTarget == nil { self.scheduleLiveDismiss(after: 8) }
                }
            }
        }
        bannerWatcher.start()
    }

    private var liveNotifWork: DispatchWorkItem?
    func showLiveNotif(_ n: LiveNotif) {
        liveNotif = n
        scheduleLiveDismiss(after: 5)
    }
    private func scheduleLiveDismiss(after: TimeInterval) {
        liveNotifWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.liveNotif = nil }
        liveNotifWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + after, execute: work)
    }

    func show(_ banner: Banner) {
        self.banner = banner
        bannerWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.banner = nil }
        bannerWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }

    /// Molette/scroll vertical sur la pochette → ajuste le volume. Renvoie le niveau.
    @discardableResult
    func nudgeVolume(_ scrollDeltaY: CGFloat) -> Double {
        // Scroll vers le haut = plus fort (d'où le signe négatif sur deltaY).
        Double(SystemAudio.adjust(by: Float(scrollDeltaY) * -0.004))
    }

    private var hudWork: DispatchWorkItem?
    func showHUD(_ hud: HUD) {
        self.hud = hud
        hudWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hud = nil }
        hudWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }
}
