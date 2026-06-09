import Foundation
import SQLite3
import AppKit

/// Une notification lue depuis le Centre de notifications.
struct AppNotif: Identifiable, Equatable {
    let id: Int64
    let bundleID: String
    let title: String
    let subtitle: String
    let body: String
    let date: Date
    let openURL: String?     // durl (lien pour ouvrir, ex. sms://…)
    let handle: String?      // peop[0] (expéditeur, pour répondre)
    let isMessage: Bool      // app Messages → réponse possible

    var appName: String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
           let name = Bundle(url: url)?.object(forInfoDictionaryKey: "CFBundleName") as? String {
            return name
        }
        return bundleID.components(separatedBy: ".").last ?? bundleID
    }
}

/// Lit (en lecture seule) la base privée du Centre de notifications. Nécessite
/// l'Accès complet au disque. Copie la base dans un dossier temporaire pour la
/// lire sans gêner `usernoted` (base en WAL).
final class NotificationReader: ObservableObject {
    @Published var notifications: [AppNotif] = []
    @Published var available = false   // FDA OK + base lisible

    private let srcDir = NSHomeDirectory() + "/Library/Group Containers/group.com.apple.usernoted/db2/"
    private let tmpDir = NSTemporaryDirectory() + "encotch_notifdb/"
    private var timer: Timer?

    /// Toute la copie+lecture SQLite se fait ici (hors thread principal, sérialisé
    /// pour éviter que deux lectures recopient la base en même temps).
    private let ioQueue = DispatchQueue(label: "com.bryan.encotch.notifreader")
    /// Signature (mtime+taille) de la base au dernier read : on ne recopie que si
    /// elle a changé → évite de recopier toute la base toutes les 4 s pour rien.
    private var lastSignature = ""

    /// rec_id masqués par l'utilisateur (supprimés de la liste d'Encotch, pas du
    /// Centre système). Persistés ; auto-purgés quand l'id disparaît de la base.
    private var dismissed: Set<Int64> = {
        let arr = UserDefaults.standard.array(forKey: "dismissedNotifs") as? [Int] ?? []
        return Set(arr.map(Int64.init))
    }()
    private func saveDismissed() {
        UserDefaults.standard.set(dismissed.map(Int.init), forKey: "dismissedNotifs")
    }

    /// Retire une notification de la liste d'Encotch (reste dans le Centre macOS).
    func dismiss(_ id: Int64) {
        dismissed.insert(id)
        saveDismissed()
        notifications.removeAll { $0.id == id }
    }

    /// Vide la liste d'Encotch (masque toutes les notifs actuellement affichées).
    func clearAll() {
        dismissed.formUnion(notifications.map(\.id))
        saveDismissed()
        notifications = []
    }

