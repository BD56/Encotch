import SwiftUI
import AppKit

// MARK: - Panneau Étagère

struct ShelfPanel: View {
    @ObservedObject var shelf: ShelfManager
    @ObservedObject var clipboard: ClipboardManager
    @State private var mode: Mode = .shelf
    private enum Mode { case shelf, recents }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                segChip("Étagère", mode == .shelf) { mode = .shelf }
                segChip("Récents", mode == .recents) { mode = .recents }
                Spacer()
                if mode == .shelf {
                    Text("\(shelf.items.count)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                } else if !clipboard.items.isEmpty {
                    HStack(spacing: 3) {
                        Image(systemName: "trash").font(.system(size: 9)); Text("Effacer").font(.system(size: 10))
                    }
                    .foregroundStyle(.white.opacity(0.55))
                    .contentShape(Rectangle()).onTapGesture { clipboard.clear() }
                }
            }

            if mode == .shelf { shelfContent } else { recentsContent }
        }
    }

    @ViewBuilder private var shelfContent: some View {
        if shelf.items.isEmpty {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                .foregroundStyle(.white.opacity(0.25))
                .overlay(
                    Text("Glissez ici fichiers ou texte")
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.4))
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 10)], spacing: 10) {
                    ForEach(shelf.items) { item in
                        ShelfItemView(item: item, shelf: shelf)
                    }
                }
            }
        }
    }

    @ViewBuilder private var recentsContent: some View {
        if clipboard.items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "doc.on.clipboard").font(.system(size: 24)).foregroundStyle(.white.opacity(0.3))
                Text("Vos copies récentes apparaîtront ici")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(clipboard.items) { item in
                        ClipItemView(item: item, clipboard: clipboard, shelf: shelf)
                    }
                }
            }
        }
    }

    private func segChip(_ label: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Text(label)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(on ? .white : .white.opacity(0.45))
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(on ? .white.opacity(0.15) : .clear, in: Capsule())
            .contentShape(Capsule()).onTapGesture(perform: action)
    }
}

// MARK: - Ligne presse-papier (Récents)

struct ClipItemView: View {
    let item: ClipItem
    @ObservedObject var clipboard: ClipboardManager
    @ObservedObject var shelf: ShelfManager
    @State private var hover = false

    var body: some View {
        HStack(spacing: 9) {
            thumb.frame(width: 30, height: 30)
            if item.kind == .text {
                Text(snippet)
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
            } else {
                Text("Image").font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
            if hover {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    .contentShape(Rectangle()).onTapGesture { pin() }
                    .help("Épingler à l'étagère")
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14)).foregroundStyle(.white.opacity(0.55))
                    .contentShape(Rectangle()).onTapGesture { clipboard.remove(item) }
            }
        }
        .padding(.vertical, 5).padding(.horizontal, 8)
        .background(.white.opacity(hover ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { clipboard.copyBack(item) }
        .help("Cliquer pour recopier")
    }

    @ViewBuilder private var thumb: some View {
        if item.kind == .image, let img = item.image {
            Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.1))
                .overlay(Image(systemName: "text.alignleft").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7)))
        }
    }

    private var snippet: String {
        (item.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
    }

    private func pin() {
        if item.kind == .text, let t = item.text {
            shelf.addText(t)
        } else if let img = item.image,
                  let tiff = img.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) {
            let url = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("clip-\(UUID().uuidString).png")
            try? png.write(to: url)
            shelf.addFile(url)
        }
    }
}

struct ShelfItemView: View {
    let item: ShelfItem
    @ObservedObject var shelf: ShelfManager
    @State private var hover = false
    @State private var thumbnail: NSImage?

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.1))
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable().aspectRatio(contentMode: .fill)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Image(systemName: iconName)
                        .font(.system(size: 20)).foregroundStyle(.white.opacity(0.85))
                }
            }
            .frame(height: 50)

            Text(item.name).font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.7)).lineLimit(1)
        }
        .onAppear {
            guard item.kind == .file, let path = item.path else { return }
            ThumbnailProvider.shared.thumbnail(for: path) { image in
                thumbnail = image
            }
        }
        .overlay(alignment: .topTrailing) {
            if hover {
                Button { shelf.remove(item) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 14))
                }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.85))
                .offset(x: 5, y: -5)
            }
        }
        .onHover { hover = $0 }
        .onTapGesture { primaryTap() }
        .onDrag { dragProvider() }
        .contextMenu { menu }
        .help(helpText)
    }

    private var iconName: String {
        if item.kind == .file { return "doc.fill" }
        return item.linkURL != nil ? "link" : "text.alignleft"
    }

    private var helpText: String {
        if item.kind == .file { return "Cliquer : aperçu • glisser : déposer • clic droit : plus" }
        if let link = item.linkURL { return "Cliquer pour ouvrir \(link.absoluteString)" }
        return item.text ?? ""
    }

    private func primaryTap() {
        switch item.kind {
        case .file:
            if let url = shelf.url(for: item) { ShelfQuickLook.shared.show(url) }
        case .text:
            if let link = item.linkURL { NSWorkspace.shared.open(link) }
            else if let t = item.text { copyText(t) }
        }
    }

    private func copyText(_ t: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(t, forType: .string)
    }

    @ViewBuilder private var menu: some View {
        if item.kind == .file, let url = shelf.url(for: item) {
            Button { ShelfQuickLook.shared.show(url) } label: { Label("Aperçu", systemImage: "eye") }
            Button { NSWorkspace.shared.open(url) } label: { Label("Ouvrir", systemImage: "arrow.up.forward.app") }
            Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Label("Afficher dans le Finder", systemImage: "folder") }
            Button { ShelfShare.share([url]) } label: { Label("Partager…", systemImage: "square.and.arrow.up") }
        } else if let link = item.linkURL {
            Button { NSWorkspace.shared.open(link) } label: { Label("Ouvrir le lien", systemImage: "safari") }
            Button { copyText(item.text ?? "") } label: { Label("Copier", systemImage: "doc.on.doc") }
            Button { ShelfShare.share([link]) } label: { Label("Partager…", systemImage: "square.and.arrow.up") }
        } else if let t = item.text {
            Button { copyText(t) } label: { Label("Copier", systemImage: "doc.on.doc") }
            Button { ShelfShare.share([t]) } label: { Label("Partager…", systemImage: "square.and.arrow.up") }
        }
        Divider()
        Button(role: .destructive) { shelf.remove(item) } label: { Label("Supprimer", systemImage: "trash") }
    }

    private func dragProvider() -> NSItemProvider {
        if item.kind == .file, let url = shelf.url(for: item),
           let provider = NSItemProvider(contentsOf: url) {
            return provider
        }
        if item.kind == .text, let t = item.text {
            return NSItemProvider(object: t as NSString)
        }
        return NSItemProvider()
    }
}
