import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var center: NowPlayingCenter!
    private var desktop: DesktopController!
    private var statusMenu: StatusMenuController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        center = NowPlayingCenter()
        desktop = DesktopController(center: center)
        statusMenu = StatusMenuController(center: center)

        desktop.rebuild()
        center.start()
    }

    /// Tetap berjalan di background walau tidak ada jendela biasa.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    // Tidak ada ikon Dock — aplikasi hanya hidup di menu bar.
    app.setActivationPolicy(.accessory)
    app.run()
}
