import SwiftUI

/// Fenêtre de Réglages : une catégorie = un onglet = un fichier (modulaire).
/// Pour ajouter une catégorie : créer sa vue puis l'ajouter ici.
struct SettingsRootView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("Général", systemImage: "gearshape") }
            BehaviorSettingsView()
                .tabItem { Label("Comportement", systemImage: "hand.draw") }
            HUDSettingsView()
                .tabItem { Label("HUD", systemImage: "slider.horizontal.3") }
            BatterySettingsView()
                .tabItem { Label("Batterie", systemImage: "battery.75percent") }
            NotificationsSettingsView()
                .tabItem { Label("Notifications", systemImage: "bell") }
            TimerSettingsView()
                .tabItem { Label("Minuteur", systemImage: "timer") }
        }
        .frame(width: 480, height: 340)
    }
}
