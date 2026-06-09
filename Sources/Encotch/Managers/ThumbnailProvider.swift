import AppKit
import QuickLookThumbnailing

/// Génère (et met en cache) des miniatures de fichiers via QuickLook.
/// Couvre tous les types prévisualisables : images, PDF, vidéos, documents…
final class ThumbnailProvider {
    static let shared = ThumbnailProvider()

    private var cache: [String: NSImage] = [:]

    /// Renvoie la miniature pour un chemin (cache si déjà générée), sinon `nil`
    /// si QuickLook ne sait pas la prévisualiser.
    func thumbnail(for path: String, size: CGFloat = 64, completion: @escaping (NSImage?) -> Void) {
        if let cached = cache[path] {
            completion(cached)
            return
        }
        let url = URL(fileURLWithPath: path)
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: size, height: size),
            scale: scale,
            representationTypes: .thumbnail)

        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] rep, _ in
            let image = rep?.nsImage
            DispatchQueue.main.async {
                if let image { self?.cache[path] = image }
                completion(image)
            }
        }
    }

    func forget(_ path: String) {
        cache[path] = nil
    }
}
