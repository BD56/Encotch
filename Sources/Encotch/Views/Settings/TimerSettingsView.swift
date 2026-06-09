import SwiftUI
import AppKit

struct TimerSettingsView: View {
    @ObservedObject private var settings = Settings.shared

    private let sounds = ["Basso", "Blow", "Bottle", "Frog", "Funk", "Glass",
                          "Hero", "Morse", "Ping", "Pop", "Purr", "Sosumi",
                          "Submarine", "Tink"]

    var body: some View {
        Form {
            Section("Présets (minutes)") {
                ForEach(settings.timerPresets.indices, id: \.self) { i in
                    if i < settings.timerPresets.count {
                        HStack {
                            Stepper(value: presetBinding(i), in: 1...180) {
                                Text("\(settings.timerPresets[i]) min")
                            }
                            Button(role: .destructive) {
                                settings.timerPresets.remove(at: i)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.red)
                        }
                    }
                }
                Button {
                    settings.timerPresets.append(15)
                } label: {
                    Label("Ajouter un préset", systemImage: "plus")
                }
            }

            Section("Son de fin") {
                Toggle("Activer le son", isOn: $settings.timerSound)
                Picker("Son", selection: $settings.timerSoundName) {
                    ForEach(sounds, id: \.self) { Text($0).tag($0) }
                }
                .disabled(!settings.timerSound)
                .onChange(of: settings.timerSoundName) { _, name in
                    NSSound(named: name)?.play()
                }
            }
        }
        .formStyle(.grouped)
    }

    private func presetBinding(_ i: Int) -> Binding<Int> {
        Binding(
            get: { i < settings.timerPresets.count ? settings.timerPresets[i] : 0 },
            set: { newValue in
                guard i < settings.timerPresets.count else { return }
                var arr = settings.timerPresets
                arr[i] = newValue
                settings.timerPresets = arr
            }
        )
    }
}
