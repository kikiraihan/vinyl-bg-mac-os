import AppKit
import Combine

// MARK: - Player

enum PlayerKind: String, CaseIterable {
    case appleMusic
    case spotify

    var bundleID: String {
        switch self {
        case .appleMusic: return "com.apple.Music"
        case .spotify: return "com.spotify.client"
        }
    }

    /// Nama aplikasi untuk AppleScript (`tell application "..."`).
    var scriptName: String {
        switch self {
        case .appleMusic: return "Music"
        case .spotify: return "Spotify"
        }
    }

    var displayName: String {
        switch self {
        case .appleMusic: return "Apple Music"
        case .spotify: return "Spotify"
        }
    }

    /// Notifikasi yang dikirim player via DistributedNotificationCenter setiap kali state berubah.
    var notificationName: Notification.Name {
        switch self {
        case .appleMusic: return Notification.Name("com.apple.Music.playerInfo")
        case .spotify: return Notification.Name("com.spotify.client.PlaybackStateChanged")
        }
    }

    var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// Script AppleScript untuk mengambil state lengkap. Mengembalikan list:
    /// {state, name, artist, album, durationSeconds, positionSeconds, trackID, artworkURL?}
    var stateScript: String {
        switch self {
        case .appleMusic:
            return """
            tell application "Music"
                set ps to "stopped"
                if player state is playing then
                    set ps to "playing"
                else if player state is paused then
                    set ps to "paused"
                else if player state is fast forwarding or player state is rewinding then
                    set ps to "playing"
                end if
                if ps is "stopped" then return {ps}
                try
                    set t to current track
                    set pp to 0
                    try
                        set pp to player position
                    end try
                    return {ps, name of t, artist of t, album of t, duration of t, pp, persistent ID of t, ""}
                on error
                    return {ps}
                end try
            end tell
            """
        case .spotify:
            return """
            tell application "Spotify"
                set ps to "stopped"
                if player state is playing then
                    set ps to "playing"
                else if player state is paused then
                    set ps to "paused"
                end if
                if ps is "stopped" then return {ps}
                try
                    set t to current track
                    return {ps, name of t, artist of t, album of t, (duration of t) / 1000, player position, id of t, artwork url of t}
                on error
                    return {ps}
                end try
            end tell
            """
        }
    }
}

enum PlayerCommand {
    case playPause, next, previous

    var scriptVerb: String {
        switch self {
        case .playPause: return "playpause"
        case .next: return "next track"
        case .previous: return "previous track"
        }
    }
}

// MARK: - Model

struct Track: Equatable {
    var id: String
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var artworkURL: URL?
}

enum PlaybackState: String {
    case playing, paused, stopped
}

private struct PlayerSnapshot {
    var state: PlaybackState = .stopped
    var track: Track?
    var position: Double = 0
    var positionDate = Date()
    var lastPlayedAt: Date = .distantPast
}

// MARK: - AppleScript runner

enum AppleScriptRunner {
    private static let queue = DispatchQueue(label: "vinylbg.applescript", qos: .userInitiated)

    static func run(_ source: String, completion: ((NSAppleEventDescriptor?) -> Void)? = nil) {
        queue.async {
            var error: NSDictionary?
            let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
            if let error {
                NSLog("VinylBG AppleScript error: \(error)")
            }
            let output = error == nil ? result : nil
            DispatchQueue.main.async { completion?(output) }
        }
    }
}

// MARK: - Now Playing Center

/// Memantau Apple Music & Spotify, lalu mempublikasikan lagu yang sedang diputar beserta artwork-nya.
@MainActor
final class NowPlayingCenter: ObservableObject {
    @Published private(set) var activePlayer: PlayerKind?
    @Published private(set) var track: Track?
    @Published private(set) var state: PlaybackState = .stopped
    @Published private(set) var artwork: NSImage?
    /// Versi kecil artwork untuk background blur (lebih ringan).
    @Published private(set) var backdrop: NSImage?
    @Published private(set) var accentColor: NSColor = NSColor(calibratedRed: 0.93, green: 0.62, blue: 0.32, alpha: 1)

    private var position: Double = 0
    private var positionDate = Date()

