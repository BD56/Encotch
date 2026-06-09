import SwiftUI
import AppKit

// MARK: - Pilules latérales (façon Dynamic Island)

/// Métriques partagées des pilules (non générique → utilisable pour `islandSize`).
enum PillMetrics {
    static let halfWidth: CGFloat = 122
    static let gap: CGFloat = 6
    /// Retrait en haut : la pilule ne colle pas le bord haut de l'écran.
    static let topInset: CGFloat = 2
    /// Largeur totale du cluster (deux demi-largeurs + encoche + 2 espaces).
    static func width(notchWidth: CGFloat) -> CGFloat { 2 * halfWidth + notchWidth + 2 * gap }
    /// Bande pilules = hauteur de l'encoche (pas de descente en dessous).
    static func height(notchHeight: CGFloat) -> CGFloat { notchHeight }
}

/// Deux capsules noires détachées de chaque côté de l'encoche (gauche/droite),
/// l'encoche physique restant nue au centre. Le contenu de chaque pilule se
/// dimensionne à son contenu ; les demi-largeurs égales gardent l'encoche centrée.
struct PillCluster<Leading: View, Trailing: View>: View {
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let leading: Leading
    let trailing: Trailing

    init(notchWidth: CGFloat, notchHeight: CGFloat,
         @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.notchWidth = notchWidth
        self.notchHeight = notchHeight
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        // Pilules alignées EN BAS sur le bas de l'encoche ; l'encoche garde sa
        // hauteur. La pilule a un petit retrait en haut (pas collée au bord écran).
        HStack(alignment: .bottom, spacing: PillMetrics.gap) {
            pill(leading).frame(width: PillMetrics.halfWidth, alignment: .trailing)
            NotchShape(bottomRadius: 8).fill(.black)
                .frame(width: notchWidth, height: notchHeight)
            pill(trailing).frame(width: PillMetrics.halfWidth, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
        .frame(height: notchHeight, alignment: .top)
    }

    @ViewBuilder private func pill<C: View>(_ content: C) -> some View {
        content
            .frame(height: pillHeight)
            .padding(.horizontal, 12)
            .background(.black, in: Capsule())
            .fixedSize()
    }

    // Bas de la pilule au niveau du bas de l'encoche, haut retiré du bord écran.
    private var pillHeight: CGFloat { max(notchHeight - PillMetrics.topInset, 16) }
}

// MARK: - Contenus compacts (en pilules)

/// Pilule générique : symbole (gauche) + texte court (droite). Sert aux statuts
/// (« Prêt », « Minuteur terminé »…) et aux appareils Bluetooth/AirPods.
struct IconPill: View {
    let symbol: String
    let text: String
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    var body: some View {
        PillCluster(notchWidth: notchWidth, notchHeight: notchHeight) {
            Image(systemName: symbol)
                .font(.system(size: 14)).foregroundStyle(.white)
        } trailing: {
            Text(text)
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white)
                .lineLimit(1)
        }
    }
}

/// Pilule « live activity » du prochain événement : 📅 (couleur) + titre · compte à rebours.
/// Au survol d'un RAPPEL, une pilule « Terminer » apparaît dessous.
struct CalendarCompact: View {
    let event: CalEvent
    let countdown: String
    var showAction: Bool = false
    var onFinish: () -> Void = {}
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    var body: some View {
        VStack(spacing: 5) {
            PillCluster(notchWidth: notchWidth, notchHeight: notchHeight) {
                Image(systemName: event.isReminder ? "checklist" : "calendar")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(event.color)
            } trailing: {
                HStack(spacing: 5) {
                    Text(shortTitle).font(.system(size: 12, weight: .semibold))
                    Text("·").foregroundStyle(.white.opacity(0.35))
                    Text(countdown).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                }
                .lineLimit(1).foregroundStyle(.white)
            }

            if showAction {
                // Sous la pilule droite (région droite du cluster).
                HStack(spacing: 0) {
                    Spacer().frame(width: PillMetrics.halfWidth + 2 * PillMetrics.gap + notchWidth)
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                        Text(event.isReminder ? "Terminer" : "OK")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11).padding(.vertical, 4)
                    .background(event.color, in: Capsule())
                    .contentShape(Capsule())
                    .onTapGesture { onFinish() }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var shortTitle: String {
        event.title.count > 16 ? String(event.title.prefix(15)) + "…" : event.title
    }
}

struct MediaCompact: View {
    @ObservedObject var media: MediaManager
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    var body: some View {
        PillCluster(notchWidth: notchWidth, notchHeight: notchHeight) {
            artwork
        } trailing: {
            EqualizerBars(animating: media.isPlaying)
        }
    }

    @ViewBuilder private var artwork: some View {
        if let img = media.artwork {
            Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                .frame(width: 20, height: 20)
                .clipShape(RoundedRectangle(cornerRadius: 5))
        } else {
            Image(systemName: "music.note")
                .font(.system(size: 13)).foregroundStyle(.white)
        }
    }
}

/// Aperçu « étagère » en mode plié : icône (pilule gauche), nombre (pilule droite).
struct ShelfCompact: View {
    @ObservedObject var shelf: ShelfManager
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    var body: some View {
        PillCluster(notchWidth: notchWidth, notchHeight: notchHeight) {
            Image(systemName: "tray.full.fill")
                .font(.system(size: 13)).foregroundStyle(.white)
        } trailing: {
            Text("\(shelf.items.count)")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
        }
    }
}

/// Petit équaliseur animé. Se fige (barres basses) quand `animating` est faux.
struct EqualizerBars: View {
    var animating: Bool = true
    @State private var animate = false
    private let maxHeights: [CGFloat] = [16, 11, 15, 9]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<4, id: \.self) { i in
                Capsule().fill(.white)
                    .frame(width: 3, height: animate ? maxHeights[i] : 5)
            }
        }
        .frame(height: 18)
        .onAppear { updateAnimation() }
        .onChange(of: animating) { _, _ in updateAnimation() }
    }

    private func updateAnimation() {
        if animating {
            withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) {
                animate = true
            }
        } else {
            withAnimation(.easeInOut(duration: 0.25)) {
                animate = false
            }
        }
    }
}
