import AppKit
import Combine
import ServiceManagement

/// NSMenuItem dengan closure supaya pembuatan menu lebih ringkas.
final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func fire() { handler() }
}

/// Ikon menu bar beserta seluruh pengaturan aplikasi (tanpa ikon Dock).
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let center: NowPlayingCenter
    private let settings = AppSettings.shared
    private var cancellables = Set<AnyCancellable>()

    init(center: NowPlayingCenter) {
        self.center = center
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        updateIcon()

        center.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.updateIcon() }
            .store(in: &cancellables)
    }

    private func updateIcon() {
        let name = center.isPlaying ? "record.circle.fill" : "record.circle"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "VinylBG")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = center.track.map { "\($0.title) — \($0.artist)" } ?? "VinylBG"
    }

    // MARK: NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        // Now playing
        if let track = center.track {
            let header = NSMenuItem(title: track.title, action: nil, keyEquivalent: "")
            header.isEnabled = false
            header.attributedTitle = NSAttributedString(
                string: track.title,
                attributes: [.font: NSFont.boldSystemFont(ofSize: 13)]
            )
            menu.addItem(header)
            let sub = NSMenuItem(title: "\(track.artist) — \(center.activePlayer?.displayName ?? "")", action: nil, keyEquivalent: "")
            sub.isEnabled = false
            menu.addItem(sub)
        } else {
            let idle = NSMenuItem(title: "Nothing Playing", action: nil, keyEquivalent: "")
            idle.isEnabled = false
            menu.addItem(idle)
        }

        let hasPlayer = PlayerKind.allCases.contains { $0.isRunning }
        let playPause = ClosureMenuItem(center.isPlaying ? "Pause" : "Play") { [weak self] in self?.center.send(.playPause) }
        let next = ClosureMenuItem("Next Track") { [weak self] in self?.center.send(.next) }
        let previous = ClosureMenuItem("Previous Track") { [weak self] in self?.center.send(.previous) }
        [playPause, next, previous].forEach {
            $0.isEnabled = hasPlayer
            menu.addItem($0)
        }

        menu.addItem(.separator())

        // Scene
        menu.addItem(submenu("Scene", options: SceneKind.allCases, title: \.title, selected: settings.scene) { [weak self] in
            self?.settings.scene = $0
        })
        // Ukuran
        menu.addItem(submenu("Display Size", options: DisplaySize.allCases, title: \.title, selected: settings.displaySize) { [weak self] in
            self?.settings.displaySize = $0
        })
        // Posisi
        menu.addItem(submenu("Position", options: ScreenPosition.allCases, title: \.title, selected: settings.position) { [weak self] in
            self?.settings.position = $0
        })
        // Sumber musik
        menu.addItem(submenu("Music Source", options: MusicSource.allCases, title: \.title, selected: settings.source) { [weak self] in
            self?.settings.source = $0
        })

        menu.addItem(.separator())

        menu.addItem(ClosureMenuItem("Built-in Background", checked: settings.builtInBackground) { [weak self] in
            self?.settings.builtInBackground.toggle()
        })
        menu.addItem(ClosureMenuItem("Show Track Info", checked: settings.showTrackInfo) { [weak self] in
            self?.settings.showTrackInfo.toggle()
        })
        menu.addItem(ClosureMenuItem("Hide When Paused", checked: settings.hideWhenPaused) { [weak self] in
            self?.settings.hideWhenPaused.toggle()
        })
        menu.addItem(ClosureMenuItem("Show on All Displays", checked: settings.allDisplays) { [weak self] in
            self?.settings.allDisplays.toggle()
        })

        menu.addItem(.separator())

        menu.addItem(ClosureMenuItem("Launch at Login", checked: LaunchAtLogin.isEnabled) {
            LaunchAtLogin.isEnabled.toggle()
        })
        menu.addItem(ClosureMenuItem("About VinylBG") {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.orderFrontStandardAboutPanel(nil)
        })
        menu.addItem(ClosureMenuItem("Quit VinylBG", key: "q") {
            NSApp.terminate(nil)
        })
    }

    private func submenu<T: Equatable>(
        _ title: String,
        options: [T],
        title optionTitle: KeyPath<T, String>,
        selected: T,
        onSelect: @escaping (T) -> Void
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu(title: title)
        for option in options {
            sub.addItem(ClosureMenuItem(option[keyPath: optionTitle], checked: option == selected) {
                onSelect(option)
            })
        }
        item.submenu = sub
        return item
    }
}

/// Launch at login memakai SMAppService (macOS 13+).
enum LaunchAtLogin {
    static var isEnabled: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                NSLog("VinylBG launch at login error: \(error)")
            }
        }
    }
}
