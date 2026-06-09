import SwiftUI

/// Descente d'encoche pour les messages longs (erreurs, permissions, infos).
/// Les statuts courts et les appareils passent désormais en pilules (voir `IconPill`).
struct BannerView: View {
    let banner: NotchState.Banner
    var notchHeight: CGFloat = 32

    var body: some View {
        VStack(spacing: 0) {
            // Bande de l'encoche : laissée vide pour que le message passe DESSOUS.
            Color.clear.frame(height: notchHeight)
            HStack(spacing: 10) {
                Image(systemName: icon).foregroundStyle(color)
                    .font(.system(size: 16, weight: .semibold))
                Text(message).foregroundStyle(.white)
                    .font(.system(size: 13, weight: .medium)).lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var message: String {
        if case .message(let m) = banner { return m }
        return ""
    }
    private var icon: String {
        if message.hasPrefix("Échec")        { return "exclamationmark.triangle.fill" }
        if message.localizedCaseInsensitiveContains("autorise") { return "lock.shield.fill" }
        return "checkmark.circle.fill"
    }
    private var color: Color {
        if message.hasPrefix("Échec")        { return .red }
        if message.localizedCaseInsensitiveContains("autorise") { return .orange }
        return .green
    }
}
