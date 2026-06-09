import Foundation
import SwiftUI

/// Météo actuelle.
struct WeatherNow: Equatable {
    let tempC: Int
    let feelsLikeC: Int
    let code: Int
    let area: String
    let humidity: Int
    let windKmph: Int
    let precipMM: Double
    let chanceOfRain: Int
    let sunrise: String
    let sunset: String
    let isDay: Bool
}

/// Prévision horaire (tranche de 3 h).
struct WeatherHour: Identifiable, Equatable {
    let id: String
    let hour: Int
    let tempC: Int
    let code: Int
    let chanceOfRain: Int
}

/// Prévision d'un jour.
struct WeatherDay: Identifiable, Equatable {
    let id: String
    let date: Date
    let maxC: Int
    let minC: Int
    let code: Int
    let chanceOfRain: Int
}

/// Récupère la météo via wttr.in (gratuit, sans clé, géoloc par IP → aucune
/// permission). Rafraîchit toutes les 30 min. Fournit actuel + horaires + jours.
final class WeatherManager: ObservableObject {
    @Published var now: WeatherNow?
    @Published var hours: [WeatherHour] = []
    @Published var days: [WeatherDay] = []
    @Published var loading = false
    @Published var failed = false

    private var timer: Timer?
    private var started = false

    /// Scène SpriteKit PERSISTANTE (évite que l'animation se réinitialise quand le
    /// panneau météo est recréé pendant les transitions d'onglets). Reconfigurée
    /// seulement quand la météo (catégorie/jour-nuit) change réellement.
    let scene = WeatherScene(size: CGSize(width: 540, height: 240))
    private var appliedSky: Sky?
    private var appliedDay: Bool?

    func applySky() {
        guard let now else { return }
        let sky = WeatherManager.sky(for: now.code)
        guard sky != appliedSky || now.isDay != appliedDay else { return }
        appliedSky = sky; appliedDay = now.isDay
        scene.configure(sky: sky, isDay: now.isDay)
    }

