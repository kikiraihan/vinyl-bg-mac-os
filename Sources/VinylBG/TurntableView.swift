import SwiftUI
import AppKit

// MARK: - Helpers

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// RNG deterministik supaya tekstur (serat kayu, alur piringan, gedung) selalu sama.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

enum PlinthFinish {
    case walnut, black, silver

    var colors: [Color] {
        switch self {
        case .walnut: return [Color(hex: 0x7A4A2A), Color(hex: 0x4A2A16)]
        case .black: return [Color(hex: 0x26262A), Color(hex: 0x0C0C0E)]
        case .silver: return [Color(hex: 0xD9D9DC), Color(hex: 0x9A9AA0)]
        }
    }

    var hasGrain: Bool { self == .walnut }
}

// MARK: - Spin physics

/// Menyimpan sudut & kecepatan piringan. 33⅓ RPM = 200°/detik.
/// Saat play piringan berakselerasi, saat pause melambat perlahan seperti turntable sungguhan.
final class SpinModel {
    private(set) var angle: Double = 0
    private(set) var speed: Double = 0
    private var last: Date?

    static let rpm33: Double = 200

    func advance(to date: Date, playing: Bool) -> Double {
        let dt = min(max(date.timeIntervalSince(last ?? date), 0), 0.1)
        last = date
        let target = playing ? SpinModel.rpm33 : 0
        let rate = playing ? 2.6 : 1.4
        speed += (target - speed) * (1 - exp(-rate * dt))
        if !playing && speed < 0.6 { speed = 0 }
        angle = (angle + speed * dt).truncatingRemainder(dividingBy: 360)
        return angle
    }
}

// MARK: - Turntable

/// Turntable tampak atas yang digambar secara prosedural.
/// `size` adalah ukuran referensi (≈ diameter platter).
struct TurntableView: View {
    let size: CGFloat
    let artwork: NSImage?
    let isPlaying: Bool
    let hasTrack: Bool
    let progress: Double
    let finish: PlinthFinish
    let accent: Color
    let renderingEnabled: Bool

    @State private var spin = SpinModel()
    @State private var animating = false

