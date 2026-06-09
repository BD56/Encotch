import SwiftUI

/// Onglet Météo : conditions actuelles + lever/coucher, prévisions horaires et
/// par jour. Fond dégradé (géré par l'île) + particules pluie/neige.
struct WeatherPanel: View {
    @ObservedObject var weather: WeatherManager
    @ObservedObject var state: NotchState
    @State private var editingLoc = false
    @State private var locText = ""
    @FocusState private var locFocused: Bool

    var body: some View {
        // Le fond (dégradé + effets SpriteKit) est dessiné par l'île ; ici, le contenu.
        Group {
            if let now = weather.now {
                content(now)
            } else if weather.loading {
                state("arrow.triangle.2.circlepath", "Chargement de la météo…") { startEditLocation() }
            } else {
                state("cloud.slash", "Météo indisponible — touchez pour choisir un lieu") { startEditLocation() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .overlay(alignment: .top) { if editingLoc { locationEditor } }
        .onAppear { weather.startIfNeeded() }
    }

    // MARK: - Choix du lieu

    private var locationEditor: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
            TextField("Ville (vide = auto)", text: $locText)
                .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(.white)
                .focused($locFocused).onSubmit { commitLocation() }
                .frame(minWidth: 120)
            Image(systemName: "checkmark.circle.fill").font(.system(size: 16)).foregroundStyle(.blue)
                .contentShape(Rectangle()).onTapGesture { commitLocation() }
            Image(systemName: "location.fill").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                .contentShape(Rectangle()).onTapGesture { locText = ""; commitLocation() }
                .help("Localisation automatique (IP)")
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(.black.opacity(0.55), in: Capsule())
        .padding(.top, 4)
    }

    private func startEditLocation() {
        locText = Settings.shared.weatherLocation
        editingLoc = true
        state.pinned = true
        state.onKeyboardFocus?(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { locFocused = true }
    }
    private func commitLocation() {
        editingLoc = false
        state.onKeyboardFocus?(false)
        weather.setLocation(locText)
    }

    private func content(_ now: WeatherNow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Actuel + détails
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 8) {
                        Image(systemName: WeatherManager.symbol(for: now.code, day: now.isDay))
                            .symbolRenderingMode(.multicolor).font(.system(size: 30))
                        Text("\(now.tempC)°").font(.system(size: 32, weight: .semibold, design: .rounded))
                    }
                    Text(WeatherManager.label(for: now.code)).font(.system(size: 12, weight: .medium))
                    HStack(spacing: 3) {
                        Image(systemName: "mappin").font(.system(size: 9))
                        Text(now.area.isEmpty ? "Choisir un lieu" : now.area)
                            .font(.system(size: 10)).lineLimit(1)
                        Image(systemName: "pencil").font(.system(size: 8))
                    }
                    .foregroundStyle(.white.opacity(0.6))
                    .contentShape(Rectangle())
                    .onTapGesture { startEditLocation() }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    detail("thermometer.medium", "\(now.feelsLikeC)°")
                    detail("humidity.fill", "\(now.humidity) %")
                    detail("wind", "\(now.windKmph) km/h")
                    detail("umbrella.fill", "\(now.chanceOfRain) %")
                }
                .font(.system(size: 11, weight: .medium))
            }

            // Lever / coucher
            if !now.sunrise.isEmpty {
                HStack(spacing: 14) {
                    detail("sunrise.fill", now.sunrise)
                    detail("sunset.fill", now.sunset)
                    Spacer()
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
            }

            // Horaires
            if !weather.hours.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(weather.hours.enumerated()), id: \.element.id) { idx, h in
                            VStack(spacing: 3) {
                                Text(idx == 0 ? "Maint." : "\(h.hour)h")
                                    .font(.system(size: 9)).foregroundStyle(.white.opacity(0.6))
                                Image(systemName: WeatherManager.symbol(for: h.code))
                                    .symbolRenderingMode(.multicolor).font(.system(size: 13))
                                Text("\(h.tempC)°").font(.system(size: 11, weight: .semibold))
                                Text(h.chanceOfRain > 5 ? "\(h.chanceOfRain)%" : " ")
                                    .font(.system(size: 8)).foregroundStyle(Color(red: 0.5, green: 0.8, blue: 1))
                            }
                            .frame(width: 30)
                        }
                    }
                }
            }

            // Jours
            VStack(spacing: 3) {
                ForEach(weather.days.prefix(3)) { d in
                    HStack(spacing: 8) {
                        Text(dayLabel(d.date)).font(.system(size: 11, weight: .medium)).frame(width: 34, alignment: .leading)
                        Image(systemName: WeatherManager.symbol(for: d.code))
                            .symbolRenderingMode(.multicolor).font(.system(size: 12)).frame(width: 20)
                        if d.chanceOfRain > 5 {
                            Text("\(d.chanceOfRain)%").font(.system(size: 9))
                                .foregroundStyle(Color(red: 0.5, green: 0.8, blue: 1)).frame(width: 30, alignment: .leading)
                        } else {
                            Spacer().frame(width: 30)
                        }
                        Spacer()
                        Text("\(d.maxC)°").font(.system(size: 11, weight: .semibold)).frame(width: 28, alignment: .trailing)
                        Text("\(d.minC)°").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).frame(width: 28, alignment: .trailing)
                    }
                }
            }

            Spacer(minLength: 0)
        }
    }

    private func detail(_ icon: String, _ value: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 9))
            Text(value)
        }
        .foregroundStyle(.white.opacity(0.85))
    }

    private func dayLabel(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Auj." }
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "EEE"
        return f.string(from: date).capitalized.replacingOccurrences(of: ".", with: "")
    }

    private func state(_ icon: String, _ text: String, action: (() -> Void)? = nil) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 26)).foregroundStyle(.white.opacity(0.4))
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { action?() }
    }
}
