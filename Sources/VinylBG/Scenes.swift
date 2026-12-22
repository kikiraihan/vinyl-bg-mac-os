import SwiftUI
import AppKit

/// Status rendering (dimatikan saat layar tidur atau jendela tertutup app fullscreen → hemat baterai).
final class RenderState: ObservableObject {
    @Published var enabled = true
}

// MARK: - Root

struct DesktopRootView: View {
    @ObservedObject var center: NowPlayingCenter
    @ObservedObject var settings: AppSettings
    @ObservedObject var render: RenderState

    var body: some View {
        let visible = !(settings.hideWhenPaused && !center.isPlaying)
        GeometryReader { geo in
            Group {
                switch settings.scene {
                case .listeningRoom:
                    ListeningRoomScene(center: center, settings: settings, render: render, screen: geo.size)
                case .afterHours:
                    AfterHoursScene(center: center, settings: settings, render: render, screen: geo.size)
                case .turntable:
                    TurntableScene(center: center, settings: settings, render: render, screen: geo.size)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .opacity(visible ? 1 : 0)
        .animation(.easeInOut(duration: 0.9), value: visible)
        .animation(.easeInOut(duration: 0.6), value: settings.scene)
        .ignoresSafeArea()
    }
}

// MARK: - Shared pieces

/// Background artwork yang di-blur memenuhi layar.
struct ArtworkBackdrop: View {
    let image: NSImage?
    let fallback: [Color]
    var blur: CGFloat = 70
    var brightness: Double = 0
    var saturation: Double = 1.1

    var body: some View {
        // Color.clear menentukan ukuran (= layar); gambar aspect-fill di overlay tidak ikut memperbesar layout.
        Color.clear
            .background(LinearGradient(colors: fallback, startPoint: .top, endPoint: .bottom))
            .overlay {
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.medium)
                        .aspectRatio(contentMode: .fill)
                        .blur(radius: blur, opaque: true)
                        .saturation(saturation)
                        .brightness(brightness)
                        .scaleEffect(1.15)
                        .transition(.opacity)
                        .id(ObjectIdentifier(image))
                }
            }
            .clipped()
            .animation(.easeInOut(duration: 1.2), value: image.map { ObjectIdentifier($0) })
    }
}

/// Layout turntable + kartu info sesuai posisi pilihan user.
struct StageLayout<Turntable: View, Card: View>: View {
    let position: ScreenPosition
    let spacing: CGFloat
    let showCard: Bool
    @ViewBuilder var turntable: Turntable
    @ViewBuilder var card: Card

    var body: some View {
        HStack(alignment: .center, spacing: spacing) {
            if position == .right {
                if showCard { card }
                turntable
            } else {
                turntable
                if showCard { card }
            }
        }
    }
}

extension ScreenPosition {
    var horizontal: HorizontalAlignment {
        switch self {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }

    var cardAlignment: HorizontalAlignment {
        self == .right ? .trailing : .leading
    }
}

// MARK: - Scene 1: Listening Room

/// Ruang dengar hangat: dinding bernuansa artwork, lampu temaram, kabinet kayu, speaker, dan poster album berbingkai.
struct ListeningRoomScene: View {
    @ObservedObject var center: NowPlayingCenter
    @ObservedObject var settings: AppSettings
    @ObservedObject var render: RenderState
    let screen: CGSize

    private var s: CGFloat { screen.height * 0.3 * settings.displaySize.scale }

    var body: some View {
        let accent = Color(nsColor: center.accentColor)
        ZStack {
            if settings.builtInBackground {
                room(accent: accent)
            }
            StageLayout(position: settings.position, spacing: s * 0.35, showCard: settings.showTrackInfo) {
                furniture(accent: accent)
            } card: {
                NowPlayingCard(center: center, style: .warm, width: s * 1.25, alignment: settings.position.cardAlignment)
                    .offset(y: -s * 0.25)
            }
            .padding(.horizontal, screen.width * 0.06)
            .padding(.bottom, screen.height * 0.07)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Alignment(horizontal: settings.position.horizontal, vertical: .bottom))
        }
    }

