import Foundation
import IOKit.ps

/// Surveille l'alimentation : détecte le branchement/débranchement du chargeur
/// et le niveau de batterie, via le système de notifications IOKit.
final class PowerManager: ObservableObject {
    @Published var isCharging = false
    @Published var batteryLevel = 100

    /// Appelé quand l'état de charge change (true = branché).
    var onChargeChange: ((Bool) -> Void)?
    /// Appelé une fois quand la batterie passe sous le seuil (sur batterie).
    var onLowBattery: ((Int) -> Void)?

    private var runLoopSource: CFRunLoopSource?
    private var ready = false
    private var lowNotified = false

    init() {
        refresh()
        ready = true

        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ raw in
            guard let raw else { return }
            Unmanaged<PowerManager>.fromOpaque(raw).takeUnretainedValue().refresh()
        }, context)?.takeRetainedValue() {
            runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }
    }

    func refresh() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
        else { return }

        for item in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, item)?.takeUnretainedValue() as? [String: Any]
            else { continue }

            let state = desc[kIOPSPowerSourceStateKey as String] as? String
            let charging = (state == (kIOPSACPowerValue as String))
            let level = desc[kIOPSCurrentCapacityKey as String] as? Int ?? batteryLevel
            let changed = charging != isCharging
            let wasReady = ready

            DispatchQueue.main.async {
                self.batteryLevel = level
                self.isCharging = charging
                if changed && wasReady { self.onChargeChange?(charging) }

                // Alerte batterie faible (une seule fois par passage sous le seuil).
                let threshold = Settings.shared.lowBatteryThreshold
                if !charging && Settings.shared.lowBatteryAlert && level <= threshold {
                    if !self.lowNotified {
                        self.lowNotified = true
                        self.onLowBattery?(level)
                    }
                } else if charging || level > threshold {
                    self.lowNotified = false
                }
            }
        }
    }
}
