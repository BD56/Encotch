import SwiftUI

struct BatterySettingsView: View {
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        Form {
            Section {
                Toggle("Alerte batterie faible", isOn: $settings.lowBatteryAlert)
                Stepper(value: $settings.lowBatteryThreshold, in: 5...80, step: 5) {
                    Text("Seuil d'alerte : \(settings.lowBatteryThreshold) %")
                }
                .disabled(!settings.lowBatteryAlert)
            } footer: {
                Text("Une alerte s'affiche autour de l'encoche quand la batterie passe sous ce seuil (sur secteur débranché).")
            }
        }
        .formStyle(.grouped)
    }
}
