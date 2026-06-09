import EventKit
import AppKit
import SwiftUI

/// Un élément d'agenda (événement de calendrier OU rappel à échéance).
struct CalEvent: Identifiable, Equatable {
    let id: String
    let ekID: String        // identifiant EventKit (pour modifier/supprimer/compléter)
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: Color
    var isReminder: Bool = false
}

/// Lit les prochains événements du calendrier via EventKit. Demande la permission
/// Calendrier (à la demande, quand l'utilisateur ouvre l'onglet). Rafraîchit
/// chaque minute et à chaque changement de la base d'événements.
final class CalendarManager: ObservableObject {
    @Published var events: [CalEvent] = []      // mois affiché (grille)
    @Published var upcoming: [CalEvent] = []    // prochaines 24 h (pilule imminence)
    @Published var now = Date()                 // horloge interne (compte à rebours)
    @Published var authorized = false
    @Published var denied = false
    @Published var remindersAuthorized = false   // permission Rappels (en plus)

    /// Fenêtre (min) avant un événement pour afficher la pilule « live activity ».
    static let imminentWindowMin: Double = 15

    private let store = EKEventStore()
    private var tick: Timer?
    private var loadedMonth = Date()

    /// Calendrier fr (semaine commençant le lundi) partagé par la vue.
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "fr_FR")
        c.firstWeekday = 2   // lundi
        return c
    }()

    func start() {
        evaluateStatus()
        // object:nil → on capte TOUTE modification (même faite dans l'app Calendrier).
        NotificationCenter.default.addObserver(self, selector: #selector(storeChanged),
                                               name: .EKEventStoreChanged, object: nil)
        // Horloge (compte à rebours) + rafraîchissement régulier (grille + à-venir),
        // au cas où la notification de changement n'arriverait pas.
        tick = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.now = Date()
            self.load(month: self.loadedMonth)
            self.loadUpcoming()
        }
    }

    @objc private func storeChanged() { load(month: loadedMonth); loadUpcoming() }

    private func evaluateStatus() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined:
            authorized = false; denied = false
        case .denied, .restricted, .writeOnly:
            authorized = false; denied = true
        default:                       // .fullAccess (macOS 14+) ou .authorized
            authorized = true; denied = false; load(month: Date()); loadUpcoming()
            requestRemindersIfNeeded()
        }
    }

    /// Demande l'accès aux Rappels si encore indéterminé (la feature calendrier
    /// étant active). Recharge tout une fois accordé.
    private func requestRemindersIfNeeded() {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .notDetermined:
            let done: (Bool) -> Void = { [weak self] granted in
                DispatchQueue.main.async {
                    self?.remindersAuthorized = granted
                    guard let self, granted else { return }
                    self.load(month: self.loadedMonth); self.loadUpcoming()
                }
            }
            if #available(macOS 14.0, *) {
                store.requestFullAccessToReminders { granted, _ in done(granted) }
            } else {
                store.requestAccess(to: .reminder) { granted, _ in done(granted) }
            }
        case .denied, .restricted:
            remindersAuthorized = false
        default:
            remindersAuthorized = true
        }
    }

    /// Demande l'accès (déclenché par l'utilisateur depuis l'onglet).
    func requestAccess() {
        let done: (Bool) -> Void = { [weak self] granted in
            DispatchQueue.main.async {
                self?.authorized = granted
                self?.denied = !granted
                if granted { self?.load(month: Date()); self?.loadUpcoming(); self?.requestRemindersIfNeeded() }
            }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents { granted, _ in done(granted) }
        } else {
            store.requestAccess(to: .event) { granted, _ in done(granted) }
        }
    }

    /// Charge les événements couvrant la grille du mois affiché (± 1 semaine pour
    /// le débordement des jours des mois adjacents).
    func load(month: Date) {
        guard authorized else { return }
        let cal = Self.calendar
        let comps = cal.dateComponents([.year, .month], from: month)
        guard let monthStart = cal.date(from: comps),
              let monthEnd = cal.date(byAdding: DateComponents(month: 1), to: monthStart),
              let start = cal.date(byAdding: .day, value: -7, to: monthStart),
              let end = cal.date(byAdding: .day, value: 7, to: monthEnd) else { return }
        loadedMonth = monthStart
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let evs = store.events(matching: predicate).map(Self.toCalEvent)
        DispatchQueue.main.async { self.setEvents(evs.sorted { $0.start < $1.start }) }
        // Fusionne les rappels à échéance (asynchrone).
        fetchReminders(start, end) { [weak self] rems in
            DispatchQueue.main.async { self?.setEvents((evs + rems).sorted { $0.start < $1.start }) }
        }
    }

    /// Setters conditionnels : évitent un re-render quand rien n'a changé (le
    /// rafraîchissement tourne toutes les 20 s).
    private func setEvents(_ v: [CalEvent]) { if events != v { events = v } }
    private func setUpcoming(_ v: [CalEvent]) {
        if upcoming != v { upcoming = v }
        // Oublie les acquittements des items qui ont quitté la fenêtre.
        let ids = Set(v.map(\.id))
        if !dismissedPillIDs.isSubset(of: ids) { dismissedPillIDs.formIntersection(ids) }
    }

    /// Événements chevauchant un jour donné (triés : journée entière d'abord).
    func events(on day: Date) -> [CalEvent] {
        let cal = Self.calendar
        let dayStart = cal.startOfDay(for: day)
        guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { return [] }
        return events.filter { $0.start < dayEnd && $0.end > dayStart }
            .sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
    }

    /// Couleurs des événements d'un jour (pour les pastilles de la grille).
    func dotColors(on day: Date, max: Int = 3) -> [Color] {
        Array(events(on: day).map(\.color).prefix(max))
    }

    /// Charge les prochains éléments (24 h) à heure fixe, indépendamment du mois
    /// affiché (pour la pilule imminence). Événements + rappels.
    private func loadUpcoming() {
        guard authorized else { return }
        let from = Date()
        guard let to = Self.calendar.date(byAdding: .hour, value: 24, to: from) else { return }
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: nil)
        let evs = store.events(matching: predicate)
            .map(Self.toCalEvent)
            .filter { !$0.isAllDay && $0.end > from }
        DispatchQueue.main.async { self.setUpcoming(evs.sorted { $0.start < $1.start }) }
        fetchReminders(from, to) { [weak self] rems in
            let timed = rems.filter { !$0.isAllDay && $0.end > from }
            DispatchQueue.main.async { self?.setUpcoming((evs + timed).sorted { $0.start < $1.start }) }
        }
    }

    // MARK: - Rappels + mapping

    private func fetchReminders(_ start: Date, _ end: Date, completion: @escaping ([CalEvent]) -> Void) {
        guard remindersAuthorized else { return }
        let pred = store.predicateForIncompleteReminders(withDueDateStarting: start, ending: end, calendars: nil)
        store.fetchReminders(matching: pred) { rems in
            completion((rems ?? []).compactMap(Self.toCalEvent(reminder:)))
        }
    }

    private static func toCalEvent(_ ek: EKEvent) -> CalEvent {
        let nsColor = NSColor(cgColor: ek.calendar.cgColor) ?? .systemBlue
        let eid = ek.eventIdentifier ?? ""
        return CalEvent(
            id: eid.isEmpty ? "\(ek.title ?? "")-\(ek.startDate.timeIntervalSince1970)" : eid,
            ekID: eid,
            title: (ek.title?.isEmpty == false) ? ek.title! : "(Sans titre)",
            start: ek.startDate, end: ek.endDate, isAllDay: ek.isAllDay,
            color: Color(nsColor: nsColor))
    }

    private static func toCalEvent(reminder r: EKReminder) -> CalEvent? {
        guard let comps = r.dueDateComponents, let due = calendar.date(from: comps) else { return nil }
        let hasTime = comps.hour != nil
        let end = hasTime ? due.addingTimeInterval(60)
                          : (calendar.date(byAdding: .day, value: 1, to: due) ?? due)
        let nsColor = NSColor(cgColor: r.calendar.cgColor) ?? .systemOrange
        return CalEvent(
            id: "rem-\(r.calendarItemIdentifier)",
            ekID: r.calendarItemIdentifier,
            title: (r.title?.isEmpty == false) ? r.title! : "(Rappel)",
            start: due, end: end, isAllDay: !hasTime,
            color: Color(nsColor: nsColor), isReminder: true)
    }

    // MARK: - Actions (compléter / supprimer)

    /// Marque un rappel comme terminé (il disparaît de l'agenda).
    func complete(_ event: CalEvent) {
        guard event.isReminder,
              let rem = store.calendarItem(withIdentifier: event.ekID) as? EKReminder else { return }
        rem.isCompleted = true
        try? store.save(rem, commit: true)
        reload()
    }

    /// Supprime un événement ou un rappel.
    func delete(_ event: CalEvent) {
        if event.isReminder {
            guard let rem = store.calendarItem(withIdentifier: event.ekID) as? EKReminder else { return }
            try? store.remove(rem, commit: true)
        } else {
            guard !event.ekID.isEmpty, let ev = store.event(withIdentifier: event.ekID) else { return }
            try? store.remove(ev, span: .thisEvent, commit: true)
        }
        reload()
    }

    private func reload() { load(month: loadedMonth); loadUpcoming() }

    /// Calendrier (ou liste) sélectionnable pour la création.
    struct CalChoice: Identifiable, Equatable {
        let id: String; let title: String; let color: Color
    }
    private func choices(_ type: EKEntityType) -> [CalChoice] {
        store.calendars(for: type)
            .filter { $0.allowsContentModifications }
            .map { CalChoice(id: $0.calendarIdentifier, title: $0.title,
                             color: Color(nsColor: NSColor(cgColor: $0.cgColor) ?? .systemBlue)) }
    }
    var eventCalendars: [CalChoice] { choices(.event) }
    var reminderLists: [CalChoice] { remindersAuthorized ? choices(.reminder) : [] }

    /// Crée un événement le jour donné. `alertMin` = minutes avant (nil = aucune).
    func createEvent(title: String, on day: Date, startMinutes: Int, durationMin: Int,
                     allDay: Bool, calendarID: String?, alertMin: Int?) {
        let cal = calendarID.flatMap { store.calendar(withIdentifier: $0) } ?? store.defaultCalendarForNewEvents
        guard let cal else { return }
        let ev = EKEvent(eventStore: store)
        ev.title = title; ev.calendar = cal; ev.isAllDay = allDay
        if allDay {
            ev.startDate = Self.calendar.startOfDay(for: day)
            ev.endDate = ev.startDate
        } else {
            let start = combine(day: day, hour: startMinutes / 60, minute: startMinutes % 60)
            ev.startDate = start
            ev.endDate = start.addingTimeInterval(TimeInterval(durationMin * 60))
        }
        if let a = alertMin { ev.addAlarm(EKAlarm(relativeOffset: TimeInterval(-a * 60))) }
        try? store.save(ev, span: .thisEvent, commit: true)
        reload()
    }

    /// Crée un rappel le jour donné. `minutes` nil = sans heure (toute la journée).
    func createReminder(title: String, on day: Date, minutes: Int?,
                        calendarID: String?, alertMin: Int?) {
        guard remindersAuthorized else { return }
        let cal = calendarID.flatMap { store.calendar(withIdentifier: $0) } ?? store.defaultCalendarForNewReminders()
        guard let cal else { return }
        let r = EKReminder(eventStore: store)
        r.title = title; r.calendar = cal
        var comps = Self.calendar.dateComponents([.year, .month, .day], from: day)
        if let m = minutes { comps.hour = m / 60; comps.minute = m % 60 }
        r.dueDateComponents = comps
        if let a = alertMin, let due = Self.calendar.date(from: comps) {
            r.addAlarm(EKAlarm(absoluteDate: due.addingTimeInterval(TimeInterval(-a * 60))))
        }
        try? store.save(r, commit: true)
        reload()
    }

    /// Ouvre l'app native (pour les options avancées : récurrence, invités, lieu…).
    func openNativeApp(reminder: Bool) {
        let bundle = reminder ? "com.apple.reminders" : "com.apple.iCal"
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    /// Valeurs actuelles d'un item (pour pré-remplir le formulaire d'édition).
    struct EditInfo {
        let isReminder: Bool
        let allDay: Bool
        let startMinutes: Int
        let durationMin: Int
        let calendarID: String?
        let alertMin: Int?
    }

    func editInfo(for event: CalEvent) -> EditInfo? {
        let c = Self.calendar
        // Événement : eventIdentifier (≠ calendarItemIdentifier) → store.event(...).
        if !event.isReminder, let ev = store.event(withIdentifier: event.ekID) {
            let startMin = c.component(.hour, from: ev.startDate) * 60 + c.component(.minute, from: ev.startDate)
            let dur = max(15, Int(ev.endDate.timeIntervalSince(ev.startDate) / 60))
            let alert = ev.alarms?.first.map { Int((-$0.relativeOffset) / 60) }
            return EditInfo(isReminder: false, allDay: ev.isAllDay, startMinutes: startMin,
                            durationMin: dur, calendarID: ev.calendar.calendarIdentifier, alertMin: alert)
        } else if event.isReminder, let r = store.calendarItem(withIdentifier: event.ekID) as? EKReminder {
            let comps = r.dueDateComponents
            let hasTime = comps?.hour != nil
            let startMin = (comps?.hour ?? 9) * 60 + (comps?.minute ?? 0)
            var alert: Int?
            if let a = r.alarms?.first?.absoluteDate,
               let due = comps.flatMap({ c.date(from: $0) }) {
                alert = Int(due.timeIntervalSince(a) / 60)
            }
            return EditInfo(isReminder: true, allDay: !hasTime, startMinutes: startMin,
                            durationMin: 60, calendarID: r.calendar.calendarIdentifier, alertMin: alert)
        }
        return nil
    }

    /// Met à jour un événement existant.
    func updateEvent(_ event: CalEvent, title: String, on day: Date, startMinutes: Int,
                     durationMin: Int, allDay: Bool, calendarID: String?, alertMin: Int?) {
        guard let ev = store.event(withIdentifier: event.ekID) else { return }
        ev.title = title
        if let cid = calendarID, let c = store.calendar(withIdentifier: cid) { ev.calendar = c }
        ev.isAllDay = allDay
        if allDay {
            ev.startDate = Self.calendar.startOfDay(for: day); ev.endDate = ev.startDate
        } else {
            let s = combine(day: day, hour: startMinutes / 60, minute: startMinutes % 60)
            ev.startDate = s; ev.endDate = s.addingTimeInterval(TimeInterval(durationMin * 60))
        }
        ev.alarms?.forEach { ev.removeAlarm($0) }
        if let a = alertMin { ev.addAlarm(EKAlarm(relativeOffset: TimeInterval(-a * 60))) }
        try? store.save(ev, span: .thisEvent, commit: true)
        reload()
    }

    /// Met à jour un rappel existant.
    func updateReminder(_ event: CalEvent, title: String, on day: Date, minutes: Int?,
                        calendarID: String?, alertMin: Int?) {
        guard let r = store.calendarItem(withIdentifier: event.ekID) as? EKReminder else { return }
        r.title = title
        if let cid = calendarID, let c = store.calendar(withIdentifier: cid) { r.calendar = c }
        var comps = Self.calendar.dateComponents([.year, .month, .day], from: day)
        if let m = minutes { comps.hour = m / 60; comps.minute = m % 60 }
        r.dueDateComponents = comps
        r.alarms?.forEach { r.removeAlarm($0) }
        if let a = alertMin, let due = Self.calendar.date(from: comps) {
            r.addAlarm(EKAlarm(absoluteDate: due.addingTimeInterval(TimeInterval(-a * 60))))
        }
        try? store.save(r, commit: true)
        reload()
    }

    private func combine(day: Date, hour: Int, minute: Int) -> Date {
        var comps = Self.calendar.dateComponents([.year, .month, .day], from: day)
        comps.hour = hour; comps.minute = minute
        return Self.calendar.date(from: comps) ?? day
    }

    /// Pilules acquittées (bouton « OK ») → masquées jusqu'à ce qu'elles quittent
    /// la liste « à venir ».
    @Published private var dismissedPillIDs: Set<String> = []

    /// Masque la pilule d'un item (acquittement « OK ») sans rien modifier.
    func dismissPill(_ event: CalEvent) { dismissedPillIDs.insert(event.id) }

    /// Élément « imminent » → pilule live. Priorité à ce qui va COMMENCER bientôt
    /// (rappel/événement à venir dans la fenêtre), sinon ce qui est en cours — pour
    /// qu'un long événement en cours ne masque pas un rappel imminent. Ignore les
    /// pilules acquittées.
    var imminentEvent: CalEvent? {
        let n = now
        func ok(_ e: CalEvent) -> Bool { !dismissedPillIDs.contains(e.id) }
        // 1) À venir dans la fenêtre (le plus proche d'abord ; `upcoming` est trié).
        if let soon = upcoming.first(where: {
            ok($0) && $0.start > n && $0.start.timeIntervalSince(n) / 60 <= Self.imminentWindowMin
        }) { return soon }
        // 2) Sinon, un élément en cours.
        return upcoming.first { ok($0) && $0.start <= n && $0.end > n }
    }

    /// Texte de compte à rebours compact pour un événement.
    func countdown(for e: CalEvent) -> String {
        let n = now
        if e.start <= n { return "en cours" }
        let mins = Int((e.start.timeIntervalSince(n) / 60).rounded(.up))
        if mins < 1 { return "maintenant" }
        if mins < 60 { return "dans \(mins) min" }
        let h = mins / 60, m = mins % 60
        return m == 0 ? "dans \(h) h" : "dans \(h) h \(m)"
    }
}
