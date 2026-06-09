import SwiftUI

struct HUDSettingsView: View {
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        Form {
            Section("Remplacer le HUD du système") {
                Toggle("Volume", isOn: $settings.hudVolumeEnabled)
                Toggle("Luminosité", isOn: $settings.hudBrightnessEnabled)
            }

            Section {
                Toggle("Pas fin (1/32)", isOn: $settings.hudFineSteps)
            } footer: {
                Text("Crans deux fois plus petits pour un réglage plus précis (équivalent permanent de Maj + Option).")
            }
        }
        .formStyle(.grouped)
    }
}
