import SwiftUI
import AppKit

struct NotificationsSettingsView: View {
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        Form {
            Section {
                Toggle("Afficher les notifications dans l'encoche", isOn: $settings.notificationsEnabled)
                Toggle("Masquer la bannière système (miroir dans l'encoche)", isOn: $settings.hideSystemBanner)
                    .disabled(!settings.notificationsEnabled)
            } footer: {
                Text("Encotch lit le Centre de notifications (app, titre, texte) pour les afficher dans l'encoche. Nécessite l'Accès complet au disque (lecture) et l'Accessibilité (miroir live). Aucune donnée ne quitte votre Mac.")
            }

            if settings.notificationsEnabled {
                Section {
                    Button("Ouvrir les réglages d'Accès complet au disque…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                } footer: {
                    Text("Ajoutez Encotch à la liste, puis relancez l'app si besoin.")
                }
            }
        }
        .formStyle(.grouped)
    }
}