    // Geometri (dalam satuan `size`)
    private var width: CGFloat { size * 1.38 }
    private var height: CGFloat { size * 1.06 }
    private var platterCenter: CGPoint { CGPoint(x: size * 0.56, y: size * 0.53) }
    private var pivot: CGPoint { CGPoint(x: size * 1.18, y: size * 0.2) }
    private var armLength: CGFloat { size * 0.74 }
    private var recordDiameter: CGFloat { size * 0.9 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            plinth
                .frame(width: width, height: height)
                .position(x: width / 2, y: height / 2)

            platter
                .position(platterCenter)

            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !(animating && renderingEnabled))) { context in
                let angle = spin.advance(to: context.date, playing: isPlaying && hasTrack)
                RecordView(diameter: recordDiameter, artwork: artwork, accent: accent)
                    .equatable()
                    .rotationEffect(.degrees(angle))
            }
            .frame(width: recordDiameter, height: recordDiameter)
            .position(platterCenter)

            // Pantulan cahaya tetap (tidak ikut berputar) supaya terlihat fotorealistis.
            RecordSheen(diameter: recordDiameter)
                .position(platterCenter)
                .allowsHitTesting(false)

            controls

            armBase
                .position(pivot)

            armRest
                .position(stylusPoint(angle: 0, lengthFactor: 0.58))

            TonearmView(size: size, armLength: armLength)
                .frame(width: size * 0.12, height: armLength + size * 0.14)
                .rotationEffect(.degrees(armAngle), anchor: UnitPoint(x: 0.5, y: (size * 0.14) / (armLength + size * 0.14)))
                .position(x: pivot.x, y: pivot.y + (armLength + size * 0.14) / 2 - size * 0.14)
                .shadow(color: .black.opacity(0.45), radius: isPlaying ? size * 0.01 : size * 0.03, x: size * 0.01, y: isPlaying ? size * 0.01 : size * 0.035)
                .animation(.easeInOut(duration: 1.2), value: armAngle)
                .animation(.easeInOut(duration: 0.6), value: isPlaying)
        }
        .frame(width: width, height: height)
        .onAppear { animating = isPlaying }
        .onChange(of: isPlaying) { _, playing in
            if playing {
                animating = true
            } else {
                // Biarkan piringan melambat dulu sebelum timeline dihentikan (hemat CPU).
                DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                    if spin.speed == 0 { animating = false }
                }
            }
        }
    }

    // MARK: Tonearm geometry

    /// Titik ujung jarum untuk sudut lengan tertentu (0° = lurus ke bawah, positif = menuju tengah piringan).
    private func stylusPoint(angle: Double, lengthFactor: CGFloat = 1) -> CGPoint {
        let r = angle * .pi / 180
        let l = armLength * lengthFactor
        return CGPoint(x: pivot.x - l * CGFloat(sin(r)), y: pivot.y + l * CGFloat(cos(r)))
    }

    /// Cari sudut lengan sehingga jarum berada pada jari-jari `radius` dari pusat piringan.
    private func angleFor(radius: CGFloat) -> Double {
        var lo = 0.0, hi = 60.0
        for _ in 0..<30 {
            let mid = (lo + hi) / 2
            let p = stylusPoint(angle: mid)
            let d = hypot(p.x - platterCenter.x, p.y - platterCenter.y)
            if d > radius { lo = mid } else { hi = mid }
        }
        return (lo + hi) / 2
    }

    /// Lengan bergerak dari alur terluar ke dalam sesuai progress lagu.
    private var armAngle: Double {
        guard hasTrack else { return 0 }
        let outer = angleFor(radius: recordDiameter / 2 * 0.965)
        let inner = angleFor(radius: recordDiameter / 2 * 0.42)
        return outer + (inner - outer) * min(1, max(0, progress))
    }

    // MARK: Parts

    private var plinth: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.035, style: .continuous)
                .fill(LinearGradient(colors: finish.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            if finish.hasGrain {
                WoodGrain(seed: 11, lineAlpha: 0.12, vertical: false)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.035, style: .continuous))
            }
            // Bevel / highlight tepi
            RoundedRectangle(cornerRadius: size * 0.035, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.4)], startPoint: .top, endPoint: .bottom),
                    lineWidth: max(1, size * 0.006)
                )
            // Panel logam di bawah lengan
            RoundedRectangle(cornerRadius: size * 0.02, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x3A3A3E), Color(hex: 0x1A1A1D)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.26, height: size * 0.86)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.02, style: .continuous)
                        .strokeBorder(.white.opacity(0.08), lineWidth: 1)
                )
                .position(x: size * 1.18, y: size * 0.5)
                .opacity(finish == .silver ? 0.25 : 0.55)
        }
        .shadow(color: .black.opacity(0.5), radius: size * 0.05, x: 0, y: size * 0.03)
    }

    private var platter: some View {
        let d = size * 0.95
        return ZStack {
            Circle()
                .fill(AngularGradient(
                    colors: [Color(hex: 0x9A9AA0), Color(hex: 0xE6E6EA), Color(hex: 0x7A7A80), Color(hex: 0xD0D0D4), Color(hex: 0x9A9AA0)],
                    center: .center
                ))
            // Titik strobo di tepi platter
            Canvas { ctx, sz in
                let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                let r = sz.width / 2 * 0.985
                let dots = 90
                for i in 0..<dots {
                    let a = Double(i) / Double(dots) * 2 * .pi
                    let p = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
                    let s = sz.width * 0.006
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s)), with: .color(.black.opacity(0.35)))
                }
            }
        }
        .frame(width: d, height: d)
        .shadow(color: .black.opacity(0.55), radius: size * 0.02, y: size * 0.01)
    }

    private var controls: some View {
        ZStack {
            // Tombol start/stop
            RoundedRectangle(cornerRadius: size * 0.012)
                .fill(LinearGradient(colors: [Color(hex: 0xE0E0E4), Color(hex: 0x8A8A90)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.1, height: size * 0.05)
                .position(x: size * 0.13, y: size * 0.99)
            // Lampu indikator
            Circle()
                .fill(isPlaying ? accent : Color(hex: 0x3A1010))
                .frame(width: size * 0.018, height: size * 0.018)
                .shadow(color: isPlaying ? accent.opacity(0.9) : .clear, radius: size * 0.015)
                .position(x: size * 0.23, y: size * 0.99)
            // Pitch slider
            RoundedRectangle(cornerRadius: size * 0.004)
                .fill(Color.black.opacity(0.55))
                .frame(width: size * 0.016, height: size * 0.22)
                .position(x: size * 1.3, y: size * 0.82)
            RoundedRectangle(cornerRadius: size * 0.006)
                .fill(LinearGradient(colors: [Color(hex: 0xEDEDF0), Color(hex: 0x9A9AA0)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.05, height: size * 0.026)
                .position(x: size * 1.3, y: size * 0.82)
            // Knob 33/45
            ForEach(0..<2, id: \.self) { i in
                Circle()
                    .fill(RadialGradient(colors: [Color(hex: 0xF4F4F6), Color(hex: 0x8C8C92)], center: .topLeading, startRadius: 0, endRadius: size * 0.04))
                    .frame(width: size * 0.045, height: size * 0.045)
                    .overlay(Circle().strokeBorder(.black.opacity(0.3), lineWidth: 0.5))
                    .position(x: size * (0.08 + Double(i) * 0.07), y: size * 0.07)
            }
        }
        .frame(width: width, height: height)
    }

    private var armBase: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xF2F2F4), Color(hex: 0x6E6E74)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.08))
                .frame(width: size * 0.13, height: size * 0.13)
            Circle()
                .fill(Color(hex: 0x1C1C1F))
                .frame(width: size * 0.07, height: size * 0.07)
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xDADADF), Color(hex: 0x55555A)], center: .topLeading, startRadius: 0, endRadius: size * 0.04))
                .frame(width: size * 0.045, height: size * 0.045)
        }
        .shadow(color: .black.opacity(0.5), radius: size * 0.015, y: size * 0.008)
    }

    private var armRest: some View {
        ZStack {
            Circle()
                .fill(Color(hex: 0x2A2A2E))
                .frame(width: size * 0.04, height: size * 0.04)
            RoundedRectangle(cornerRadius: size * 0.004)
                .fill(Color(hex: 0xBFBFC4))
                .frame(width: size * 0.03, height: size * 0.012)
        }
        .shadow(color: .black.opacity(0.4), radius: size * 0.006, y: size * 0.004)
    }
}