    private func room(accent: Color) -> some View {
        ZStack(alignment: .bottom) {
            // Dinding: artwork blur + tone hangat
            ArtworkBackdrop(image: center.backdrop, fallback: [Color(hex: 0x3B2618), Color(hex: 0x1C110A)], blur: 90, brightness: -0.12)
            LinearGradient(
                colors: [Color(hex: 0x2B1608, opacity: 0.55), Color(hex: 0x1A0E06, opacity: 0.35), Color(hex: 0x0E0804, opacity: 0.8)],
                startPoint: .top, endPoint: .bottom
            )
            // Panel dinding vertikal halus
            HStack(spacing: screen.width * 0.08) {
                ForEach(0..<14, id: \.self) { _ in
                    Rectangle().fill(Color.black.opacity(0.08)).frame(width: 2)
                }
            }
            .frame(maxHeight: .infinity)
            // Cahaya lampu
            RadialGradient(colors: [Color(hex: 0xFFC27A, opacity: 0.38), .clear], center: lampCenter, startRadius: 0, endRadius: screen.width * 0.45)
                .blendMode(.screen)
            // Poster album berbingkai di dinding
            framedArt
                .position(x: posterX, y: screen.height * 0.3)
            // Lantai kayu
            ZStack(alignment: .top) {
                LinearGradient(colors: [Color(hex: 0x4A2C18), Color(hex: 0x1E120A)], startPoint: .top, endPoint: .bottom)
                WoodGrain(seed: 3, lineAlpha: 0.12, vertical: false)
                Rectangle().fill(Color(hex: 0x120A05)).frame(height: max(3, screen.height * 0.006))
            }
            .frame(height: screen.height * 0.17)
            // Vignette
            RadialGradient(colors: [.clear, .black.opacity(0.55)], center: .center, startRadius: screen.height * 0.35, endRadius: screen.width * 0.75)
        }
        .frame(width: screen.width, height: screen.height)
        .clipped()
    }

    private var lampCenter: UnitPoint {
        settings.position == .right ? UnitPoint(x: 0.08, y: 0.1) : UnitPoint(x: 0.92, y: 0.1)
    }

    private var posterX: CGFloat {
        switch settings.position {
        case .left: return screen.width * 0.74
        case .center: return screen.width * 0.5
        case .right: return screen.width * 0.26
        }
    }

    private var framedArt: some View {
        let side = screen.height * 0.24 * min(settings.displaySize.scale, 1.15)
        return ZStack {
            Rectangle()
                .fill(LinearGradient(colors: [Color(hex: 0x5A3820), Color(hex: 0x2A180B)], startPoint: .topLeading, endPoint: .bottomTrailing))
            Rectangle()
                .fill(Color(hex: 0xEDE6DA))
                .padding(side * 0.05)
            Group {
                if let art = center.artwork {
                    Image(nsImage: art).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                } else {
                    Color(hex: 0x2A2A2A)
                }
            }
            .frame(width: side * 0.72, height: side * 0.72)
            .clipped()
            // Pantulan kaca
            LinearGradient(colors: [.white.opacity(0.12), .clear, .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .frame(width: side, height: side)
        .shadow(color: .black.opacity(0.55), radius: side * 0.06, x: side * 0.02, y: side * 0.05)
        .opacity(settings.showTrackInfo || center.artwork != nil ? 1 : 0.6)
    }

    private func furniture(accent: Color) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: s * 0.18) {
                if settings.builtInBackground { Speaker(size: s * 0.72) }
                TiltedTurntable(
                    center: center, render: render, size: s, finish: .walnut, tilt: 50, accent: accent
                )
                if settings.builtInBackground { Speaker(size: s * 0.72) }
            }
            .padding(.horizontal, s * 0.12)
            if settings.builtInBackground {
                Credenza(width: s * 2.9, height: s * 0.62)
            }
        }
    }
}

/// Turntable dengan sudut pandang 3/4 (dimiringkan secara 3D) + sisi depan plinth.
struct TiltedTurntable: View {
    @ObservedObject var center: NowPlayingCenter
    @ObservedObject var render: RenderState
    let size: CGFloat
    let finish: PlinthFinish
    let tilt: Double
    let accent: Color

    var body: some View {
        VStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: center.isPlaying ? 1 : 30)) { ctx in
                TurntableView(
                    size: size,
                    artwork: center.artwork,
                    isPlaying: center.isPlaying,
                    hasTrack: center.hasTrack,
                    progress: center.progress(at: ctx.date),
                    finish: finish,
                    accent: accent,
                    renderingEnabled: render.enabled
                )
            }
            .rotation3DEffect(.degrees(tilt), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.35)
            .frame(width: size * 1.38, height: size * 1.06 * CGFloat(cos(tilt * .pi / 180)) + size * 0.06, alignment: .bottom)
            // Sisi depan plinth
            Rectangle()
                .fill(LinearGradient(colors: [finish.colors[1], .black.opacity(0.9)], startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.12)).frame(height: 1) }
                .frame(width: size * 1.38, height: size * 0.075)
            // Kaki
            HStack {
                ForEach(0..<2, id: \.self) { _ in
                    Ellipse().fill(Color.black.opacity(0.85)).frame(width: size * 0.12, height: size * 0.025)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(width: size * 1.2)
        }
        .shadow(color: .black.opacity(0.55), radius: size * 0.05, y: size * 0.03)
    }
}

