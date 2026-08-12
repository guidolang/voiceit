import SwiftUI

struct ClockWedge: Shape {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard progress > 0 else { return Path() }
        if progress >= 0.999 { return Path(roundedRect: rect, cornerRadius: 0) }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = hypot(rect.width, rect.height)
        var path = Path()
        path.move(to: center)
        path.addLine(to: CGPoint(x: center.x, y: center.y - radius))
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(-90),
            endAngle: .degrees(-90 + 360 * progress),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

struct VoiceTileView: View {
    let tile: VoiceTile
    let playbackProgress: Double?
    var isJiggling = false
    var jiggleDirection = 1.0

    private var savedColor: Color { Color(hex: tile.colorHex) }
    private var savedForeground: Color { TileContrast.foreground(for: tile.colorHex) }
    private var savedOutline: Color {
        let value = UInt64(tile.colorHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0
        let darkeningFactor = 0.62
        return Color(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255 * darkeningFactor,
            green: Double((value >> 8) & 0xFF) / 255 * darkeningFactor,
            blue: Double(value & 0xFF) / 255 * darkeningFactor,
            opacity: 1
        )
    }

    var body: some View {
        ZStack {
            if let playbackProgress {
                ButtonFace(color: .white)
                TileTitleView(title: tile.title, color: .black)
                ZStack {
                    ButtonFace(color: savedColor)
                    TileTitleView(title: tile.title, color: savedForeground)
                }
                .mask(ClockWedge(progress: playbackProgress))
            } else {
                ButtonFace(color: savedColor)
                TileTitleView(title: tile.title, color: savedForeground)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(savedOutline, lineWidth: 3)
        }
        .opacity(isJiggling && tile.isHidden ? 0.62 : 1)
        .overlay(alignment: .topTrailing) {
            if isJiggling && tile.isHidden {
                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(7)
                    .background(.black.opacity(0.68), in: Circle())
                    .padding(7)
                    .accessibilityHidden(true)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .modifier(JiggleModifier(active: isJiggling, direction: jiggleDirection))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.isHidden ? "Hidden, \(tile.title)" : tile.title)
        .accessibilityIdentifier("voice-tile-\(tile.id.uuidString)")
        .accessibilityHint(isJiggling
            ? "Tap to edit. Drag to rearrange."
            : "Tap to play. Long press to rearrange tiles.")
    }
}

struct AddTileView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.white)
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(.gray, lineWidth: 2)
                }

            Image(systemName: "plus")
                .font(.system(size: 38, weight: .medium))
                .foregroundStyle(.gray)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Add voice tile")
        .accessibilityIdentifier("add-tile")
        .accessibilityHint("Tap to create a tile. Long press to rearrange saved tiles.")
    }

}

private struct ButtonFace: View {
    let color: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(color)
    }
}

private struct JiggleModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let active: Bool
    let direction: Double

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active || reduceMotion)) { timeline in
            let seconds = timeline.date.timeIntervalSinceReferenceDate
            let angle = active && !reduceMotion ? sin(seconds * 24) * 1.7 * direction : 0
            content.rotationEffect(.degrees(angle))
        }
    }
}