// MARK: - Tonearm

/// Lengan digambar vertikal (pivot di atas). Rotasi dilakukan oleh parent.
struct TonearmView: View {
    let size: CGFloat
    let armLength: CGFloat

    var body: some View {
        let cw = size * 0.14 // panjang bagian counterweight di atas pivot
        let w = size * 0.12
        let tube = size * 0.016
        let headLength = size * 0.09
        ZStack(alignment: .top) {
            // Counterweight
            RoundedRectangle(cornerRadius: size * 0.012, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x4A4A50), Color(hex: 0x15151A), Color(hex: 0x4A4A50)], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.075, height: cw * 0.7)
                .offset(y: 0)
            // Tabung lengan
            Capsule()
                .fill(LinearGradient(colors: [Color(hex: 0x8E8E94), Color(hex: 0xFAFAFC), Color(hex: 0x7A7A80)], startPoint: .leading, endPoint: .trailing))
                .frame(width: tube, height: armLength + cw * 0.4 - headLength * 0.6)
                .offset(y: cw * 0.6)
            // Headshell (sedikit menyerong seperti headshell sungguhan)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: size * 0.008, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x2B2B30), Color(hex: 0x0E0E11)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: size * 0.048, height: headLength)
                RoundedRectangle(cornerRadius: size * 0.003)
                    .fill(Color(hex: 0xC9A15A))
                    .frame(width: size * 0.024, height: size * 0.028)
                    .offset(y: -size * 0.008)
                // Finger lift
                Capsule()
                    .fill(Color(hex: 0xBDBDC2))
                    .frame(width: size * 0.008, height: size * 0.04)
                    .offset(x: size * 0.03, y: -headLength * 0.55)
            }
            .rotationEffect(.degrees(-14), anchor: .top)
            .offset(y: cw + armLength - headLength)
        }
        .frame(width: w, height: armLength + cw, alignment: .top)
    }
}

// MARK: - Record

struct RecordView: View, Equatable {
    let diameter: CGFloat
    let artwork: NSImage?
    let accent: Color

    static func == (lhs: RecordView, rhs: RecordView) -> Bool {
        lhs.diameter == rhs.diameter && lhs.artwork === rhs.artwork && lhs.accent == rhs.accent
    }

