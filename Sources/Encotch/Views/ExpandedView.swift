import SwiftUI

// MARK: - Île déployée : onglets icônes sur la ligne de menus + contenu

struct ExpandedContent: View {
    @ObservedObject var state: NotchState
    var notchWidth: CGFloat
    var notchHeight: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            // Bande de l'encoche : onglets à GAUCHE, réglages à DROITE, et un trou
            // central de la largeur de l'encoche pour que rien ne passe dessous.
            HStack(spacing: 0) {
                HStack(spacing: 1) {
                    ForEach(NotchState.Tab.allCases) { tab in
                        TabIcon(tab: tab, selected: state.tab == tab) { state.selectTab(tab) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Color.clear.frame(width: notchWidth + 8)   // réserve l'encoche

                HStack(spacing: 6) {
                    // Indicateur du mode plié (change au swipe 2 doigts sur la bande).
                    HStack(spacing: 4) {
                        Image(systemName: state.collapsedMode.icon)
                        Text(state.collapsedMode.label)
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)

                    // Bouton Réglages → ouvre la vraie fenêtre.
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                        .onTapGesture { SettingsWindowController.shared.show() }
                        .help("Réglages")
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 10)
            .frame(height: notchHeight)

            // Contenu : carrousel gestuel (glisse dans le sens du swipe, boucle).
            TabCarousel(state: state)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
    }
}

/// Carrousel à 3 panneaux (précédent | courant | suivant). Au signal de navigation,
/// il glisse dans le sens demandé puis « snap » sans animation et valide l'onglet —
/// glissement gestuel fluide et bouclant, déterministe.
struct TabCarousel: View {
    @ObservedObject var state: NotchState
    @State private var slideX: CGFloat = 0
    @State private var width: CGFloat = 1
    private let tabs = NotchState.Tab.allCases

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let cur = tabs.firstIndex(of: state.tab) ?? 0
            HStack(spacing: 0) {
                panel(tabs[(cur - 1 + tabs.count) % tabs.count]).frame(width: w, height: geo.size.height)
                panel(tabs[cur]).frame(width: w, height: geo.size.height)
                panel(tabs[(cur + 1) % tabs.count]).frame(width: w, height: geo.size.height)
            }
            .offset(x: -w + slideX)
            .onAppear { width = w }
            .onChange(of: w) { _, newWidth in width = newWidth }
        }
        .onChange(of: state.navDir) { _, dir in
            guard dir != 0 else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                slideX = dir > 0 ? -width : width
            } completion: {
                let cur = tabs.firstIndex(of: state.tab) ?? 0
                state.tab = tabs[(cur + dir + tabs.count) % tabs.count]
                slideX = 0
                state.navDir = 0
            }
        }
    }

    @ViewBuilder
    private func panel(_ tab: NotchState.Tab) -> some View {
        Group {
            switch tab {
            case .media:         MediaPanel(media: state.media) { state.nudgeVolume($0) }
            case .calendar:      CalendarPanel(calendar: state.calendar, state: state)
            case .weather:       WeatherPanel(weather: state.weather, state: state)
            case .timer:         TimerPanel(timer: state.timer)
            case .shelf:         ShelfPanel(shelf: state.shelf, clipboard: state.clipboard)
            case .notifications: NotificationsPanel(reader: state.notifications, state: state)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }
}

struct TabIcon: View {
    let tab: NotchState.Tab
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Image(systemName: tab.icon)
            .font(.system(size: 12, weight: .semibold))
            .frame(width: 25, height: 22)
            .background(selected ? Color.white.opacity(0.18) : Color.white.opacity(0.001),
                        in: RoundedRectangle(cornerRadius: 6))
            .foregroundStyle(selected ? .white : .white.opacity(0.55))
            .contentShape(Rectangle())
            .onTapGesture { action() }
            .help(tab.title)
    }
}
