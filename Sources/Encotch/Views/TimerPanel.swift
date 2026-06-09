import SwiftUI

// MARK: - Onglet Minuteur (déployé)

struct TimerPanel: View {
    @ObservedObject var timer: TimerManager
    @ObservedObject private var settings = Settings.shared
    @State private var customMinutes: Double = 25

    var body: some View {
        Group {
            if timer.isActive {
                runningView
            } else {
                presetView
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var runningView: some View {
        HStack(spacing: 20) {
            ZStack {
                Circle().stroke(.white.opacity(0.18), lineWidth: 6)
                Circle().trim(from: 0, to: timer.progress)
                    .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.5), value: timer.progress)
                Text(timeString(timer.remaining))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
            }
            .frame(width: 92, height: 92)

            VStack(spacing: 16) {
                control(timer.isRunning ? "pause.fill" : "play.fill", 24) { timer.toggle() }
                control("stop.fill", 18) { timer.reset() }
            }
        }
    }

    private var presetView: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                ForEach(Array(settings.timerPresets.enumerated()), id: \.offset) { _, m in
                    Button { timer.start(minutes: Double(m)) } label: {
                        Text("\(m) min")
                            .font(.system(size: 13, weight: .medium))
                            .padding(.vertical, 8).padding(.horizontal, 14)
                            .background(.white.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 12) {
                SettingSlider(value: $customMinutes, range: 1...90)
                Text("\(Int(customMinutes)) min")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    .frame(width: 52, alignment: .trailing)
                Button { timer.start(minutes: customMinutes) } label: {
                    Image(systemName: "play.fill").font(.system(size: 14))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func control(_ name: String, _ size: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: size, weight: .medium))
        }
        .buttonStyle(.plain).foregroundStyle(.white)
    }
}

// MARK: - Pilule live (minuteur replié) : anneau à gauche, temps à droite

struct TimerCompact: View {
    @ObservedObject var timer: TimerManager
    let notchWidth: CGFloat
    let notchHeight: CGFloat

    var body: some View {
        PillCluster(notchWidth: notchWidth, notchHeight: notchHeight) {
            ZStack {
                Circle().stroke(.white.opacity(0.25), lineWidth: 3)
                Circle().trim(from: 0, to: timer.progress)
                    .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.5), value: timer.progress)
            }
            .frame(width: 16, height: 16)
        } trailing: {
            Text(timeString(timer.remaining))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
    }
}