/// Speaker rak buku dengan woofer & tweeter.
struct Speaker: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.04, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x6A3E22), Color(hex: 0x3A2010)], startPoint: .top, endPoint: .bottom))
            WoodGrain(seed: 21, lineAlpha: 0.1, vertical: true)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.04, style: .continuous))
            RoundedRectangle(cornerRadius: size * 0.03, style: .continuous)
                .fill(Color(hex: 0x1B1814))
                .padding(size * 0.05)
            VStack(spacing: size * 0.06) {
                driver(size * 0.16)
                driver(size * 0.42)
            }
        }
        .frame(width: size * 0.62, height: size)
        .shadow(color: .black.opacity(0.5), radius: size * 0.06, y: size * 0.03)
    }

    private func driver(_ d: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color(hex: 0x0C0B0A))
            Circle().strokeBorder(Color(hex: 0x3A3632), lineWidth: d * 0.08)
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0x2E2A26), Color(hex: 0x0C0B0A)], center: .center, startRadius: 0, endRadius: d * 0.3))
                .frame(width: d * 0.4, height: d * 0.4)
        }
        .frame(width: d, height: d)
    }
}

/// Kabinet kayu mid-century tempat turntable berdiri.
struct Credenza: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            // Permukaan atas
            Rectangle()
                .fill(LinearGradient(colors: [Color(hex: 0x9A6438), Color(hex: 0x6E4224)], startPoint: .top, endPoint: .bottom))
                .frame(height: height * 0.09)
            ZStack {
                LinearGradient(colors: [Color(hex: 0x6A3F22), Color(hex: 0x40240F)], startPoint: .top, endPoint: .bottom)
                WoodGrain(seed: 9, lineAlpha: 0.14, vertical: false)
                HStack(spacing: width * 0.012) {
                    ForEach(0..<3, id: \.self) { i in
                        ZStack {
                            RoundedRectangle(cornerRadius: 3)
                                .strokeBorder(Color.black.opacity(0.35), lineWidth: 1.5)
                            if i == 1 {
                                // Rak piringan: deretan sampul vinyl
                                HStack(spacing: 2) {
                                    ForEach(0..<9, id: \.self) { j in
                                        Rectangle()
                                            .fill(Color(hue: Double(j) * 0.11, saturation: 0.35, brightness: 0.35))
                                            .frame(width: width * 0.007)
                                    }
                                }
                                .padding(height * 0.08)
                            } else {
                                Capsule()
                                    .fill(Color(hex: 0xC9A15A))
                                    .frame(width: width * 0.05, height: height * 0.035)
                                    .offset(y: -height * 0.18)
                            }
                        }
                    }
                }
                .padding(height * 0.07)
            }
            .frame(height: height * 0.78)
            // Kaki
            HStack {
                leg
                Spacer()
                leg
            }
            .padding(.horizontal, width * 0.06)
            .frame(height: height * 0.13)
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.55), radius: height * 0.12, y: height * 0.06)
    }

    private var leg: some View {
        Trapezoid()
            .fill(Color(hex: 0x2E1A0C))
            .frame(width: width * 0.025)
    }
}

struct Trapezoid: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.3, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.3, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Scene 2: After Hours

/// Suasana larut malam: ruangan gelap, jendela kota bercahaya, aksen neon dari warna artwork.
struct AfterHoursScene: View {
    @ObservedObject var center: NowPlayingCenter
    @ObservedObject var settings: AppSettings
    @ObservedObject var render: RenderState
    let screen: CGSize

    private var s: CGFloat { screen.height * 0.3 * settings.displaySize.scale }

