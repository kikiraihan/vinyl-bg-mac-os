import AppKit
import SwiftUI
import Combine

/// Jendela borderless di level desktop: di atas wallpaper, di bawah ikon desktop,
/// click-through, dan muncul di semua Space.
final class DesktopWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        isMovable = false
        animationBehavior = .none
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Mengatur satu DesktopWindow per monitor.
@MainActor
final class DesktopController {
    private var windows: [DesktopWindow] = []
    private let center: NowPlayingCenter
    private let settings = AppSettings.shared
    private let render = RenderState()
    private var cancellables = Set<AnyCancellable>()
    private var screensAsleep = false

    init(center: NowPlayingCenter) {
        self.center = center

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.rebuild() }
            .store(in: &cancellables)

        settings.$allDisplays
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.rebuild() }
            }
            .store(in: &cancellables)

        // Hentikan animasi saat layar tidur / dikunci.
        let ws = NSWorkspace.shared.notificationCenter
        ws.publisher(for: NSWorkspace.screensDidSleepNotification)
            .sink { [weak self] _ in self?.screensAsleep = true; self?.updateRenderState() }
            .store(in: &cancellables)
        ws.publisher(for: NSWorkspace.screensDidWakeNotification)
            .sink { [weak self] _ in self?.screensAsleep = false; self?.updateRenderState() }
            .store(in: &cancellables)
        ws.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .sink { [weak self] _ in self?.updateRenderState() }
            .store(in: &cancellables)
    }

    func rebuild() {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()

        let screens: [NSScreen]
        if settings.allDisplays {
            screens = NSScreen.screens
        } else {
            // Layar pertama = layar dengan menu bar.
            screens = Array(NSScreen.screens.prefix(1))
        }

        for screen in screens {
            let window = DesktopWindow(screen: screen)
            let root = DesktopRootView(center: center, settings: settings, render: render)
            let hosting = NSHostingView(rootView: root)
            hosting.frame = NSRect(origin: .zero, size: screen.frame.size)
            hosting.autoresizingMask = [.width, .height]
            window.contentView = hosting
            window.orderFrontRegardless()
            NotificationCenter.default.addObserver(
                self, selector: #selector(occlusionChanged(_:)),
                name: NSWindow.didChangeOcclusionStateNotification, object: window
            )
            windows.append(window)
        }
        updateRenderState()
    }

    @objc private func occlusionChanged(_ note: Notification) {
        updateRenderState()
    }

    /// Render hanya jika minimal satu jendela terlihat (tidak tertutup app fullscreen) dan layar menyala.
    private func updateRenderState() {
        let anyVisible = windows.contains { $0.occlusionState.contains(.visible) }
        let enabled = !screensAsleep && (anyVisible || windows.isEmpty)
        if render.enabled != enabled {
            render.enabled = enabled
        }
    }
}
