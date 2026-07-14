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

    var body: some View {
        ZStack {
            if let playbackProgress {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white)
                TileTitleView(title: tile.title, color: .black)
                ZStack {
                    savedColor
                    TileTitleView(title: tile.title, color: savedForeground)
                }
                .mask(ClockWedge(progress: playbackProgress))
            } else {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(savedColor)
                TileTitleView(title: tile.title, color: savedForeground)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(savedColor, lineWidth: 3)
        }
        .aspectRatio(1, contentMode: .fit)
        .modifier(JiggleModifier(active: isJiggling, direction: jiggleDirection))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.title)
        .accessibilityIdentifier("voice-tile-\(tile.id.uuidString)")
        .accessibilityHint(isJiggling ? "Tap to edit. Drag to rearrange." : "Tap to play. Long press to rearrange tiles.")
    }
}

struct AddTileView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(VoiceItSurface.background(for: colorScheme))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(tileOutline, lineWidth: 2)
            }
            .overlay {
                Image(systemName: "plus")
                    .font(.system(size: 38, weight: .medium))
                    .foregroundStyle(plusColor)
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityLabel("Add voice tile")
            .accessibilityIdentifier("add-tile")
            .accessibilityHint("Tap to create a tile. Long press to rearrange saved tiles.")
    }

    private var tileOutline: Color {
        colorScheme == .dark ? .white : .gray
    }

    private var plusColor: Color {
        VoiceItSurface.primaryOutline(for: colorScheme)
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