    var body: some View {
        let accent = Color(nsColor: center.accentColor)
        ZStack {
            if settings.builtInBackground {
                night(accent: accent)
            }
            StageLayout(position: settings.position, spacing: s * 0.35, showCard: settings.showTrackInfo) {
                ZStack(alignment: .bottom) {
                    // Glow neon di bawah turntable
                    Ellipse()
                        .fill(accent.opacity(center.isPlaying ? 0.55 : 0.25))
                        .frame(width: s * 2.0, height: s * 0.5)
                        .blur(radius: s * 0.18)
                        .offset(y: -s * 0.15)
                        .animation(.easeInOut(duration: 1.2), value: center.isPlaying)
                    VStack(spacing: 0) {
                        TiltedTurntable(center: center, render: render, size: s, finish: .black, tilt: 42, accent: accent)
                        if settings.builtInBackground {
                            LowTable(width: s * 2.3, height: s * 0.34, accent: accent)
                        }
                    }
                }
            } card: {
                NowPlayingCard(center: center, style: .neon, width: s * 1.25, alignment: settings.position.cardAlignment)
                    .offset(y: -s * 0.2)
            }
            .padding(.horizontal, screen.width * 0.06)
            .padding(.bottom, screen.height * 0.09)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Alignment(horizontal: settings.position.horizontal, vertical: .bottom))
        }
    }

    private func night(accent: Color) -> some View {
        ZStack {
            ArtworkBackdrop(image: center.backdrop, fallback: [Color(hex: 0x0E0F22), Color(hex: 0x05050B)], blur: 100, brightness: -0.35, saturation: 1.3)
            LinearGradient(colors: [Color(hex: 0x070818, opacity: 0.75), Color(hex: 0x030308, opacity: 0.92)], startPoint: .top, endPoint: .bottom)
            CityWindow(accent: accent)
                .frame(width: screen.width * 0.34, height: screen.height * 0.44)
                .position(x: windowX, y: screen.height * 0.28)
            // Pantulan cahaya jendela di lantai
            Ellipse()
                .fill(accent.opacity(0.12))
                .frame(width: screen.width * 0.4, height: screen.height * 0.08)
                .blur(radius: 40)
                .position(x: windowX, y: screen.height * 0.92)
            // Lantai
            VStack {
                Spacer()
                LinearGradient(colors: [Color(hex: 0x0B0B14), Color(hex: 0x020203)], startPoint: .top, endPoint: .bottom)
                    .frame(height: screen.height * 0.16)
            }
            RadialGradient(colors: [.clear, .black.opacity(0.7)], center: .center, startRadius: screen.height * 0.3, endRadius: screen.width * 0.7)
        }
        .frame(width: screen.width, height: screen.height)
        .clipped()
    }

    private var windowX: CGFloat {
        switch settings.position {
        case .left: return screen.width * 0.74
        case .center: return screen.width * 0.5
        case .right: return screen.width * 0.26
        }
    }
}

/// Jendela dengan pemandangan kota malam (digambar prosedural).
struct CityWindow: View {
    let accent: Color

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                ctx.clip(to: Path(CGRect(origin: .zero, size: size)))
                // Langit
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    Gradient(colors: [Color(hex: 0x0A0C26), Color(hex: 0x1D1438), accent.opacity(0.35)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
                ))
                var rng = SeededRandom(seed: 77)
                // Bintang
                for _ in 0..<60 {
                    let p = CGPoint(x: .random(in: 0...size.width, using: &rng), y: .random(in: 0...(size.height * 0.4), using: &rng))
                    let r = CGFloat.random(in: 0.5...1.4, using: &rng)
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: r, height: r)), with: .color(.white.opacity(.random(in: 0.3...0.9, using: &rng))))
                }
                // Bulan
                let moon = CGRect(x: size.width * 0.72, y: size.height * 0.1, width: size.width * 0.09, height: size.width * 0.09)
                ctx.fill(Path(ellipseIn: moon.insetBy(dx: -size.width * 0.03, dy: -size.width * 0.03)), with: .color(.white.opacity(0.06)))
                ctx.fill(Path(ellipseIn: moon), with: .color(Color(hex: 0xF4EED8, opacity: 0.9)))
                // Dua lapis gedung
                for layer in 0..<2 {
                    var x: CGFloat = -10
                    let shade = layer == 0 ? Color(hex: 0x15152A) : Color(hex: 0x0A0A14)
                    while x < size.width {
                        let w = CGFloat.random(in: size.width * 0.05...size.width * 0.13, using: &rng)
                        let hMin = layer == 0 ? 0.35 : 0.2
                        let hMax = layer == 0 ? 0.7 : 0.5
                        let h = CGFloat.random(in: size.height * hMin...size.height * hMax, using: &rng)
                        let rect = CGRect(x: x, y: size.height - h, width: w, height: h)
                        ctx.fill(Path(rect), with: .color(shade))
                        // Jendela gedung yang menyala
                        let cols = max(2, Int(w / 7))
                        let rows = Int(h / 9)
                        for r in 0..<rows {
                            for c in 0..<cols {
                                let roll = Double.random(in: 0...1, using: &rng)
                                if roll >= (layer == 0 ? 0.18 : 0.3) { continue }
                                let wx = rect.minX + 3 + CGFloat(c) * (w - 6) / CGFloat(cols)
                                let wy = rect.minY + 4 + CGFloat(r) * 9
                                let lit: Color = Double.random(in: 0...1, using: &rng) < 0.2 ? accent : Color(hex: 0xFFD58A)
                                ctx.fill(Path(CGRect(x: wx, y: wy, width: 2.5, height: 3.5)), with: .color(lit.opacity(.random(in: 0.4...0.95, using: &rng))))
                            }
                        }
                        x += w + CGFloat.random(in: 0...6, using: &rng)
                    }
                }
            }
            // Kusen jendela
            GeometryReader { geo in
                let t = max(4, geo.size.width * 0.018)
                ZStack {
                    Rectangle().strokeBorder(Color(hex: 0x0B0B10), lineWidth: t * 1.6)
                    Rectangle().fill(Color(hex: 0x0B0B10)).frame(width: t)
                    Rectangle().fill(Color(hex: 0x0B0B10)).frame(height: t).offset(y: -geo.size.height * 0.12)
                }
            }
            // Pantulan kaca
            LinearGradient(colors: [.white.opacity(0.06), .clear, .white.opacity(0.03)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipped()
        .shadow(color: accent.opacity(0.25), radius: 60)
    }
}

