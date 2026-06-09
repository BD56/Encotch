import AppKit
import SwiftUI

/// Un élément d'historique du presse-papier.
struct ClipItem: Identifiable, Equatable {
    let id = UUID()
    enum Kind { case text, image }
    let kind: Kind
    let text: String?
    let image: NSImage?
    let date: Date

    static func == (l: ClipItem, r: ClipItem) -> Bool { l.id == r.id }
}

/// Historique du presse-papier (copies Cmd+C). En mémoire uniquement (non persisté
/// → pas de données sensibles écrites sur disque). Surveille `NSPasteboard` par
/// sondage (pas d'API de notification). Ignore les copies « masquées » (mots de passe).
final class ClipboardManager: ObservableObject {
    @Published var items: [ClipItem] = []

    private var timer: Timer?
    private var lastChange = NSPasteboard.general.changeCount
    private var skipNext = false          // ignore nos propres re-copies
    private let maxItems = 25

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        if skipNext { skipNext = false; return }
        // Copies marquées « confidentielles » (gestionnaires de mots de passe) → ignorées.
        if pb.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) == true { return }

        if let s = pb.string(forType: .string),
           !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            add(ClipItem(kind: .text, text: s, image: nil, date: Date()))
        } else if let img = NSImage(pasteboard: pb) {
            add(ClipItem(kind: .image, text: nil, image: img, date: Date()))
        }
    }

    private func add(_ item: ClipItem) {
        if item.kind == .text, items.first?.text == item.text { return }   // dédoublonne
        items.insert(item, at: 0)
        if items.count > maxItems { items.removeLast(items.count - maxItems) }
    }

    /// Recopie un élément dans le presse-papier (sans le re-capturer).
    func copyBack(_ item: ClipItem) {
        let pb = NSPasteboard.general
        skipNext = true
        pb.clearContents()
        if item.kind == .text, let t = item.text { pb.setString(t, forType: .string) }
        else if let img = item.image { pb.writeObjects([img]) }
    }

    func remove(_ item: ClipItem) { items.removeAll { $0.id == item.id } }
    func clear() { items.removeAll() }
}
