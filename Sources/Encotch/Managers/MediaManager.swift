import AppKit
import Foundation

/// Lit et contrôle le « Now Playing » système (toutes sources : Musique, Spotify,
/// navigateur…). Depuis macOS 15.4, Apple bloque MediaRemote pour les apps non
/// signées par Apple ; on contourne en faisant tourner un petit helper via
/// l'interpréteur `swift` d'Apple (qui, lui, conserve l'autorisation). Le helper
/// diffuse le morceau en cours en JSON sur sa sortie, et reçoit les commandes
/// (play/pause/suivant/seek) sur son entrée.
final class MediaManager: ObservableObject {
    @Published var title = ""
    @Published var artist = ""
    @Published var isPlaying = false
    @Published var artwork: NSImage?
    @Published var elapsed: Double = 0      // position courante (s), interpolée
    @Published var duration: Double = 0     // durée totale (s)
    @Published var showCompact = false      // afficher l'île compacte (lecture, ou pause récente)

    var hasMedia: Bool { !title.isEmpty }

    /// Durée minimale (s) pour considérer une source comme un VRAI média à afficher.
    /// Les sons transitoires (bips de chat/assistant, effets sonores, notifications)
    /// s'enregistrent dans MediaRemote sans durée réelle (0 ou très court) → ignorés.
    private static let minMediaDuration: Double = 5

    private var hideCompactWork: DispatchWorkItem?
    private var pausedHidden = false

    private var process: Process?
    private var stdinHandle: FileHandle?
    private var buffer = Data()
    private var lastArtId = "—"

    // Interpolation locale de la position pour une barre fluide.
    private var baseElapsed: Double = 0
    private var baseTime = Date()
    private var rate: Double = 0
    private var tick: Timer?

    private let helperPath = "/tmp/encotch_nowplaying.swift"
    private let artworkPath = "/tmp/encotch_artwork.bin"

    func start() {
        try? helperSource.write(toFile: helperPath, atomically: true, encoding: .utf8)
        launch()
        tick = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            guard self.duration > 0 else { return }
            let advance = self.rate > 0 ? Date().timeIntervalSince(self.baseTime) * self.rate : 0
            self.elapsed = min(self.baseElapsed + advance, self.duration)
        }
    }

    // MARK: - Sous-processus helper

    private func launch() {
        let swiftURL = URL(fileURLWithPath: "/usr/bin/swift")
        guard FileManager.default.fileExists(atPath: swiftURL.path) else {
            NSLog("Encotch: /usr/bin/swift introuvable, lecteur média indisponible"); return
        }

        let p = Process()
        p.executableURL = swiftURL
        p.arguments = [helperPath]

        let out = Pipe()
        let inp = Pipe()
        p.standardOutput = out
        p.standardInput = inp
        p.standardError = FileHandle.nullDevice
        stdinHandle = inp.fileHandleForWriting

        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self?.handleOutput(data)
        }

        p.terminationHandler = { [weak self] _ in
            // Le helper relance automatiquement s'il s'arrête.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self?.launch() }
        }

        do {
            try p.run()
            process = p
        } catch {
            NSLog("Encotch: échec lancement du helper média — \(error)")
        }
    }

    private func handleOutput(_ data: Data) {
        buffer.append(data)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let lineData = buffer.subdata(in: buffer.startIndex..<nl)
            buffer.removeSubrange(buffer.startIndex...nl)
            guard let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any]
            else { continue }

            let title = obj["title"] as? String ?? ""
            let artist = obj["artist"] as? String ?? ""
            let rate = obj["rate"] as? Double ?? 0
            let artId = obj["artId"] as? String ?? ""
            let elapsed = obj["elapsed"] as? Double ?? 0
            let duration = obj["duration"] as? Double ?? 0

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }

                // Plus rien en lecture → on efface l'état (sinon le dernier morceau
                // resterait affiché « en pause » à tort).
                if title.isEmpty {
                    guard self.hasMedia else { return }
                    self.title = ""; self.artist = ""; self.isPlaying = false
                    self.duration = 0; self.rate = 0; self.elapsed = 0
                    self.artwork = nil; self.lastArtId = "—"
                    self.refreshCompactVisibility()
                    return
                }

                // Son transitoire sans vraie durée (bip de chat, effet sonore…) :
                // on l'ignore pour ne pas l'afficher ni écraser le morceau en cours.
                guard duration >= Self.minMediaDuration else { return }

                self.title = title
                self.artist = artist
                self.isPlaying = rate > 0
                self.duration = duration
                self.rate = rate
                self.baseElapsed = elapsed
                self.baseTime = Date()
                self.elapsed = elapsed
                self.refreshCompactVisibility()
                if artId != self.lastArtId {
                    self.lastArtId = artId
                    if !artId.isEmpty, let img = NSImage(contentsOfFile: self.artworkPath) {
                        self.artwork = img
                    } else {
                        self.artwork = nil
                    }
                }
            }
        }
    }

    /// Gère l'affichage de l'île compacte : visible en lecture, et encore ~8 s
    /// après une mise en pause, puis masquée jusqu'à la reprise.
    private func refreshCompactVisibility() {
        guard hasMedia else {
            hideCompactWork?.cancel(); hideCompactWork = nil
            pausedHidden = false
            showCompact = false
            return
        }
        if isPlaying {
            hideCompactWork?.cancel(); hideCompactWork = nil
            pausedHidden = false
            showCompact = true
        } else if pausedHidden {
            showCompact = false
        } else {
            showCompact = true
            if hideCompactWork == nil {
                let work = DispatchWorkItem { [weak self] in
                    self?.showCompact = false
                    self?.pausedHidden = true
                    self?.hideCompactWork = nil
                }
                hideCompactWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + Settings.shared.pausePersistence, execute: work)
            }
        }
    }

    // MARK: - Contrôles (envoyés au helper via stdin)

    private func send(_ command: String) {
        guard let handle = stdinHandle else { return }
        handle.write((command + "\n").data(using: .utf8)!)
    }

    func togglePlayPause() { send("toggle") }
    func next()            { send("next") }
    func previous()        { send("prev") }

    func seek(toFraction fraction: Double) {
        guard duration > 0 else { return }
        let target = max(0, min(fraction, 1)) * duration
        send("seek \(target)")
        baseElapsed = target
        baseTime = Date()
        elapsed = target
    }
}