/// Meja rendah hitam mengkilap dengan strip LED aksen.
struct LowTable: View {
    let width: CGFloat
    let height: CGFloat
    let accent: Color

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(LinearGradient(colors: [Color(hex: 0x2A2A34), Color(hex: 0x121218)], startPoint: .top, endPoint: .bottom))
                .frame(height: height * 0.12)
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color(hex: 0x111117), Color(hex: 0x050507)], startPoint: .top, endPoint: .bottom)
                Rectangle()
                    .fill(accent)
                    .frame(height: max(2, height * 0.025))
                    .shadow(color: accent, radius: height * 0.15)
                    .padding(.bottom, height * 0.08)
            }
            .frame(height: height * 0.88)
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.7), radius: height * 0.2, y: height * 0.1)
    }
}

// MARK: - Scene 3: Turntable

/// Fokus pada turntable besar tampak atas di atas artwork yang di-blur.
struct TurntableScene: View {
    @ObservedObject var center: NowPlayingCenter
    @ObservedObject var settings: AppSettings
    @ObservedObject var render: RenderState
    let screen: CGSize

    private var s: CGFloat { screen.height * 0.5 * settings.displaySize.scale }

    var body: some View {
        let accent = Color(nsColor: center.accentColor)
        ZStack {
            if settings.builtInBackground {
                ZStack {
                    ArtworkBackdrop(image: center.backdrop, fallback: [Color(hex: 0x26262C), Color(hex: 0x0C0C0F)], blur: 80, brightness: -0.2, saturation: 1.2)
                    Color.black.opacity(0.25)
                    RadialGradient(colors: [.clear, .black.opacity(0.6)], center: .center, startRadius: screen.height * 0.3, endRadius: screen.width * 0.7)
                }
                .frame(width: screen.width, height: screen.height)
            }
            StageLayout(position: settings.position, spacing: s * 0.18, showCard: settings.showTrackInfo) {
                TimelineView(.periodic(from: .now, by: center.isPlaying ? 1 : 30)) { ctx in
                    TurntableView(
                        size: s,
                        artwork: center.artwork,
                        isPlaying: center.isPlaying,
                        hasTrack: center.hasTrack,
                        progress: center.progress(at: ctx.date),
                        finish: .silver,
                        accent: accent,
                        renderingEnabled: render.enabled
                    )
                }
                .frame(width: s * 1.38, height: s * 1.06)
                .shadow(color: .black.opacity(0.6), radius: s * 0.06, y: s * 0.04)
            } card: {
                NowPlayingCard(center: center, style: .minimal, width: s * 0.8, alignment: settings.position.cardAlignment)
            }
            .padding(.horizontal, screen.width * 0.06)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Alignment(horizontal: settings.position.horizontal, vertical: .center))
        }
    }
}
