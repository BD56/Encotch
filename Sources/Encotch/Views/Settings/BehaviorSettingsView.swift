import SwiftUI

struct BehaviorSettingsView: View {
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        Form {
            Section("Navigation") {
                Toggle("Sens du swipe naturel", isOn: $settings.swipeNatural)
                Picker("Mode plié par défaut", selection: $settings.defaultCollapsedMode) {
                    ForEach(NotchState.CollapsedMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
            }

            Section("Lecteur") {
                VStack(alignment: .leading) {
                    HStack {
                        Text("Affichage en pause")
                        Spacer()
                        Text("\(Int(settings.pausePersistence)) s").foregroundStyle(.secondary)
                    }
                    Slider(value: $settings.pausePersistence, in: 2...20, step: 1)
                }
            }
        }
        .formStyle(.grouped)
    }
}
