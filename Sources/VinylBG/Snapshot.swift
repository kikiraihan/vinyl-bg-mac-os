import AppKit
import SwiftUI

/// Mode `--snapshot <folder>`: render setiap scene ke PNG dengan data contoh, lalu keluar.
/// Berguna untuk mengecek tampilan tanpa Apple Music/Spotify (mis. di CI).
@MainActor
enum SnapshotRenderer {
    static func run(outputDir: String) {
        let size = CGSize(width: 1440, height: 900)
        let center = NowPlayingCenter()
        let settings = AppSettings.shared
        let render = RenderState()

        let track = Track(id: "preview", title: "Midnight Grooves", artist: "The Analog Club", album: "Side A", duration: 245, artworkURL: nil)
        center.setPreview(track: track, state: .playing, position: 96, artwork: sampleArtwork())

        try? FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

        let combos: [(SceneKind, ScreenPosition, Bool, String)] = [
            (.listeningRoom, .center, true, "listening-room"),
            (.afterHours, .left, true, "after-hours"),
            (.turntable, .right, true, "turntable"),
            (.listeningRoom, .left, false, "no-background"),
        ]
        let saved = (settings.scene, settings.position, settings.builtInBackground)
        for (scene, position, background, name) in combos {
            settings.scene = scene
            settings.position = position
            settings.builtInBackground = background
            let view = DesktopRootView(center: center, settings: settings, render: render)
                .frame(width: size.width, height: size.height)
                .background(background ? Color.clear : Color(hex: 0x3A6EA5))
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            if let image = renderer.nsImage,
               let tiff = image.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                let url = URL(fileURLWithPath: outputDir).appendingPathComponent("\(name).png")
                try? png.write(to: url)
                print("wrote \(url.path)")
            } else {
                print("failed to render \(name)")
            }
        }
        settings.scene = saved.0
        settings.position = saved.1
        settings.builtInBackground = saved.2
    }

    /// Artwork contoh: gradasi + bentuk geometris.
    private static func sampleArtwork() -> NSImage {
        let side: CGFloat = 600
        let image = NSImage(size: NSSize(width: side, height: side))
        image.lockFocus()
        NSGradient(colors: [NSColor(calibratedRed: 0.95, green: 0.45, blue: 0.3, alpha: 1),
                            NSColor(calibratedRed: 0.35, green: 0.15, blue: 0.55, alpha: 1)])?
            .draw(in: NSRect(x: 0, y: 0, width: side, height: side), angle: -60)
        NSColor(calibratedRed: 1, green: 0.85, blue: 0.4, alpha: 0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: side * 0.3, y: side * 0.35, width: side * 0.4, height: side * 0.4)).fill()
        NSColor.black.withAlphaComponent(0.35).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: side, height: side * 0.3)).fill()
        image.unlockFocus()
        return image
    }
}