    private var snapshots: [PlayerKind: PlayerSnapshot] = [:]
    private var artworkKey: String?
    private let artworkCache = NSCache<NSString, NSImage>()
    private var pollTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private let settings = AppSettings.shared

    var isPlaying: Bool { state == .playing }
    var hasTrack: Bool { track != nil }

    func position(at date: Date) -> Double {
        guard let track else { return 0 }
        var value = position
        if state == .playing {
            value += date.timeIntervalSince(positionDate)
        }
        if track.duration > 0 {
            value = min(value, track.duration)
        }
        return max(0, value)
    }

    func progress(at date: Date) -> Double {
        guard let track, track.duration > 0 else { return 0 }
        return min(1, max(0, position(at: date) / track.duration))
    }

    /// Isi state secara manual (dipakai mode `--snapshot` untuk render preview).
    func setPreview(track: Track, state: PlaybackState, position: Double, artwork: NSImage?) {
        activePlayer = .spotify
        self.track = track
        self.state = state
        self.position = position
        positionDate = Date()
        setArtwork(artwork)
    }

    // MARK: Lifecycle

    func start() {
        artworkCache.countLimit = 40

        let distributed = DistributedNotificationCenter.default()
        for player in PlayerKind.allCases {
            distributed.addObserver(forName: player.notificationName, object: nil, queue: .main) { [weak self] note in
                let info = note.userInfo
                MainActor.assumeIsolated {
                    self?.handleNotification(player: player, userInfo: info)
                }
            }
        }

        // Player ditutup → tandai stopped.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier
            MainActor.assumeIsolated {
                guard let self, let player = PlayerKind.allCases.first(where: { $0.bundleID == bundleID }) else { return }
                self.snapshots[player] = PlayerSnapshot()
                self.recomputeActive()
            }
        }

