import Foundation

/// Gère le lancement automatique à l'ouverture de session via un LaunchAgent
/// (`~/Library/LaunchAgents/com.bryan.encotch.login.plist`). Fiable pour une app
/// non signée à emplacement fixe, et insensible aux recompilations.
enum LoginItem {
    static let label = "com.bryan.encotch.login"

    static var plistURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func enable() {
        let app = Bundle.main.bundlePath
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
          <key>Label</key><string>\(label)</string>
          <key>ProgramArguments</key>
          <array>
            <string>/usr/bin/open</string>
            <string>\(app)</string>
          </array>
          <key>RunAtLoad</key><true/>
        </dict>
        </plist>
        """
        let dir = plistURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? plist.write(to: plistURL, atomically: true, encoding: .utf8)
    }

    static func disable() {
        try? FileManager.default.removeItem(at: plistURL)
    }

    static func setEnabled(_ on: Bool) {
        on ? enable() : disable()
    }
}
