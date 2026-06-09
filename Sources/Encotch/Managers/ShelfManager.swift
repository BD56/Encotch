import AppKit

/// Un élément de l'étagère : un fichier copié localement, ou un bout de texte.
struct ShelfItem: Identifiable, Codable, Equatable {
    enum Kind: String, Codable { case file, text }
    let id: UUID
    let kind: Kind
    var path: String?   // pour un fichier
    var text: String?   // pour du texte
    var name: String
}

/// Stocke plusieurs fichiers ET des textes déposés dans l'encoche.
/// Les fichiers sont copiés dans Application Support, le tout est persistant.
final class ShelfManager: ObservableObject {
    @Published var items: [ShelfItem] = []

    private let dir: URL
    private let store: URL

    init() {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Encotch", isDirectory: true)
        dir = base.appendingPathComponent("Shelf", isDirectory: true)
        store = base.appendingPathComponent("shelf.json")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        load()
    }

    func addFile(_ url: URL) {
        var dest = dir.appendingPathComponent(url.lastPathComponent)
        var i = 1
        while FileManager.default.fileExists(atPath: dest.path) {
            let stem = url.deletingPathExtension().lastPathComponent
            let ext = url.pathExtension
            let suffix = ext.isEmpty ? "\(stem)-\(i)" : "\(stem)-\(i).\(ext)"
            dest = dir.appendingPathComponent(suffix)
            i += 1
        }
        do {
            try FileManager.default.copyItem(at: url, to: dest)
            items.append(ShelfItem(id: UUID(), kind: .file, path: dest.path, text: nil, name: dest.lastPathComponent))
            save()
        } catch {
            NSLog("Encotch: échec copie fichier — \(error)")
        }
    }

    func addText(_ text: String) {
        let name = String(text.prefix(40)).replacingOccurrences(of: "\n", with: " ")
        items.append(ShelfItem(id: UUID(), kind: .text, path: nil, text: text, name: name))
        save()
    }

    func remove(_ item: ShelfItem) {
        if item.kind == .file, let path = item.path {
            try? FileManager.default.removeItem(atPath: path)
            ThumbnailProvider.shared.forget(path)
        }
        items.removeAll { $0.id == item.id }
        save()
    }

    func url(for item: ShelfItem) -> URL? {
        item.path.map { URL(fileURLWithPath: $0) }
    }

    private func load() {
        guard let data = try? Data(contentsOf: store),
              let decoded = try? JSONDecoder().decode([ShelfItem].self, from: data) else { return }
        // On ne garde que les fichiers qui existent encore.
        items = decoded.filter { $0.kind == .text || ($0.path.map { FileManager.default.fileExists(atPath: $0) } ?? false) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: store)
        }
    }
}