    func startIfNeeded() {
        guard !started else { return }
        started = true
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    /// Change le lieu (vide = géoloc par IP) et recharge.
    func setLocation(_ loc: String) {
        Settings.shared.weatherLocation = loc.trimmingCharacters(in: .whitespacesAndNewlines)
        now = nil; hours = []; days = []   // affiche le chargement
        refresh()
    }

    func refresh() {
        let loc = Settings.shared.weatherLocation.trimmingCharacters(in: .whitespacesAndNewlines)
        let path = loc.isEmpty ? "" : (loc.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")
        guard let url = URL(string: "https://wttr.in/\(path)?format=j1") else { return }
        var req = URLRequest(url: url)
        req.setValue("curl/8", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 12
        loading = true
        URLSession.shared.dataTask(with: req) { [weak self] data, _, err in
            guard let self else { return }
            guard let data, err == nil, let parsed = WeatherManager.parse(data) else {
                DispatchQueue.main.async { self.loading = false; self.failed = (self.now == nil) }
                return
            }
            DispatchQueue.main.async {
                self.now = parsed.now
                self.hours = parsed.hours
                self.days = parsed.days
                self.loading = false
                self.failed = false
            }
        }.resume()
    }

    private static func parse(_ data: Data) -> (now: WeatherNow, hours: [WeatherHour], days: [WeatherDay])? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cc = (json["current_condition"] as? [[String: Any]])?.first,
              let weather = json["weather"] as? [[String: Any]] else { return nil }
        func int(_ d: [String: Any], _ k: String) -> Int { Int((d[k] as? String) ?? "") ?? 0 }
        func dbl(_ d: [String: Any], _ k: String) -> Double { Double((d[k] as? String) ?? "") ?? 0 }

        let cal = Calendar.current
        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd"; df.locale = Locale(identifier: "en_US_POSIX")
        let nowDate = Date()
        let nowMinutes = cal.component(.hour, from: nowDate) * 60 + cal.component(.minute, from: nowDate)

        // Horaires (aujourd'hui + demain), à partir de l'heure courante.
        var hours: [WeatherHour] = []
        for w in weather.prefix(2) {
            let dayDate = df.date(from: (w["date"] as? String) ?? "") ?? nowDate
            let isToday = cal.isDateInToday(dayDate)
            for h in (w["hourly"] as? [[String: Any]] ?? []) {
                let timeStr = (h["time"] as? String) ?? "0"
                let hour = (Int(timeStr) ?? 0) / 100
                if isToday && hour + 3 < nowMinutes / 60 { continue }   // tranches passées
                hours.append(WeatherHour(id: "\((w["date"] as? String) ?? "")-\(timeStr)",
                                         hour: hour, tempC: int(h, "tempC"),
                                         code: int(h, "weatherCode"), chanceOfRain: int(h, "chanceofrain")))
            }
        }
        hours = Array(hours.prefix(8))

        // Astronomie (aujourd'hui).
        let astro = ((weather.first?["astronomy"]) as? [[String: Any]])?.first
        let sunrise = (astro?["sunrise"] as? String) ?? ""
        let sunset = (astro?["sunset"] as? String) ?? ""
        let isDay: Bool = {
            if let sr = minutes(from: sunrise), let ss = minutes(from: sunset) {
                return nowMinutes >= sr && nowMinutes < ss
            }
            let h = nowMinutes / 60; return h >= 7 && h < 20
        }()

        let area = ((json["nearest_area"] as? [[String: Any]])?.first?["areaName"] as? [[String: Any]])?
            .first?["value"] as? String ?? ""
        let now = WeatherNow(tempC: int(cc, "temp_C"), feelsLikeC: int(cc, "FeelsLikeC"),
                             code: int(cc, "weatherCode"), area: area,
                             humidity: int(cc, "humidity"), windKmph: int(cc, "windspeedKmph"),
                             precipMM: dbl(cc, "precipMM"), chanceOfRain: hours.first?.chanceOfRain ?? 0,
                             sunrise: sunrise, sunset: sunset, isDay: isDay)

        var days: [WeatherDay] = []
        for w in weather.prefix(4) {
            let dateStr = (w["date"] as? String) ?? ""
            let date = df.date(from: dateStr) ?? nowDate
            let hourly = w["hourly"] as? [[String: Any]]
            let code = (hourly != nil && hourly!.count > 4) ? int(hourly![4], "weatherCode") : 0
            let rain = (hourly?.map { int($0, "chanceofrain") }.max()) ?? 0
            days.append(WeatherDay(id: dateStr, date: date, maxC: int(w, "maxtempC"),
                                   minC: int(w, "mintempC"), code: code, chanceOfRain: rain))
        }
        return (now, hours, days)
    }

    /// Minutes depuis minuit pour une heure « 06:12 AM ».
    private static func minutes(from t: String) -> Int? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "hh:mm a"
        guard let d = f.date(from: t) else { return nil }
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    // MARK: - Mapping code météo → symbole SF + libellé FR

    static func symbol(for code: Int, day: Bool = true) -> String {
        switch code {
        case 113:                          return day ? "sun.max.fill" : "moon.stars.fill"
        case 116:                          return day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 119, 122:                     return "cloud.fill"
        case 143, 248, 260:                return "cloud.fog.fill"
        case 176, 263, 266, 293, 296, 353: return day ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 299, 302, 305, 308, 356, 359: return "cloud.rain.fill"
        case 200, 386, 389, 392, 395:      return "cloud.bolt.rain.fill"
        case 179, 182, 185, 227, 230, 320, 323, 326, 329, 332, 335, 338, 368, 371:
                                           return "cloud.snow.fill"
        case 281, 284, 311, 314, 317, 350, 362, 365, 374, 377:
                                           return "cloud.sleet.fill"
        default:                           return "cloud.fill"
        }
    }

    static func label(for code: Int) -> String {
        switch code {
        case 113:                          return "Ensoleillé"
        case 116:                          return "Partiellement nuageux"
        case 119:                          return "Nuageux"
        case 122:                          return "Couvert"
        case 143, 248, 260:                return "Brouillard"
        case 176, 263, 266, 293, 296, 353: return "Bruine"
        case 299, 302, 305, 308, 356, 359: return "Pluie"
        case 200, 386, 389, 392, 395:      return "Orage"
        case 179, 182, 185, 227, 230, 320, 323, 326, 329, 332, 335, 338, 368, 371:
                                           return "Neige"
        case 281, 284, 311, 314, 317, 350, 362, 365, 374, 377:
                                           return "Pluie verglaçante"
        default:                           return "Nuageux"
        }
    }

    /// Catégorie pour le fond (dégradé + animation).
    enum Sky { case clear, cloudy, fog, rain, thunder, snow }
    static func sky(for code: Int) -> Sky {
        switch code {
        case 113, 116:                     return .clear
        case 119, 122:                     return .cloudy
        case 143, 248, 260:                return .fog
        case 200, 386, 389, 392, 395:      return .thunder
        case 179, 182, 185, 227, 230, 320, 323, 326, 329, 332, 335, 338, 368, 371,
             281, 284, 311, 314, 317, 350, 362, 365, 374, 377:
                                           return .snow
        default:                           return .rain
        }
    }
}
