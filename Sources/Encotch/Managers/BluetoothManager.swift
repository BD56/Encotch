import Foundation
import IOBluetooth

/// Détecte la connexion d'appareils Bluetooth (AirPods, casques, etc.).
final class BluetoothManager: NSObject, ObservableObject {
    @Published var lastConnected: String?

    /// Appelé quand un appareil se connecte, avec son nom.
    var onConnect: ((String) -> Void)?

    /// Dernière connexion par nom (anti-doublon : AirPods = plusieurs événements).
    private var recentConnections: [String: Date] = [:]

    override init() {
        super.init()
        IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(deviceConnected(_:device:))
        )
    }

    @objc private func deviceConnected(_ notification: IOBluetoothUserNotification,
                                       device: IOBluetoothDevice) {
        // Ignore les sous-appareils sans vrai nom (ex. services HID des AirPods)
        // qui généraient une 2e pilule « Appareil Bluetooth » parasite.
        guard let name = device.name, !name.isEmpty else { return }
        DispatchQueue.main.async {
            // Anti-doublon : un même appareil émet souvent plusieurs connexions
            // rapprochées → on n'affiche qu'une fois dans une fenêtre de 8 s.
            let now = Date()
            if let last = self.recentConnections[name], now.timeIntervalSince(last) < 8 { return }
            self.recentConnections[name] = now
            self.lastConnected = name
            self.onConnect?(name)
        }
    }
}
