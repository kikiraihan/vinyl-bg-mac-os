import Foundation
import Combine

// MARK: - Pilihan pengaturan

/// Tiga scene, sama seperti aplikasi aslinya: Listening Room, After Hours, Turntable.
enum SceneKind: String, CaseIterable, Identifiable {
    case listeningRoom
    case afterHours
    case turntable

    var id: String { rawValue }

    var title: String {
        switch self {
        case .listeningRoom: return "Listening Room"
        case .afterHours: return "After Hours"
        case .turntable: return "Turntable"
        }
    }
}

/// Ukuran tampilan turntable di desktop.
enum DisplaySize: String, CaseIterable, Identifiable {
    case small, medium, large, extraLarge

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        }
    }

    var scale: CGFloat {
        switch self {
        case .small: return 0.75
        case .medium: return 1.0
        case .large: return 1.22
        case .extraLarge: return 1.45
        }
    }
}

/// Posisi turntable di layar.
enum ScreenPosition: String, CaseIterable, Identifiable {
    case left, center, right

    var id: String { rawValue }

    var title: String {
        switch self {
        case .left: return "Left"
        case .center: return "Center"
        case .right: return "Right"
        }
    }
}

/// Sumber musik yang dipantau.
enum MusicSource: String, CaseIterable, Identifiable {
    case automatic, appleMusic, spotify

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return "Automatic"
        case .appleMusic: return "Apple Music"
        case .spotify: return "Spotify"
        }
    }
}

// MARK: - Penyimpanan pengaturan (UserDefaults)

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    @Published var scene: SceneKind {
        didSet { defaults.set(scene.rawValue, forKey: Keys.scene) }
    }
    @Published var displaySize: DisplaySize {
        didSet { defaults.set(displaySize.rawValue, forKey: Keys.displaySize) }
    }
    @Published var position: ScreenPosition {
        didSet { defaults.set(position.rawValue, forKey: Keys.position) }
    }
    @Published var source: MusicSource {
        didSet { defaults.set(source.rawValue, forKey: Keys.source) }
    }
    /// Background bawaan (ruangan + artwork blur). Jika dimatikan, wallpaper milik user yang terlihat.
    @Published var builtInBackground: Bool {
        didSet { defaults.set(builtInBackground, forKey: Keys.builtInBackground) }
    }
    /// Sembunyikan wallpaper artwork ketika musik di-pause.
    @Published var hideWhenPaused: Bool {
        didSet { defaults.set(hideWhenPaused, forKey: Keys.hideWhenPaused) }
    }
    /// Tampilkan kartu now playing (judul, artis, progress bar).
    @Published var showTrackInfo: Bool {
        didSet { defaults.set(showTrackInfo, forKey: Keys.showTrackInfo) }
    }
    /// Tampilkan di semua monitor atau hanya monitor utama.
    @Published var allDisplays: Bool {
        didSet { defaults.set(allDisplays, forKey: Keys.allDisplays) }
    }

    private enum Keys {
        static let scene = "scene"
        static let displaySize = "displaySize"
        static let position = "position"
        static let source = "source"
        static let builtInBackground = "builtInBackground"
        static let hideWhenPaused = "hideWhenPaused"
        static let showTrackInfo = "showTrackInfo"
        static let allDisplays = "allDisplays"
    }

    private init() {
        scene = SceneKind(rawValue: defaults.string(forKey: Keys.scene) ?? "") ?? .listeningRoom
        displaySize = DisplaySize(rawValue: defaults.string(forKey: Keys.displaySize) ?? "") ?? .medium
        position = ScreenPosition(rawValue: defaults.string(forKey: Keys.position) ?? "") ?? .center
        source = MusicSource(rawValue: defaults.string(forKey: Keys.source) ?? "") ?? .automatic
        builtInBackground = defaults.object(forKey: Keys.builtInBackground) as? Bool ?? true
        hideWhenPaused = defaults.object(forKey: Keys.hideWhenPaused) as? Bool ?? false
        showTrackInfo = defaults.object(forKey: Keys.showTrackInfo) as? Bool ?? true
        allDisplays = defaults.object(forKey: Keys.allDisplays) as? Bool ?? true
    }
}
