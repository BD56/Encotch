import SwiftUI
import AppKit

/// Onglet Agenda : calendrier mensuel (grille) à gauche + événements/rappels du
/// jour sélectionné à droite, avec ajout rapide, édition du titre, complétion et
/// suppression. Gère les états de permission.
struct CalendarPanel: View {
    @ObservedObject var calendar: CalendarManager
    @ObservedObject var state: NotchState
    @State private var month = Date()
    @State private var selected = Date()

    // Ajout rapide / édition inline.
    @State private var adding = false
    @State private var newTitle = ""
    @State private var newMinutes = 9 * 60
    @State private var newIsReminder = false
    @State private var newAllDay = false
    @State private var newDurIndex = 1          // index dans `durations` (1 h)
    @State private var newCalIndex = 0          // index dans `currentCalendars`
    @State private var newAlertIndex = 0        // index dans `alerts`
    @State private var editingEvent: CalEvent?  // nil = création ; sinon = édition
    @FocusState private var focusedField: Field?
    private enum Field { case add }

    private let durations = [30, 60, 90, 120, 180]
    private let durationLabels = ["30 min", "1 h", "1 h 30", "2 h", "3 h"]
    private let alerts: [Int?] = [nil, 0, 5, 15, 30, 60, 1440]
    private let alertLabels = ["Aucune", "À l'heure", "5 min", "15 min", "30 min", "1 h", "1 j"]
    private var currentCalendars: [CalendarManager.CalChoice] {
        newIsReminder ? calendar.reminderLists : calendar.eventCalendars
    }

    private var cal: Calendar { CalendarManager.calendar }