    var body: some View {
        let labelD = diameter * 0.36
        ZStack {
            Circle().fill(Color(hex: 0x0B0B0C))
            Canvas { ctx, sz in
                let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                let rMax = sz.width / 2
                var rng = SeededRandom(seed: 42)
                // Alur-alur piringan
                var r = rMax * 0.985
                while r > rMax * 0.39 {
                    let alpha = Double.random(in: 0.03...0.11, using: &rng)
                    let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
                    ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(alpha)), lineWidth: 0.6)
                    r -= max(0.9, rMax * 0.006)
                }
                // Jeda antar lagu (band yang lebih mengkilap)
                for gap in [0.86, 0.74, 0.63, 0.52] {
                    let gr = rMax * gap
                    let rect = CGRect(x: c.x - gr, y: c.y - gr, width: gr * 2, height: gr * 2)
                    ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.07)), lineWidth: rMax * 0.012)
                    ctx.stroke(Path(ellipseIn: rect), with: .color(.black.opacity(0.6)), lineWidth: rMax * 0.004)
                }
                // Tepi luar
                let edge = CGRect(x: c.x - rMax, y: c.y - rMax, width: rMax * 2, height: rMax * 2).insetBy(dx: 1, dy: 1)
                ctx.stroke(Path(ellipseIn: edge), with: .color(.white.opacity(0.12)), lineWidth: 1.2)
            }
            // Label tengah = cover album
            Group {
                if let artwork {
                    Image(nsImage: artwork)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                } else {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [accent, accent.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                        VStack(spacing: labelD * 0.03) {
                            Text("VINYL")
                                .font(.system(size: labelD * 0.13, weight: .heavy, design: .serif))
                                .tracking(labelD * 0.02)
                            Text("33⅓ RPM")
                                .font(.system(size: labelD * 0.07, weight: .medium, design: .monospaced))
                        }
                        .foregroundStyle(.black.opacity(0.65))
                        .offset(y: -labelD * 0.2)
                    }
                }
            }
            .frame(width: labelD, height: labelD)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: max(1, labelD * 0.012)))
            // Lubang spindle
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xF0F0F2), Color(hex: 0x6A6A70)], center: .topLeading, startRadius: 0, endRadius: diameter * 0.02))
                .frame(width: diameter * 0.028, height: diameter * 0.028)
                .shadow(color: .black.opacity(0.6), radius: 1)
        }
        .frame(width: diameter, height: diameter)
        .drawingGroup()
    }
}

/// Kilau cahaya statis di atas piringan.
struct RecordSheen: View {
    let diameter: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(AngularGradient(
                    gradient: Gradient(stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .white.opacity(0.16), location: 0.08),
                        .init(color: .clear, location: 0.2),
                        .init(color: .clear, location: 0.5),
                        .init(color: .white.opacity(0.12), location: 0.58),
                        .init(color: .clear, location: 0.7),
                        .init(color: .clear, location: 1.0),
                    ]),
                    center: .center,
                    angle: .degrees(-30)
                ))
            // Kilau tidak menutupi label
            Circle()
                .fill(Color.black)
                .frame(width: diameter * 0.37, height: diameter * 0.37)
                .blendMode(.destinationOut)
        }
        .compositingGroup()
        .frame(width: diameter, height: diameter)
        .blendMode(.screen)
    }
}

// MARK: - Wood grain

struct WoodGrain: View {
    var seed: UInt64 = 7
    var lineAlpha: Double = 0.1
    var vertical: Bool = false

    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRandom(seed: seed)
            let length = vertical ? size.height : size.width
            let span = vertical ? size.width : size.height
            let lines = max(8, Int(span / 2.5))
            for _ in 0..<lines {
                let base = CGFloat.random(in: 0...span, using: &rng)
                let amp = CGFloat.random(in: 0.5...3.5, using: &rng)
                let freq = CGFloat.random(in: 0.002...0.012, using: &rng)
                let phase = CGFloat.random(in: 0...(2 * .pi), using: &rng)
                var path = Path()
                var t: CGFloat = 0
                while t <= length {
                    let o = base + sin(t * freq + phase) * amp
                    let p = vertical ? CGPoint(x: o, y: t) : CGPoint(x: t, y: o)
                    if t == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    t += 10
                }
                let dark = Bool.random(using: &rng)
                ctx.stroke(
                    path,
                    with: .color((dark ? Color.black : Color.white).opacity(Double.random(in: 0.3...1, using: &rng) * lineAlpha)),
                    lineWidth: CGFloat.random(in: 0.5...1.8, using: &rng)
                )
            }
        }
        .allowsHitTesting(false)
    }
}
