import AppKit
import SwiftUI
import QuartzCore

/// Vue hôte qui laisse passer les clics hors de l'île. Sans ça, la fenêtre fixe
/// bloquerait toute la bande supérieure de l'écran.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    // Délivre les clics même quand la fenêtre n'est pas active (sinon les boutons
    // de l'île ne réagissent pas) — sans pour autant voler le focus à l'app courante.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let win = window as? NotchWindow else { return super.hitTest(point) }
        let open = win.isOpenProvider?() ?? false
        let size: CGSize
        if open { size = win.expandedSize }
        else if let live = win.livePopupSizeProvider?() { size = live }
        else if let pillS = win.pillHitSizeProvider?() { size = pillS }
        else { size = win.triggerSize }
        let local = convert(point, from: superview)
        // L'île est ancrée EN HAUT de la fenêtre. NSHostingView est « flipped »
        // (origine en haut à gauche) → le haut est à y = 0. (Sinon, bas-gauche.)
        let topY = isFlipped ? 0 : bounds.height - size.height
        let rect = CGRect(x: (bounds.width - size.width) / 2,
                          y: topY,
                          width: size.width, height: size.height)
        return rect.contains(local) ? super.hitTest(point) : nil
    }
}

/// Fenêtre FIXE, transparente, calée en haut de l'écran. Elle ne se redimensionne
/// jamais : c'est l'île dessinée à l'intérieur qui grandit/rétrécit. Cela évite
/// toute boucle de survol (donc plus de scintillement).
final class NotchWindow: NSPanel {
    let screenRef: NSScreen
    let triggerSize: CGSize                              // zone à survoler pour ouvrir
    /// Taille de l'île déployée (dépend de l'onglet : l'Agenda est plus grand).
    var expandedSizeProvider: (() -> CGSize)?
    var expandedSize: CGSize { expandedSizeProvider?() ?? CGSize(width: 540, height: 185) }

    /// Fournit l'état « ouvert » courant (survol OU dépôt en cours).
    var isOpenProvider: (() -> Bool)?
    /// Taille de la popup live si une notif est affichée sous l'encoche (sinon nil),
    /// pour que ses boutons (répondre…) soient cliquables hors zone de l'encoche.
    var livePopupSizeProvider: (() -> CGSize?)?
    /// Taille du cluster de pilules quand il y en a (sinon nil) → pilules cliquables
    /// (tap → dépliage sur l'onglet correspondant).
    var pillHitSizeProvider: (() -> CGSize?)?
    /// Met à jour l'état de survol.
    var setHover: ((Bool) -> Void)?
    /// Met à jour le survol de la pilule interactive (révèle ses actions).
    var setPillHover: ((Bool) -> Void)?
    /// Swipe horizontal 2 doigts sur l'île : (direction -1/+1, dans la bande du haut ?).
    var onSwipe: ((Int, Bool) -> Void)?
    /// Clic détecté HORS de l'île (dans une autre app) → désépingle.
    var onOutsideClick: (() -> Void)?
    /// Hauteur de la bande du haut (encoche + rangée d'onglets).
    var topBandHeight: CGFloat = 32

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var scrollGlobal: Any?
    private var scrollLocal: Any?
    private var clickGlobal: Any?
    private var swipeAccumX: CGFloat = 0
    private var swipeTriggered = false

    init(screen: NSScreen, triggerSize: CGSize) {
        self.screenRef = screen
        self.triggerSize = triggerSize

        let w: CGFloat = 760, h: CGFloat = 320
        let rect = NSRect(x: screen.frame.midX - w / 2,
                          y: screen.frame.maxY - h,
                          width: w, height: h)
        super.init(contentRect: rect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { true }

    /// Démarre la détection de survol via des moniteurs de souris (stables car
    /// la fenêtre ne bouge pas).
    func startTracking() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            self?.evaluate()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            self?.evaluate()
            return event
        }
        scrollGlobal = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel]) { [weak self] e in
            self?.handleScroll(e)
        }
        // Clic dans une AUTRE app (donc hors de l'île) → désépingle.
        clickGlobal = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.onOutsideClick?()
        }
        scrollLocal = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] e in
            self?.handleScroll(e)
            return e
        }
    }

    /// Détecte un swipe horizontal 2 doigts quand le curseur est sur l'île.
    private func handleScroll(_ event: NSEvent) {
        let p = NSEvent.mouseLocation
        let open = isOpenProvider?() ?? false
        let size = open ? expandedSize : triggerSize
        let rect = CGRect(x: screenRef.frame.midX - size.width / 2,
                          y: screenRef.frame.maxY - size.height,
                          width: size.width, height: size.height)
        guard rect.contains(p) else { return }

        switch event.phase {
        case .began:
            swipeAccumX = 0
            swipeTriggered = false
        case .changed:
            swipeAccumX += event.scrollingDeltaX
            if !swipeTriggered,
               abs(swipeAccumX) > 45,
               abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) {
                swipeTriggered = true
                let base = swipeAccumX > 0 ? -1 : 1
                let direction = Settings.shared.swipeNatural ? base : -base
                let inTopBand = p.y > screenRef.frame.maxY - topBandHeight
                onSwipe?(direction, inTopBand)
            }
        case .ended, .cancelled:
            swipeAccumX = 0
            swipeTriggered = false
        default:
            break
        }
    }

    /// Hystérésis : on ouvre dès qu'on entre dans la petite zone de l'encoche,
    /// on ne ferme que lorsqu'on quitte toute la zone déployée.
    private func evaluate() {
        let p = NSEvent.mouseLocation
        let open = isOpenProvider?() ?? false
        let size = open ? expandedSize : triggerSize
        let rect = CGRect(x: screenRef.frame.midX - size.width / 2,
                          y: screenRef.frame.maxY - size.height,
                          width: size.width, height: size.height)
        if open {
            if !rect.contains(p) { setHover?(false) }
        } else {
            if rect.contains(p) { setHover?(true) }
        }

        // Survol de la pilule interactive (en collapsé) → révèle ses actions.
        if !open, let pillSize = pillHitSizeProvider?() {
            let pr = CGRect(x: screenRef.frame.midX - pillSize.width / 2,
                            y: screenRef.frame.maxY - pillSize.height,
                            width: pillSize.width, height: pillSize.height)
            setPillHover?(pr.contains(p))
        } else {
            setPillHover?(false)
        }
    }

    deinit {
        if let g = globalMonitor { NSEvent.removeMonitor(g) }
        if let l = localMonitor { NSEvent.removeMonitor(l) }
        if let sg = scrollGlobal { NSEvent.removeMonitor(sg) }
        if let sl = scrollLocal { NSEvent.removeMonitor(sl) }
        if let cg = clickGlobal { NSEvent.removeMonitor(cg) }
    }
}
