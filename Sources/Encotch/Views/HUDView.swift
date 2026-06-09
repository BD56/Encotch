import SwiftUI

/// HUD volume / luminosité (remplace celui du système) en PILULES façon Dynamic
/// Island : icône à gauche, mini-barre de niveau à droite.
struct HUDPill: View {
    let hud: NotchState.HUD
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    var body: some View {
        PillCluster(notchWidth: notchWidth, notchHeight: notchHeight) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium)).foregroundStyle(.white)
        } trailing: {
            HUDBar(value: hud.value).frame(width: 74)
        }
    }

    private var icon: String {
        switch hud.kind {
        case .muted:      return "speaker.slash.fill"
        case .brightness: return "sun.max.fill"
        case .volume:
            if hud.value > 0.66 { return "speaker.wave.3.fill" }
            if hud.value > 0.33 { return "speaker.wave.2.fill" }
            if hud.value > 0.0  { return "speaker.wave.1.fill" }
            return "speaker.fill"
        }
    }
}

struct HUDBar: View {
    var value: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.25))
                Capsule().fill(.white)
                    .frame(width: max(0, geo.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 5)
        .animation(.easeOut(duration: 0.15), value: value)
    }
}