    func start() {
        refresh(force: true)
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    /// Rafraîchit la liste. `force` ignore le cache de signature (ex. au démarrage).
    func refresh(force: Bool = false) {
        guard Settings.shared.notificationsEnabled else {
            if available || !notifications.isEmpty {
                DispatchQueue.main.async { self.available = false; self.notifications = [] }
            }
            return
        }
        ioQueue.async { [weak self] in
            guard let self else { return }
            let sig = self.sourceSignature()
            // Rien n'a changé depuis la dernière lecture → on ne recopie pas.
            if !force, !sig.isEmpty, sig == self.lastSignature { return }
            guard self.copyDB() else {
                DispatchQueue.main.async { if self.available { self.available = false } }
                return
            }
            self.lastSignature = sig
            let items = self.readNotifications(limit: 25)
            DispatchQueue.main.async { self.publish(items) }
        }
    }

    /// Applique la liste lue (sur le thread principal) : purge + filtre les masquées.
    private func publish(_ items: [AppNotif]) {
        let liveIDs = Set(items.map(\.id))
        let pruned = dismissed.intersection(liveIDs)
        if pruned != dismissed {
            dismissed = pruned
            saveDismissed()
        }
        available = true
        notifications = items.filter { !dismissed.contains($0.id) }
    }

    /// Lit (en frais, hors liste publiée) le handle d'un expéditeur Messages par
    /// correspondance de titre — pour répondre depuis la popup live.
    func resolveHandle(title: String, completion: @escaping (String?) -> Void) {
        ioQueue.async { [weak self] in
            guard let self, self.copyDB() else {
                DispatchQueue.main.async { completion(nil) }; return
            }
            let handle = self.readNotifications(limit: 25).first {
                $0.isMessage && $0.handle?.isEmpty == false && $0.title == title
            }?.handle
            DispatchQueue.main.async { completion(handle) }
        }
    }

    /// Signature de la base (mtime+taille de db et db-wal). "" si illisible.
    private func sourceSignature() -> String {
        let fm = FileManager.default
        func sig(_ name: String) -> String {
            guard let a = try? fm.attributesOfItem(atPath: srcDir + name) else { return "" }
            let m = (a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            let s = (a[.size] as? Int) ?? 0
            return "\(m):\(s)"
        }
        return sig("db") + "|" + sig("db-wal")
    }

    // MARK: - Copie de la base (lecture seule)

    private func copyDB() -> Bool {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: tmpDir, withIntermediateDirectories: true)
        var ok = false
        for f in ["db", "db-wal", "db-shm"] {
            let dst = tmpDir + f
            try? fm.removeItem(atPath: dst)
            do {
                try fm.copyItem(atPath: srcDir + f, toPath: dst)
                if f == "db" { ok = true }
            } catch {
                if f == "db" { return false }   // base introuvable/refusée
            }
        }
        return ok
    }

    // MARK: - Lecture SQLite + décodage

    private func readNotifications(limit: Int) -> [AppNotif] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(tmpDir + "db", &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            return []
        }
        defer { sqlite3_close(db) }

        let sql = """
        SELECT r.rec_id, a.identifier, r.data, r.delivered_date
        FROM record r JOIN app a ON r.app_id = a.app_id
        WHERE r.data IS NOT NULL
        ORDER BY r.delivered_date DESC LIMIT \(limit);
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        var result: [AppNotif] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let recID = sqlite3_column_int64(stmt, 0)
            let bundle = sqlite3_column_text(stmt, 1).map { String(cString: $0) } ?? ""
            guard let blobPtr = sqlite3_column_blob(stmt, 2) else { continue }
            let blobLen = Int(sqlite3_column_bytes(stmt, 2))
            let data = Data(bytes: blobPtr, count: blobLen)
            let coreDate = sqlite3_column_double(stmt, 3)
            let date = Date(timeIntervalSinceReferenceDate: coreDate)

            if let n = decode(data: data, recID: recID, bundle: bundle, date: date) {
                result.append(n)
            }
        }
        return result
    }

    private func decode(data: Data, recID: Int64, bundle: String, date: Date) -> AppNotif? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let root = plist as? [String: Any],
              let req = root["req"] as? [String: Any] else { return nil }

        let title = (req["titl"] as? String) ?? ""
        let subtitle = (req["subt"] as? String) ?? ""
        let body = stringify(req["body"])
        let openURL = req["durl"] as? String
        let handle = (req["peop"] as? [Any])?.first as? String
        let isMessage = ["com.apple.mobilesms", "com.apple.ichat"].contains(bundle.lowercased())

        // On ignore les notifs sans titre (système/clés techniques non lisibles).
        guard !title.isEmpty else { return nil }

        return AppNotif(id: recID, bundleID: bundle, title: title, subtitle: subtitle,
                        body: body, date: date, openURL: openURL, handle: handle,
                        isMessage: isMessage)
    }

    /// `body` peut être une chaîne ou un tableau de lignes.
    private func stringify(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let arr = value as? [Any] {
            return arr.compactMap { $0 as? String }.filter { !$0.isEmpty }.joined(separator: "\n")
        }
        return ""
    }
}
