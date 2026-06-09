import AppKit
import Quartz

/// Aperçu Quick Look natif d'un fichier de l'étagère.
final class ShelfQuickLook: NSObject, QLPreviewPanelDataSource {
    static let shared = ShelfQuickLook()
    private var item: NSURL?

    func show(_ url: URL) {
        item = url as NSURL
        NSApp.activate(ignoringOtherApps: true)
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        if panel.isVisible { panel.reloadData() } else { panel.makeKeyAndOrderFront(nil) }
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel) -> Int { item == nil ? 0 : 1 }
    func previewPanel(_ panel: QLPreviewPanel, previewItemAt index: Int) -> QLPreviewItem! { item }
}

/// Menu de partage natif (AirDrop, Messages, Mail…) pour un élément.
enum ShelfShare {
    static func share(_ items: [Any]) {
        guard let win = NSApp.windows.first(where: { $0 is NotchWindow }) ?? NSApp.keyWindow,
              let view = win.contentView else { return }
        NSApp.activate(ignoringOtherApps: true)
        let picker = NSSharingServicePicker(items: items)
        picker.show(relativeTo: .zero, of: view, preferredEdge: .minY)
    }
}

extension ShelfItem {
    /// URL http(s) si l'élément texte est un lien.
    var linkURL: URL? {
        guard kind == .text,
              let t = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !t.contains(" "), let u = URL(string: t),
              let scheme = u.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return u
    }
}
