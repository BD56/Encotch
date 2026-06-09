import Foundation
import Combine

/// Réglages persistants de l'app (UserDefaults). Source unique de vérité pour
/// toutes les options modifiables. Singleton observable par l'UI des Réglages.
final class Settings: ObservableObject {
    static let shared = Settings()

    // Comportement
    @Published var swipeNatural: Bool { didSet { save("swipeNatural", swipeNatural) } }
    @Published var pausePersistence: Double { didSet { save("pausePersistence", pausePersistence) } }
    @Published var defaultCollapsedMode: NotchState.CollapsedMode { didSet { save("defaultCollapsedMode", defaultCollapsedMode.rawValue) } }

    // HUD volume / luminosité
    @Published var hudVolumeEnabled: Bool { didSet { save("hudVolumeEnabled", hudVolumeEnabled) } }
    @Published var hudBrightnessEnabled: Bool { didSet { save("hudBrightnessEnabled", hudBrightnessEnabled) } }
    @Published var hudFineSteps: Bool { didSet { save("hudFineSteps", hudFineSteps) } }

    // Minuteur
    @Published var timerSound: Bool { didSet { save("timerSound", timerSound) } }
    @Published var timerSoundName: String { didSet { save("timerSoundName", timerSoundName) } }
    @Published var timerPresets: [Int] { didSet { save("timerPresets", timerPresets) } }

    // Batterie
    @Published var lowBatteryAlert: Bool { didSet { save("lowBatteryAlert", lowBatteryAlert) } }
    @Published var lowBatteryThreshold: Int { didSet { save("lowBatteryThreshold", lowBatteryThreshold) } }

    // Notifications (opt-in, lit le Centre de notifications)
    @Published var notificationsEnabled: Bool { didSet { save("notificationsEnabled", notificationsEnabled) } }
    @Published var hideSystemBanner: Bool { didSet { save("hideSystemBanner", hideSystemBanner) } }

    // Météo : lieu (vide = géoloc par IP)
    @Published var weatherLocation: String { didSet { save("weatherLocation", weatherLocation) } }

    // Démarrage automatique (reflète le LaunchAgent)
    @Published var launchAtLogin: Bool { didSet { LoginItem.setEnabled(launchAtLogin) } }

    /// Pas d'incrément volume/luminosité (fin ou normal).
    var hudStep: Float { hudFineSteps ? 1.0 / 32.0 : 1.0 / 16.0 }

    private let d = UserDefaults.standard

    private init() {
        swipeNatural        = d.object(forKey: "swipeNatural") as? Bool ?? true
        pausePersistence    = d.object(forKey: "pausePersistence") as? Double ?? 8
        hudVolumeEnabled    = d.object(forKey: "hudVolumeEnabled") as? Bool ?? true
        hudBrightnessEnabled = d.object(forKey: "hudBrightnessEnabled") as? Bool ?? true
        hudFineSteps        = d.object(forKey: "hudFineSteps") as? Bool ?? false
        timerSound          = d.object(forKey: "timerSound") as? Bool ?? true
        timerSoundName      = d.string(forKey: "timerSoundName") ?? "Glass"
        timerPresets        = (d.array(forKey: "timerPresets") as? [Int]) ?? [10, 25, 50]
        notificationsEnabled = d.object(forKey: "notificationsEnabled") as? Bool ?? false
        hideSystemBanner    = d.object(forKey: "hideSystemBanner") as? Bool ?? true
        weatherLocation     = d.string(forKey: "weatherLocation") ?? ""
        lowBatteryAlert     = d.object(forKey: "lowBatteryAlert") as? Bool ?? true
        lowBatteryThreshold = d.object(forKey: "lowBatteryThreshold") as? Int ?? 20
        let modeRaw         = d.string(forKey: "defaultCollapsedMode") ?? NotchState.CollapsedMode.auto.rawValue
        defaultCollapsedMode = NotchState.CollapsedMode(rawValue: modeRaw) ?? .auto
        launchAtLogin       = LoginItem.isEnabled
    }

    private func save(_ key: String, _ value: Any) {
        d.set(value, forKey: key)
    }
}
