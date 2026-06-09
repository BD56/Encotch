import SwiftUI

/// Fond dégradé selon la météo + jour/nuit. Utilisé pour remplir l'île sur
/// l'onglet Météo. Une particule légère (pluie/neige) se superpose au contenu.
enum WeatherBackground {
    static func gradient(code: Int, isDay: Bool) -> LinearGradient {
        LinearGradient(colors: colors(code: code, isDay: isDay), startPoint: .top, endPoint: .bottom)
    }

    static func colors(code: Int, isDay: Bool) -> [Color] {
        switch WeatherManager.sky(for: code) {
        case .clear:
            return isDay ? [Color(red: 0.16, green: 0.45, blue: 0.80), Color(red: 0.10, green: 0.28, blue: 0.55)]
                         : [Color(red: 0.05, green: 0.07, blue: 0.18), Color(red: 0.02, green: 0.03, blue: 0.10)]
        case .cloudy:
            return isDay ? [Color(red: 0.33, green: 0.40, blue: 0.50), Color(red: 0.17, green: 0.22, blue: 0.30)]
                         : [Color(red: 0.12, green: 0.14, blue: 0.20), Color(red: 0.06, green: 0.07, blue: 0.11)]
        case .fog:
            return [Color(red: 0.34, green: 0.36, blue: 0.40), Color(red: 0.18, green: 0.20, blue: 0.23)]
        case .rain:
            return [Color(red: 0.20, green: 0.28, blue: 0.40), Color(red: 0.08, green: 0.12, blue: 0.20)]
        case .thunder:
            return [Color(red: 0.18, green: 0.18, blue: 0.28), Color(red: 0.04, green: 0.04, blue: 0.09)]
        case .snow:
            return isDay ? [Color(red: 0.45, green: 0.52, blue: 0.62), Color(red: 0.27, green: 0.32, blue: 0.41)]
                         : [Color(red: 0.16, green: 0.19, blue: 0.26), Color(red: 0.08, green: 0.10, blue: 0.15)]
        }
    }
}

