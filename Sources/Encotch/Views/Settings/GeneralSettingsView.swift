import SwiftUI

struct GeneralSettingsView: View {
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        Form {
            Section {
                Toggle("Lancer Encotch au démarrage de la session", isOn: $settings.launchAtLogin)
            } footer: {
                Text("Encotch se lancera automatiquement à l'ouverture de votre session.")
            }
        }
        .formStyle(.grouped)
    }
}
