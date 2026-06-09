import SwiftUI

/// Curseur à base de geste (fonctionne dans la fenêtre non-activante de l'encoche,
/// contrairement au `Slider` natif). Encore utilisé par le panneau Minuteur.
struct SettingSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let frac = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2)).frame(height: 4)
                Capsule().fill(.white).frame(width: max(0, w * frac), height: 4)
                Circle().fill(.white).frame(width: 13, height: 13)
                    .offset(x: max(0, min(w - 13, w * frac - 6.5)))
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    let f = min(max(g.location.x / w, 0), 1)
                    let raw = range.lowerBound + f * (range.upperBound - range.lowerBound)
                    let stepped = (raw / step).rounded() * step
                    value = min(max(stepped, range.lowerBound), range.upperBound)
                }
            )
        }
        .frame(height: 16)
    }
}