        settings.$source
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.recomputeActive() }
            .store(in: &cancellables)

        refreshAll()

        // Notifikasi Apple Music tidak membawa posisi, jadi kita sinkronkan posisi secara berkala.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshAll() }
        }
    }

    func refreshAll() {
        for player in PlayerKind.allCases {
            refresh(player)
        }
    }

    /// Kirim perintah play/pause/next/previous ke player yang aktif.
    func send(_ command: PlayerCommand) {
        let target = activePlayer ?? preferredRunningPlayer()
        guard let target, target.isRunning else { return }
        AppleScriptRunner.run("tell application \"\(target.scriptName)\" to \(command.scriptVerb)") { [weak self] _ in
            self?.refresh(target)
        }
    }

    private func preferredRunningPlayer() -> PlayerKind? {
        switch settings.source {
        case .appleMusic: return .appleMusic
        case .spotify: return .spotify
        case .automatic: return PlayerKind.allCases.first(where: { $0.isRunning })
        }
    }

    // MARK: Notifications

    private func handleNotification(player: PlayerKind, userInfo: [AnyHashable: Any]?) {
        guard let info = userInfo else { return }
        var snap = snapshots[player] ?? PlayerSnapshot()
        let stateString = (info["Player State"] as? String)?.lowercased() ?? "stopped"
        let newState = PlaybackState(rawValue: stateString) ?? .stopped

        if newState == .stopped {
            snap = PlayerSnapshot(lastPlayedAt: snap.lastPlayedAt)
        } else {
            let id: String
            let duration: Double
            switch player {
            case .appleMusic:
                if let pid = info["PersistentID"] {
                    id = "\(pid)"
                } else {
                    id = "\(info["Name"] ?? "")|\(info["Artist"] ?? "")"
                }
                duration = ((info["Total Time"] as? NSNumber)?.doubleValue ?? 0) / 1000
            case .spotify:
                id = info["Track ID"] as? String ?? "\(info["Name"] ?? "")"
                duration = ((info["Duration"] as? NSNumber)?.doubleValue ?? 0) / 1000
            }
            let sameTrack = snap.track?.id == id
            snap.track = Track(
                id: id,
                title: info["Name"] as? String ?? snap.track?.title ?? "",
                artist: info["Artist"] as? String ?? snap.track?.artist ?? "",
                album: info["Album"] as? String ?? snap.track?.album ?? "",
                duration: duration > 0 ? duration : (snap.track?.duration ?? 0),
                artworkURL: sameTrack ? snap.track?.artworkURL : nil
            )
            // Hitung posisi saat ini sebelum state berubah.
            let now = Date()
            if let pos = (info["Playback Position"] as? NSNumber)?.doubleValue {
                snap.position = pos
            } else if sameTrack {
                if snap.state == .playing { snap.position += now.timeIntervalSince(snap.positionDate) }
            } else {
                snap.position = 0
            }
            snap.positionDate = now
            if newState == .playing && snap.state != .playing {
                snap.lastPlayedAt = now
            }
        }
        snap.state = newState
        snapshots[player] = snap
        recomputeActive()

        // Ambil detail lengkap (posisi akurat & URL artwork).
        refresh(player)
    }

    // MARK: AppleScript polling

    private func refresh(_ player: PlayerKind) {
        guard player.isRunning else {
            if snapshots[player]?.state != .stopped && snapshots[player] != nil {
                snapshots[player] = PlayerSnapshot(lastPlayedAt: snapshots[player]?.lastPlayedAt ?? .distantPast)
                recomputeActive()
            }
            return
        }
        AppleScriptRunner.run(player.stateScript) { [weak self] descriptor in
            guard let self, let descriptor else { return }
            self.apply(descriptor: descriptor, for: player)
        }
    }

    private func apply(descriptor: NSAppleEventDescriptor, for player: PlayerKind) {
        // Player bisa saja sudah ditutup ketika script selesai.
        guard player.isRunning else { return }
        let count = descriptor.numberOfItems
        guard count >= 1, let stateString = descriptor.atIndex(1)?.stringValue else { return }
        let newState = PlaybackState(rawValue: stateString) ?? .stopped
        var snap = snapshots[player] ?? PlayerSnapshot()
        let now = Date()

        if newState == .stopped || count < 7 {
            if newState == .stopped {
                snap = PlayerSnapshot(lastPlayedAt: snap.lastPlayedAt)
            } else {
                // State diketahui tapi detail lagu tidak (mis. stream radio).
                if newState == .playing && snap.state != .playing { snap.lastPlayedAt = now }
                snap.state = newState
            }
            snapshots[player] = snap
            recomputeActive()
            return
        }

        let title = descriptor.atIndex(2)?.stringValue ?? ""
        let artist = descriptor.atIndex(3)?.stringValue ?? ""
        let album = descriptor.atIndex(4)?.stringValue ?? ""
        let duration = descriptor.atIndex(5)?.doubleValue ?? 0
        let position = descriptor.atIndex(6)?.doubleValue ?? 0
        let id = descriptor.atIndex(7)?.stringValue ?? "\(title)|\(artist)"
        var artworkURL: URL?
        if count >= 8, var urlString = descriptor.atIndex(8)?.stringValue, !urlString.isEmpty {
            if urlString.hasPrefix("http://") {
                urlString = "https://" + urlString.dropFirst("http://".count)
            }
            artworkURL = URL(string: urlString)
        }

        if newState == .playing && snap.state != .playing {
            snap.lastPlayedAt = now
        }
        snap.state = newState
        snap.track = Track(id: id, title: title, artist: artist, album: album, duration: duration, artworkURL: artworkURL)
        snap.position = position
        snap.positionDate = now
        snapshots[player] = snap
        recomputeActive(detailsComplete: true)
    }

    // MARK: Active player selection

    private func recomputeActive(detailsComplete: Bool = false) {
        let candidates: [PlayerKind]
        switch settings.source {
        case .automatic: candidates = PlayerKind.allCases
        case .appleMusic: candidates = [.appleMusic]
        case .spotify: candidates = [.spotify]
        }

        let playing = candidates
            .filter { snapshots[$0]?.state == .playing }
            .max { (snapshots[$0]?.lastPlayedAt ?? .distantPast) < (snapshots[$1]?.lastPlayedAt ?? .distantPast) }
        let loaded = candidates
            .filter { snapshots[$0]?.track != nil && snapshots[$0]?.state != .stopped }
            .max { (snapshots[$0]?.lastPlayedAt ?? .distantPast) < (snapshots[$1]?.lastPlayedAt ?? .distantPast) }

        guard let chosen = playing ?? loaded, let snap = snapshots[chosen] else {
            activePlayer = nil
            track = nil
            state = .stopped
            position = 0
            return
        }

        if activePlayer != chosen { activePlayer = chosen }
        if track != snap.track { track = snap.track }
        if state != snap.state { state = snap.state }
        position = snap.position
        positionDate = snap.positionDate

        if let t = snap.track {
            // Untuk Spotify tunggu sampai URL artwork tersedia dari AppleScript.
            let ready = chosen == .appleMusic || t.artworkURL != nil || detailsComplete
            if ready {
                loadArtwork(for: chosen, track: t)
            }
        }
    }

    // MARK: Artwork

    private func loadArtwork(for player: PlayerKind, track: Track) {
        let key = "\(player.rawValue)|\(track.id)"
        guard key != artworkKey else { return }
        artworkKey = key

        if let cached = artworkCache.object(forKey: key as NSString) {
            setArtwork(cached)
            return
        }

        switch player {
        case .spotify:
            if let url = track.artworkURL {
                download(url, key: key, fallbackTrack: track)
            } else {
                searchITunes(for: track, key: key)
            }
        case .appleMusic:
            let script = """
            tell application "Music"
                try
                    return raw data of artwork 1 of current track
                on error
                    return ""
                end try
            end tell
            """
            AppleScriptRunner.run(script) { [weak self] descriptor in
                guard let self, self.artworkKey == key else { return }
                if let data = descriptor?.data, data.count > 32, let image = NSImage(data: data) {
                    self.store(image, key: key)
                } else {
                    self.searchITunes(for: track, key: key)
                }
            }
        }
    }

    private func download(_ url: URL, key: String, fallbackTrack: Track?) {
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            let image = data.flatMap { NSImage(data: $0) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.artworkKey == key else { return }
                    if let image {
                        self.store(image, key: key)
                    } else if let fallbackTrack {
                        self.searchITunes(for: fallbackTrack, key: key)
                    } else {
                        self.setArtwork(nil)
                    }
                }
            }
        }.resume()
    }

    /// Fallback: cari cover album di iTunes Search API (untuk lagu streaming tanpa artwork lokal).
    private func searchITunes(for track: Track, key: String) {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        let term = [track.artist, track.album.isEmpty ? track.title : track.album]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        components.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: "album"),
            URLQueryItem(name: "limit", value: "1"),
        ]
        guard !term.isEmpty, let url = components.url else {
            setArtwork(nil)
            return
        }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            var artURL: URL?
            if let data,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = json["results"] as? [[String: Any]],
               let art = results.first?["artworkUrl100"] as? String {
                artURL = URL(string: art.replacingOccurrences(of: "100x100bb", with: "1000x1000bb"))
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.artworkKey == key else { return }
                    if let artURL {
                        self.download(artURL, key: key, fallbackTrack: nil)
                    } else {
                        self.setArtwork(nil)
                    }
                }
            }
        }.resume()
    }

    private func store(_ image: NSImage, key: String) {
        artworkCache.setObject(image, forKey: key as NSString)
        setArtwork(image)
    }

    private func setArtwork(_ image: NSImage?) {
        artwork = image
        backdrop = image?.resized(maxDimension: 160)
        if let color = image?.vibrantAverageColor() {
            accentColor = color
        }
    }
}

// MARK: - NSImage helpers

extension NSImage {
    func resized(maxDimension: CGFloat) -> NSImage {
        let ratio = min(maxDimension / max(size.width, 1), maxDimension / max(size.height, 1), 1)
        let newSize = NSSize(width: max(1, size.width * ratio), height: max(1, size.height * ratio))
        let image = NSImage(size: newSize)
        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        draw(in: NSRect(origin: .zero, size: newSize), from: .zero, operation: .copy, fraction: 1)
        image.unlockFocus()
        return image
    }

    /// Warna rata-rata artwork yang dibuat lebih "hidup", dipakai sebagai warna aksen scene.
    func vibrantAverageColor() -> NSColor? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let base = NSColor(
            calibratedRed: CGFloat(pixel[0]) / 255,
            green: CGFloat(pixel[1]) / 255,
            blue: CGFloat(pixel[2]) / 255,
            alpha: 1
        )
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        base.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return NSColor(calibratedHue: h, saturation: min(1, max(0.35, s * 1.6)), brightness: max(0.7, b), alpha: 1)
    }
}
