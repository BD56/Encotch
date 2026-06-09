import SwiftUI

/// Petite batterie dessinée. En charge : un remplissage clair « remonte » en
/// boucle par-dessus le niveau réel → animation de charge fluide.
struct BatteryBadge: View {
    let level: Int        // 0…100
    let charging: Bool
    var warning: Bool = false
    @State private var rise = false

    private let bodyW: CGFloat = 26
    private let bodyH: CGFloat = 13
    private var baseFill: CGFloat { (bodyW - 4) * CGFloat(max(0, min(100, level))) / 100 }

    var body: some View {
        HStack(spacing: 1.5) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .stroke(.white.opacity(0.65), lineWidth: 1.2)
                    .frame(width: bodyW, height: bodyH)

                if charging {
                    fill(width: baseFill, color: .green.opacity(0.4))           // niveau réel
                    fill(width: rise ? baseFill : 2, color: .green)              // remontée animée
                        .animation(.easeInOut(duration: 1.3).repeatForever(autoreverses: false), value: rise)
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: bodyW, alignment: .center)
                        .shadow(radius: 1)
                } else {
                    fill(width: baseFill, color: warning ? .red : (level <= 20 ? .yellow : .white.opacity(0.85)))
                }
            }
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(.white.opacity(0.65))
                .frame(width: 2, height: 5)
        }
        .onAppear { if charging { rise = true } }
    }

    private func fill(width: CGFloat, color: Color) -> some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(color)
            .frame(width: max(2, width), height: bodyH - 4)
            .padding(.leading, 2)
    }
}

/// Info batterie qui flanque l'encoche : statut à gauche, batterie + % à droite.
struct BatteryCompact: View {
    let status: String
    let level: Int
    let charging: Bool
    var warning: Bool = false
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    var body: some View {
        PillCluster(notchWidth: notchWidth, notchHeight: notchHeight) {
            Text(status)
                .font(.system(size: 11, weight: warning ? .semibold : .medium))
                .foregroundStyle(warning ? .red : .white)
                .lineLimit(1).fixedSize()
        } trailing: {
            HStack(spacing: 5) {
                BatteryBadge(level: level, charging: charging, warning: warning)
                Text("\(level) %")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
    }
}
