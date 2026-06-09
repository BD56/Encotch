import SwiftUI
import AppKit

/// Miroir d'une notification système captée en direct, affiché sous l'encoche.
/// Pour les messages, propose un bouton « répondre » directement sur la popup.
struct LiveNotifView: View {
    let notif: NotchState.LiveNotif
    @ObservedObject var state: NotchState
    var notchHeight: CGFloat

    @State private var replyText = ""
    @FocusState private var replyFocused: Bool

    private var canReply: Bool { notif.handle?.isEmpty == false }
    private var isReplying: Bool { state.replyTarget?.key == "live" }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: notchHeight)

            VStack(spacing: 7) {
                HStack(spacing: 10) {
                    appIcon
                        .frame(width: 26, height: 26)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(notif.title.isEmpty ? notif.app : notif.title)
                                .font(.system(size: 12, weight: .semibold)).lineLimit(1)
                            if !notif.app.isEmpty && !notif.title.isEmpty {
                                Text(notif.app)
                                    .font(.system(size: 9)).foregroundStyle(.white.opacity(0.4)).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        if !notif.body.isEmpty {
                            Text(notif.body)
                                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)

                    if canReply && !isReplying {
                        Image(systemName: "arrowshape.turn.up.left.fill")
                            .font(.system(size: 13)).foregroundStyle(.white.opacity(0.8))
                            .contentShape(Rectangle())
                            .onTapGesture { startReply() }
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
                            .onTapGesture { state.cancelReply() }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(.white)
    }

    private func startReply() {
        replyText = ""
        state.beginReply(.init(key: "live", handle: notif.handle ?? ""))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { replyFocused = true }
    }
    private func send() {
        state.sendReply(replyText)
        replyText = ""
    }

    @ViewBuilder private var appIcon: some View {
        if let image = resolvedIcon {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 15)).foregroundStyle(.white.opacity(0.8))
        }
    }

    private var resolvedIcon: NSImage? {
        NSWorkspace.shared.runningApplications
            .first { $0.localizedName == notif.app }?.icon
    }
}
