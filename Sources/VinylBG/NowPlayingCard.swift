import SwiftUI
import AppKit

enum CardStyle {
    case warm      // Listening Room
    case neon      // After Hours
    case minimal   // Turntable
}

/// Info now playing: artwork, judul, artis, album, dan progress bar live.
struct NowPlayingCard: View {
    @ObservedObject var center: NowPlayingCenter
    let style: CardStyle
    let width: CGFloat
    let alignment: HorizontalAlignment

    private var accent: Color { Color(nsColor: center.accentColor) }
    private var unit: CGFloat { width / 320 }

    var body: some View {
        VStack(alignment: alignment, spacing: 10 * unit) {
            header
            if style != .minimal {
                HStack(alignment: .center, spacing: 14 * unit) {
                    thumbnail
                    titles
                }
            } else {
                titles
            }
            progress
        }
        .padding(style == .minimal ? 0 : 18 * unit)
        .frame(width: width, alignment: Alignment(horizontal: alignment, vertical: .center))
        .background(background)
        .animation(.easeInOut(duration: 0.4), value: center.track)
    }

    private var header: some View {
        HStack(spacing: 6 * unit) {
            Circle()
                .fill(center.isPlaying ? accent : Color.white.opacity(0.35))
                .frame(width: 6 * unit, height: 6 * unit)
                .shadow(color: center.isPlaying ? accent : .clear, radius: 4 * unit)
            Text(headerText)
                .font(.system(size: 10.5 * unit, weight: .semibold, design: .rounded))
                .tracking(1.6 * unit)
                .foregroundStyle(.white.opacity(0.6))
        }
    }

    private var headerText: String {
        guard let player = center.activePlayer, center.hasTrack else { return "NOTHING PLAYING" }
        let status = center.isPlaying ? "NOW PLAYING" : "PAUSED"
        return "\(status) · \(player.displayName.uppercased())"
    }

    private var thumbnail: some View {
        Group {
            if let artwork = center.artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(colors: [accent.opacity(0.6), .black.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note")
                        .font(.system(size: 24 * unit, weight: .light))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .frame(width: 64 * unit, height: 64 * unit)
        .clipShape(RoundedRectangle(cornerRadius: 8 * unit, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 8 * unit, y: 4 * unit)
    }

    private var titles: some View {
        let big = style == .minimal
        return VStack(alignment: alignment, spacing: 3 * unit) {
            Text(center.track?.title ?? "Play something")
                .font(.system(size: (big ? 30 : 17) * unit, weight: .bold, design: style == .warm ? .serif : .default))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(textAlignment)
            Text(center.track?.artist ?? "Open Apple Music or Spotify")
                .font(.system(size: (big ? 18 : 13.5) * unit, weight: .medium))
                .foregroundStyle(.white.opacity(0.78))
                .lineLimit(1)
            if let album = center.track?.album, !album.isEmpty {
                Text(album)
                    .font(.system(size: (big ? 14 : 11.5) * unit, weight: .regular))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
        }
        .shadow(color: .black.opacity(style == .minimal ? 0.6 : 0), radius: 8 * unit, y: 2 * unit)
    }

    private var textAlignment: TextAlignment {
        switch alignment {
        case .trailing: return .trailing
        case .center: return .center
        default: return .leading
        }
    }

    private var progress: some View {
        TimelineView(.periodic(from: .now, by: center.isPlaying ? 0.5 : 30)) { context in
            let duration = center.track?.duration ?? 0
            let elapsed = center.position(at: context.date)
            let fraction = duration > 0 ? min(1, elapsed / duration) : 0
            VStack(spacing: 5 * unit) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.16))
                        Capsule()
                            .fill(barFill)
                            .frame(width: max(0, geo.size.width * fraction))
                            .shadow(color: style == .neon ? accent.opacity(0.8) : .clear, radius: 6 * unit)
                            .animation(.linear(duration: 0.5), value: fraction)
                    }
                }
                .frame(height: 4 * unit)
                HStack {
                    Text(format(elapsed))
                    Spacer()
                    Text(duration > 0 ? "-" + format(max(0, duration - elapsed)) : "--:--")
                }
                .font(.system(size: 10.5 * unit, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
            }
        }
    }

    private var barFill: AnyShapeStyle {
        switch style {
        case .warm: return AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xF3C98B), Color(hex: 0xE59A4C)], startPoint: .leading, endPoint: .trailing))
        case .neon: return AnyShapeStyle(LinearGradient(colors: [accent.opacity(0.7), accent], startPoint: .leading, endPoint: .trailing))
        case .minimal: return AnyShapeStyle(Color.white.opacity(0.9))
        }
    }

    @ViewBuilder
    private var background: some View {
        switch style {
        case .warm:
            RoundedRectangle(cornerRadius: 16 * unit, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x2A1A10, opacity: 0.72), Color(hex: 0x140C07, opacity: 0.78)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 16 * unit, style: .continuous).strokeBorder(Color(hex: 0xF3C98B, opacity: 0.18), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 20 * unit, y: 10 * unit)
        case .neon:
            RoundedRectangle(cornerRadius: 16 * unit, style: .continuous)
                .fill(Color(hex: 0x07070F, opacity: 0.62))
                .overlay(
                    RoundedRectangle(cornerRadius: 16 * unit, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [accent.opacity(0.7), accent.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                )
                .shadow(color: accent.opacity(0.25), radius: 24 * unit)
        case .minimal:
            Color.clear
        }
    }

    private func format(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let s = Int(seconds.rounded(.down))
        if s >= 3600 {
            return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        }
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
