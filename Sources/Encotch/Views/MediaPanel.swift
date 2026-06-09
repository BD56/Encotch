import SwiftUI
import AppKit

// MARK: - Panneau Lecture (visualiseur à gauche, infos + progression à droite)

struct MediaPanel: View {
    @ObservedObject var media: MediaManager
    var onVolumeScroll: ((CGFloat) -> Double)? = nil
    @State private var volumeOverlay: Double?
    @State private var volumeHide: DispatchWorkItem?

    var body: some View {
        if media.hasMedia {
            HStack(spacing: 14) {
                visualizer
                    .frame(width: 90, height: 90)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(ScrollCatcher { deltaY in
                        if let v = onVolumeScroll?(deltaY) { showVolume(v) }
                    })
                    .overlay { if let v = volumeOverlay { volumeBadge(v) } }
                    .help("Molette = volume")

                VStack(alignment: .leading, spacing: 5) {
                    Text(media.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text(media.artist).font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6)).lineLimit(1)

                    Spacer(minLength: 2)

                    SeekBar(fraction: fraction) { media.seek(toFraction: $0) }
                    HStack {
                        Text(timeString(media.elapsed))
                        Spacer()
                        Text(timeString(media.duration))
                    }
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))

                    HStack(spacing: 30) {
                        Spacer()
                        control("backward.fill") { media.previous() }
                        control(media.isPlaying ? "pause.fill" : "play.fill", size: 20) { media.togglePlayPause() }
                        control("forward.fill") { media.next() }
                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }
            .frame(maxHeight: .infinity)
        } else {
            VStack(spacing: 6) {
                Image(systemName: "music.note.list").font(.system(size: 28))
                    .foregroundStyle(.white.opacity(0.35))
                Text("Rien en lecture").font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var fraction: Double {
        media.duration > 0 ? min(max(media.elapsed / media.duration, 0), 1) : 0
    }

    @ViewBuilder private var visualizer: some View {
        ZStack {
            if let img = media.artwork {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
            } else {
                RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.08))
                EqualizerBars(animating: media.isPlaying)
            }
        }
    }

    private func control(_ name: String, size: CGFloat = 15, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: size, weight: .medium))
        }
        .buttonStyle(.plain).foregroundStyle(.white)
    }

    // MARK: - Retour visuel du volume sur la pochette

    private func showVolume(_ v: Double) {
        volumeOverlay = v
        volumeHide?.cancel()
        let work = DispatchWorkItem {
            withAnimation(.easeIn(duration: 0.3)) { volumeOverlay = nil }
        }
        volumeHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    private func volumeBadge(_ v: Double) -> some View {
        ZStack {
            Color.black.opacity(0.5)
            VStack(spacing: 8) {
                Image(systemName: v <= 0.001 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 17, weight: .medium)).foregroundStyle(.white)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.3))
                        Capsule().fill(.white).frame(width: max(2, g.size.width * v))
                    }
                }
                .frame(width: 54, height: 4)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}

/// Barre de progression fine et déplaçable (glisser pour naviguer).
struct SeekBar: View {
    var fraction: Double
    var onSeek: (Double) -> Void
    @State private var dragFraction: Double?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let f = dragFraction ?? fraction
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(.white).frame(width: max(0, w * f))
            }
            .frame(height: 4)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in dragFraction = min(max(g.location.x / w, 0), 1) }
                    .onEnded { g in
                        let nf = min(max(g.location.x / w, 0), 1)
                        dragFraction = nil
                        onSeek(nf)
                    }
            )
        }
        .frame(height: 14)
    }
}

func timeString(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let t = Int(seconds)
    return String(format: "%d:%02d", t / 60, t % 60)
}

/// Capte le scroll vertical (molette / 2 doigts) sur la vue qu'il recouvre.
struct ScrollCatcher: NSViewRepresentable {
    var onScroll: (CGFloat) -> Void
    func makeNSView(context: Context) -> NSView {
        let v = Catcher()
        v.onScroll = onScroll
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? Catcher)?.onScroll = onScroll
    }
    final class Catcher: NSView {
        var onScroll: ((CGFloat) -> Void)?
        override func scrollWheel(with event: NSEvent) {
            // Seulement le scroll vertical → volume ; l'horizontal reste pour les onglets.
            if abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) {
                onScroll?(event.scrollingDeltaY)
            } else {
                super.scrollWheel(with: event)
            }
        }
    }
}
