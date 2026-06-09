import AppKit
import ApplicationServices

/// Intercepte les touches volume/luminosité (event tap), applique le changement
/// soi-même (CoreAudio / DisplayServices) et déclenche le HUD d'Encotch — ce qui
/// empêche le HUD natif de macOS d'apparaître (le système ne « voit » pas la touche).
/// Nécessite la permission Accessibilité.
final class HUDController {
    var onChange: ((NotchState.HUD) -> Void)?
    var onNeedsPermission: (() -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retryTimer: Timer?

    // DisplayServices (framework privé, chargé à la volée)
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private var getBrightnessFn: GetBrightness?
    private var setBrightnessFn: SetBrightness?

    private var step: Float { Settings.shared.hudStep }

    func start() {
        loadDisplayServices()
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            onNeedsPermission?()
        }
        // On tente directement de créer le tap, puis on réessaie toutes les 2 s
        // jusqu'à réussite. On NE se fie PAS à AXIsProcessTrusted() qui reste
        // souvent « périmé » (false) dans le process après l'octroi de la permission.
        if !tryCreateTap() {
            retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                guard let self else { timer.invalidate(); return }
                if self.tryCreateTap() { timer.invalidate(); self.retryTimer = nil }
            }
        }
    }

    // MARK: - Event tap

    @discardableResult
    private func tryCreateTap() -> Bool {
        guard eventTap == nil else { return true }
        let mask = CGEventMask(1 << 14)   // NX_SYSDEFINED (touches multimédia)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<HUDController>.fromOpaque(refcon).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false
        }
        eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard let ns = NSEvent(cgEvent: event),
              ns.type == .systemDefined, ns.subtype.rawValue == 8 else {
            return Unmanaged.passUnretained(event)
        }
        let keyCode = Int((ns.data1 & 0xFFFF0000) >> 16)
        let keyState = (Int(ns.data1) & 0x0000FF00) >> 8
        let isDown = keyState == 0x0A

        // Si un HUD est désactivé dans les réglages, on laisse passer la touche
        // (le système gère normalement et affiche son propre HUD).
        switch keyCode {
        case 0, 1, 7:   // volume / mute
            guard Settings.shared.hudVolumeEnabled else { return Unmanaged.passUnretained(event) }
            if isDown {
                if keyCode == 7 { toggleMute() } else { adjustVolume(keyCode == 0 ? +1 : -1) }
            }
            return nil
        case 2, 3:      // luminosité
            guard Settings.shared.hudBrightnessEnabled else { return Unmanaged.passUnretained(event) }
            if isDown { adjustBrightness(keyCode == 2 ? +1 : -1) }
            return nil
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    // MARK: - Volume (via SystemAudio)

    private func adjustVolume(_ dir: Int) {
        let v = SystemAudio.adjust(by: Float(dir) * step)
        let kind: NotchState.HUD.Kind = (v <= 0.0001 || SystemAudio.isMuted()) ? .muted : .volume
        DispatchQueue.main.async { self.onChange?(.init(kind: kind, value: Double(v))) }
    }

    private func toggleMute() {
        let muted = SystemAudio.toggleMute()
        let v = SystemAudio.volume()
        DispatchQueue.main.async {
            self.onChange?(.init(kind: muted ? .muted : .volume, value: Double(v)))
        }
    }

    // MARK: - Luminosité (DisplayServices)

    private func loadDisplayServices() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW) else { return }
        if let g = dlsym(handle, "DisplayServicesGetBrightness") {
            getBrightnessFn = unsafeBitCast(g, to: GetBrightness.self)
        }
        if let s = dlsym(handle, "DisplayServicesSetBrightness") {
            setBrightnessFn = unsafeBitCast(s, to: SetBrightness.self)
        }
    }

    private func adjustBrightness(_ dir: Int) {
        guard let getB = getBrightnessFn, let setB = setBrightnessFn else { return }
        let display = CGMainDisplayID()
        var cur: Float = 0
        _ = getB(display, &cur)
        let nv = max(0, min(1, cur + Float(dir) * step))
        _ = setB(display, nv)
        DispatchQueue.main.async { self.onChange?(.init(kind: .brightness, value: Double(nv))) }
    }
}