    var body: some View {
        Group {
            if calendar.authorized {
                calendarView
            } else if calendar.denied {
                empty("calendar.badge.exclamationmark", "Accès au calendrier refusé",
                      "Touchez ici pour ouvrir Réglages › Confidentialité › Calendriers.") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                        NSWorkspace.shared.open(url)
                    }
                }
            } else {
                empty("calendar", "Agenda",
                      "Touchez ici pour autoriser Encotch à lire votre calendrier.") {
                    calendar.requestAccess()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .onAppear { calendar.load(month: month) }
    }

    // MARK: - Vue calendrier

    private var calendarView: some View {
        HStack(spacing: 12) {
            monthSide.frame(width: 244)
            Rectangle().fill(.white.opacity(0.1)).frame(width: 1)
            daySide
        }
    }

    private var monthSide: some View {
        VStack(spacing: 4) {
            HStack {
                chevron("chevron.left") { changeMonth(-1) }
                Spacer()
                Text(monthTitle).font(.system(size: 12, weight: .semibold))
                Spacer()
                chevron("chevron.right") { changeMonth(1) }
            }
            HStack(spacing: 0) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, s in
                    Text(s).font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.4))
                        .frame(maxWidth: .infinity)
                }
            }
            grid
        }
    }

    private var grid: some View {
        let days = gridDays
        return VStack(spacing: 1) {
            ForEach(0..<6, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { col in
                        let date = days[row * 7 + col]
                        DayCell(date: date,
                                inMonth: cal.isDate(date, equalTo: month, toGranularity: .month),
                                isToday: cal.isDateInToday(date),
                                isSelected: cal.isDate(date, inSameDayAs: selected),
                                dots: calendar.dotColors(on: date))
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                            // Pendant l'ouverture du formulaire, choisir un jour
                            // re-cible l'item (déplacement de date) sans fermer.
                            .onTapGesture { selected = date }
                    }
                }
            }
        }
    }

    private var daySide: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(dayHeader)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                Image(systemName: adding ? "xmark" : "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 20, height: 18)
                    .contentShape(Rectangle())
                    .onTapGesture { adding ? endEditing() : startAdd() }
            }

            if adding {
                ScrollView { addForm }
            } else {
                let evs = calendar.events(on: selected)
                if evs.isEmpty {
                    Spacer()
                    Text("Aucun événement")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
                        .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(evs) { ev in
                                EventRow(event: ev, calendar: calendar) { startEdit(ev) }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Ajout rapide

    private var addForm: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Titre…", text: $newTitle)
                .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(.white)
                .focused($focusedField, equals: .add)
                .onSubmit { commitCreate() }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))

            // Jour cible (touchez un jour dans la grille pour le changer).
            HStack(spacing: 4) {
                Image(systemName: "calendar").font(.system(size: 9))
                Text(dayHeader).font(.system(size: 10, weight: .medium))
                Text("· touchez la grille").font(.system(size: 9)).foregroundStyle(.white.opacity(0.3))
            }
            .foregroundStyle(.white.opacity(0.6))

            HStack(spacing: 6) {
                if editingEvent == nil {     // le type ne change pas en édition
                    typeChip("Évén.", !newIsReminder) { newIsReminder = false; newCalIndex = 0 }
                    typeChip("Rappel", newIsReminder) { newIsReminder = true; newCalIndex = 0 }
                }
                Spacer(minLength: 0)
                typeChip("Journée", newAllDay) { newAllDay.toggle() }
            }

            if !newAllDay {
                HStack(spacing: 6) {
                    Text("À").font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                    stepper("minus") { adjustTime(-15) }
                    Text(timeString).font(.system(size: 11, weight: .semibold, design: .rounded)).frame(width: 38)
                    stepper("plus") { adjustTime(15) }
                    if !newIsReminder {
                        Spacer(minLength: 0)
                        cycleChip("clock", durationLabels[newDurIndex]) {
                            newDurIndex = (newDurIndex + 1) % durations.count
                        }
                    }
                }
            }

            // Calendrier / liste (pastille couleur + nom, tap = suivant).
            if !currentCalendars.isEmpty {
                let c = currentCalendars[min(newCalIndex, currentCalendars.count - 1)]
                HStack(spacing: 6) {
                    HStack(spacing: 5) {
                        Circle().fill(c.color).frame(width: 7, height: 7)
                        Text(c.title).font(.system(size: 10, weight: .medium)).lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.white.opacity(0.08), in: Capsule())
                    .contentShape(Capsule())
                    .onTapGesture { newCalIndex = (newCalIndex + 1) % currentCalendars.count }
                    Spacer(minLength: 0)
                    cycleChip("bell", alertLabels[newAlertIndex]) {
                        newAlertIndex = (newAlertIndex + 1) % alerts.count
                    }
                }
            }

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark"); Text(editingEvent == nil ? "Créer" : "Enregistrer")
                }
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(.blue, in: Capsule())
                .contentShape(Capsule()).onTapGesture { commitCreate() }

                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.forward.app"); Text("Ouvrir l'app")
                }
                .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.white.opacity(0.08), in: Capsule())
                .contentShape(Capsule())
                .onTapGesture { calendar.openNativeApp(reminder: newIsReminder); endEditing() }
            }
            .padding(.top, 2)
        }
        .padding(.bottom, 4)
    }

    private func cycleChip(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9))
            Text(label).font(.system(size: 10, weight: .medium))
        }
        .foregroundStyle(.white.opacity(0.75))
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(.white.opacity(0.08), in: Capsule())
        .contentShape(Capsule()).onTapGesture(perform: action)
    }

    private func typeChip(_ label: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Text(label).font(.system(size: 10, weight: .medium))
            .foregroundStyle(on ? .white : .white.opacity(0.5))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(on ? .white.opacity(0.18) : .white.opacity(0.06), in: Capsule())
            .contentShape(Capsule()).onTapGesture(perform: action)
    }

    private func stepper(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Image(systemName: icon).font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white.opacity(0.7))
            .frame(width: 18, height: 18).contentShape(Rectangle()).onTapGesture(perform: action)
    }

    private var timeString: String { String(format: "%02d:%02d", newMinutes / 60, newMinutes % 60) }
    private func adjustTime(_ delta: Int) { newMinutes = max(0, min(23 * 60 + 45, newMinutes + delta)) }

    private func startAdd() {
        editingEvent = nil
        newTitle = ""
        newIsReminder = false
        newAllDay = false
        newDurIndex = 1
        newCalIndex = 0
        newAlertIndex = 0
        newMinutes = min((cal.component(.hour, from: Date()) + 1) * 60, 23 * 60)
        openForm()
    }

    private func startEdit(_ ev: CalEvent) {
        guard let info = calendar.editInfo(for: ev) else { return }
        editingEvent = ev
        newTitle = ev.title
        newIsReminder = info.isReminder
        newAllDay = info.allDay
        newMinutes = info.startMinutes
        newDurIndex = durations.firstIndex(of: info.durationMin)
            ?? durations.enumerated().min(by: { abs($0.element - info.durationMin) < abs($1.element - info.durationMin) })?.offset
            ?? 1
        let cals = currentCalendars   // dépend de newIsReminder (fixé ci-dessus)
        newCalIndex = cals.firstIndex(where: { $0.id == info.calendarID }) ?? 0
        newAlertIndex = alerts.firstIndex(where: { $0 == info.alertMin }) ?? 0
        openForm()
    }

    private func openForm() {
        adding = true
        state.pinned = true
        state.onKeyboardFocus?(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { focusedField = .add }
    }

    private func commitCreate() {
        let t = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty {
            let cals = currentCalendars
            let calID = cals.indices.contains(newCalIndex) ? cals[newCalIndex].id : nil
            let alert = alerts[newAlertIndex]
            let minutes = newAllDay ? nil : newMinutes
            if let ev = editingEvent {
                if newIsReminder {
                    calendar.updateReminder(ev, title: t, on: selected, minutes: minutes,
                                            calendarID: calID, alertMin: alert)
                } else {
                    calendar.updateEvent(ev, title: t, on: selected, startMinutes: newMinutes,
                                         durationMin: durations[newDurIndex], allDay: newAllDay,
                                         calendarID: calID, alertMin: alert)
                }
            } else if newIsReminder {
                calendar.createReminder(title: t, on: selected, minutes: minutes,
                                        calendarID: calID, alertMin: alert)
            } else {
                calendar.createEvent(title: t, on: selected, startMinutes: newMinutes,
                                     durationMin: durations[newDurIndex], allDay: newAllDay,
                                     calendarID: calID, alertMin: alert)
            }
        }
        endEditing()
    }

    private func endEditing() {
        adding = false
        editingEvent = nil
        focusedField = nil
        state.onKeyboardFocus?(false)
    }

    // MARK: - Données de grille

    private var weekdaySymbols: [String] { ["L", "M", "M", "J", "V", "S", "D"] }

    private var gridDays: [Date] {
        let comps = cal.dateComponents([.year, .month], from: month)
        guard let monthStart = cal.date(from: comps) else { return [] }
        let weekday = cal.component(.weekday, from: monthStart)
        let leading = (weekday - cal.firstWeekday + 7) % 7
        guard let gridStart = cal.date(byAdding: .day, value: -leading, to: monthStart) else { return [] }
        return (0..<42).compactMap { cal.date(byAdding: .day, value: $0, to: gridStart) }
    }

    private var monthTitle: String {
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "LLLL yyyy"
        return f.string(from: month).capitalized
    }

    private var dayHeader: String {
        if cal.isDateInToday(selected) { return "Aujourd'hui" }
        if cal.isDateInTomorrow(selected) { return "Demain" }
        let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "EEEE d MMM"
        return f.string(from: selected).capitalized
    }

    private func changeMonth(_ delta: Int) {
        guard let m = cal.date(byAdding: .month, value: delta, to: month) else { return }
        month = m
        calendar.load(month: m)
    }

    private func chevron(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Image(systemName: icon)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(0.7))
            .frame(width: 22, height: 18)
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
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

// MARK: - Cellule de jour

struct DayCell: View {
    let date: Date
    let inMonth: Bool
    let isToday: Bool
    let isSelected: Bool
    let dots: [Color]

    private var num: String { "\(CalendarManager.calendar.component(.day, from: date))" }

    var body: some View {
        VStack(spacing: 1) {
            Text(num)
                .font(.system(size: 11, weight: isToday ? .bold : .regular))
                .foregroundStyle(numberColor)
                .frame(width: 21, height: 21)
                .background {
                    if isToday { Circle().fill(.white) }
                    else if isSelected { Circle().fill(.white.opacity(0.18)) }
                }
            HStack(spacing: 2) {
                ForEach(Array(dots.enumerated()), id: \.offset) { _, c in
                    Circle().fill(c).frame(width: 3, height: 3)
                }
            }
            .frame(height: 4)
        }
    }

    private var numberColor: Color {
        if isToday { return .black }
        return inMonth ? .white : .white.opacity(0.25)
    }
}

// MARK: - Ligne d'événement / rappel

struct EventRow: View {
    let event: CalEvent
    @ObservedObject var calendar: CalendarManager
    var onEdit: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 9) {
            leading
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(timeLabel)
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
            }
            .contentShape(Rectangle())
            .onTapGesture { onEdit() }
            Spacer(minLength: 0)
            if hover {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                    .contentShape(Rectangle())
                    .onTapGesture { calendar.delete(event) }
            }
        }
        .padding(.vertical, 5).padding(.horizontal, 8)
        .background(.white.opacity(hover ? 0.1 : 0.06), in: RoundedRectangle(cornerRadius: 8))
        .onHover { hover = $0 }
    }

    /// Rappel → case à cocher (tap = terminé) ; événement → barre de couleur.
    @ViewBuilder private var leading: some View {
        if event.isReminder {
            Image(systemName: "circle")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(event.color)
                .frame(width: 16, height: 26)
                .contentShape(Rectangle())
                .onTapGesture { calendar.complete(event) }
        } else {
            RoundedRectangle(cornerRadius: 2).fill(event.color)
                .frame(width: 3, height: 26)
                .frame(width: 16)
        }
    }

    private var timeLabel: String {
        let f = EventRow.timeFormatter
        if event.isReminder {
            return event.isAllDay ? "Rappel" : "Rappel · \(f.string(from: event.start))"
        }
        if event.isAllDay { return "Toute la journée" }
        return "\(f.string(from: event.start)) – \(f.string(from: event.end))"
    }
    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f
    }()
}
