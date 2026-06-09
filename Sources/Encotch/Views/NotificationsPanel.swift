import SwiftUI
import AppKit

// MARK: - Onglet Notifications (déployé)

struct NotificationsPanel: View {
    @ObservedObject var reader: NotificationReader
    @ObservedObject var state: NotchState
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        Group {
            if !settings.notificationsEnabled {
                empty("bell.slash", "Notifications désactivées",
                      "Touchez ici pour ouvrir les Réglages d'Encotch (⚙️) → Notifications.") {
                    SettingsWindowController.shared.show()
                }
            } else if !reader.available {
                empty("lock.shield", "Accès complet au disque requis",
                      "Touchez ici pour ouvrir les réglages système, puis ajoutez Encotch.") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                        NSWorkspace.shared.open(url)
                    }
                }
            } else if reader.notifications.isEmpty {
                empty("bell", "Aucune notification récente", "")
            } else {
                VStack(spacing: 5) {
                    HStack {
                        Text("Notifications")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        HStack(spacing: 3) {
                            Image(systemName: "trash").font(.system(size: 9))
                            Text("Tout effacer").font(.system(size: 10))
                        }
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(.white.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                        .onTapGesture { reader.clearAll() }
                    }
                    .padding(.horizontal, 4)

                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(reader.notifications) { notif in
                                NotifRow(state: state, notif: notif) { reader.dismiss(notif.id) }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
    }

    private func empty(_ icon: String, _ title: String, _ subtitle: String,
                       action: (() -> Void)? = nil) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 26)).foregroundStyle(.white.opacity(0.35))
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7))
            if !subtitle.isEmpty {
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onTapGesture { action?() }
    }
}

struct NotifRow: View {
    @ObservedObject var state: NotchState
    let notif: AppNotif
    var onDelete: () -> Void
    @State private var hover = false
    @State private var replyText = ""
    @FocusState private var replyFocused: Bool

    private var canReply: Bool { notif.isMessage && (notif.handle?.isEmpty == false) }
    private var rowKey: String { "row-\(notif.id)" }
    private var isReplying: Bool { state.replyTarget?.key == rowKey }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                appIcon
                    .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(notif.title)
                            .font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(relativeTime(notif.date))
                            .font(.system(size: 9)).foregroundStyle(.white.opacity(0.4))
                    }
                    Text(notif.body.isEmpty ? notif.subtitle : notif.body)
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                }

                if hover && !isReplying {
                    if canReply {
                        Image(systemName: "arrowshape.turn.up.left.fill")
                            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                            .contentShape(Rectangle())
                            .onTapGesture { startReply() }
                    }
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15)).foregroundStyle(.white.opacity(0.55))
                        .contentShape(Rectangle())
                        .onTapGesture { onDelete() }
                }
            }

            if isReplying {
                HStack(spacing: 6) {
                    TextField("Répondre…", text: $replyText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .focused($replyFocused)
                        .onSubmit { send() }
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(.white.opacity(0.12), in: Capsule())
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 20)).foregroundStyle(.blue)
                        .contentShape(Rectangle())
                        .onTapGesture { send() }
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                        .contentShape(Rectangle())
                        .onTapGesture { cancel() }
                }
            }
        }
        .padding(8)
        .background(.white.opacity(hover || isReplying ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { if !isReplying { open() } }
    }

    private func startReply() {
        replyText = ""
        state.beginReply(.init(key: rowKey, handle: notif.handle ?? ""))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { replyFocused = true }
    }
    private func send() {
        state.sendReply(replyText)
        replyText = ""
    }
    private func cancel() {
        replyText = ""
        state.cancelReply()
    }

    @ViewBuilder private var appIcon: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: notif.bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable().aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: "app.fill").foregroundStyle(.white.opacity(0.4))
        }
    }

    private func open() {
        if let s = notif.openURL, let url = URL(string: s) {
            NSWorkspace.shared.open(url)
        } else if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: notif.bundleID) {
            NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

private func relativeTime(_ date: Date) -> String {
    let s = Int(Date().timeIntervalSince(date))
    if s < 60 { return "à l'instant" }
    if s < 3600 { return "\(s / 60) min" }
    if s < 86400 { return "\(s / 3600) h" }
    return "\(s / 86400) j"
}