// MARK: - Source du helper (exécuté par /usr/bin/swift)

private let helperSource = #"""
import Foundation

let fwPath = "/System/Library/PrivateFrameworks/MediaRemote.framework"
guard let bundle = CFBundleCreate(kCFAllocatorDefault, URL(fileURLWithPath: fwPath) as CFURL),
      let pInfo = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteGetNowPlayingInfo" as CFString),
      let pReg = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteRegisterForNowPlayingNotifications" as CFString)
else { exit(1) }

typealias GetInfo = @convention(c) (DispatchQueue, @escaping ([String: Any]) -> Void) -> Void
typealias Reg = @convention(c) (DispatchQueue) -> Void
let getInfo = unsafeBitCast(pInfo, to: GetInfo.self)
unsafeBitCast(pReg, to: Reg.self)(DispatchQueue.main)

let pCmd = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteSendCommand" as CFString)
typealias SendCmd = @convention(c) (Int, [String: Any]?) -> Bool
let sendCmd = pCmd.map { unsafeBitCast($0, to: SendCmd.self) }

let pSeek = CFBundleGetFunctionPointerForName(bundle, "MRMediaRemoteSetElapsedTime" as CFString)
typealias SetElapsed = @convention(c) (Double) -> Void
let setElapsed = pSeek.map { unsafeBitCast($0, to: SetElapsed.self) }

let artPath = "/tmp/encotch_artwork.bin"

func emit() {
    getInfo(DispatchQueue.main) { info in
        let title = (info["kMRMediaRemoteNowPlayingInfoTitle"] as? String) ?? ""
        let artist = (info["kMRMediaRemoteNowPlayingInfoArtist"] as? String) ?? ""
        let rate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? Double) ?? 0
        let rawElapsed = (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? Double) ?? 0
        let duration = (info["kMRMediaRemoteNowPlayingInfoDuration"] as? Double) ?? 0
        // La position fournie est celle au moment du "timestamp" : on ajoute le
        // temps réellement écoulé depuis pour obtenir la position en direct.
        var elapsed = rawElapsed
        if rate > 0, let ts = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date {
            elapsed = rawElapsed + Date().timeIntervalSince(ts) * rate
        }
        if duration > 0 { elapsed = min(elapsed, duration) }
        var artId = ""
        if let data = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data, !data.isEmpty {
            try? data.write(to: URL(fileURLWithPath: artPath))
            artId = String(data.count)
        }
        let obj: [String: Any] = ["title": title, "artist": artist, "rate": rate,
                                  "artId": artId, "elapsed": elapsed, "duration": duration]
        if let d = try? JSONSerialization.data(withJSONObject: obj),
           let s = String(data: d, encoding: .utf8) {
            FileHandle.standardOutput.write((s + "\n").data(using: .utf8)!)
        }
    }
}

FileHandle.standardInput.readabilityHandler = { handle in
    guard let text = String(data: handle.availableData, encoding: .utf8) else { return }
    for raw in text.split(separator: "\n") {
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("seek ") {
            if let value = Double(line.dropFirst(5)) { setElapsed?(value) }
            continue
        }
        let code: Int
        switch line {
        case "toggle": code = 2
        case "next":   code = 4
        case "prev":   code = 5
        default: continue
        }
        _ = sendCmd?(code, nil)
    }
}

let nc = NotificationCenter.default
nc.addObserver(forName: NSNotification.Name("kMRMediaRemoteNowPlayingInfoDidChangeNotification"),
               object: nil, queue: .main) { _ in emit() }
nc.addObserver(forName: NSNotification.Name("kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"),
               object: nil, queue: .main) { _ in emit() }
Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in emit() }
emit()
RunLoop.main.run()
"""#
