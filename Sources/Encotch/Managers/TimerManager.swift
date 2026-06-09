import Foundation

/// Minuteur de concentration (Pomodoro). Pilote le décompte et publie l'état
/// pour l'onglet Minuteur et la pilule live dans l'encoche.
final class TimerManager: ObservableObject {
    @Published var remaining: TimeInterval = 0   // secondes restantes
    @Published var total: TimeInterval = 0        // durée totale choisie
    @Published var isRunning = false              // décompte actif (≠ pause)

    /// Un minuteur est en cours (qu'il tourne ou soit en pause).
    var isActive: Bool { total > 0 && remaining > 0 }
    var progress: Double { total > 0 ? max(0, min(1, 1 - remaining / total)) : 0 }

    /// Appelé quand le minuteur arrive à zéro.
    var onComplete: (() -> Void)?

    private var ticker: Timer?
    private var endDate: Date?

    func start(minutes: Double) {
        total = minutes * 60
        remaining = total
        resume()
    }

    func resume() {
        guard remaining > 0 else { return }
        isRunning = true
        endDate = Date().addingTimeInterval(remaining)
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self, let end = self.endDate else { return }
            self.remaining = max(0, end.timeIntervalSinceNow)
            if self.remaining <= 0 { self.fire() }
        }
    }

    func pause() {
        isRunning = false
        ticker?.invalidate(); ticker = nil
        if let endDate { remaining = max(0, endDate.timeIntervalSinceNow) }
    }

    func toggle() { isRunning ? pause() : resume() }

    func reset() {
        ticker?.invalidate(); ticker = nil
        isRunning = false
        remaining = 0
        total = 0
        endDate = nil
    }

    private func fire() {
        ticker?.invalidate(); ticker = nil
        isRunning = false
        remaining = 0
        onComplete?()
        total = 0
    }
}
