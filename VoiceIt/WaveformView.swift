import SwiftUI

struct WaveformView: View {
    let samples: [Float]
    let tint: Color
    var trimStart: TimeInterval = 0
    var trimEnd: TimeInterval = 0
    var duration: TimeInterval = 0
    var playbackProgress: Double?
    var showsTrimHandles = false
    var onTrimChanged: ((TimeInterval, TimeInterval) -> Void)?

    @State private var leftDragOrigin: TimeInterval?
    @State private var rightDragOrigin: TimeInterval?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08))
                Canvas { context, size in
                    if samples.isEmpty {
                        var line = Path()
                        line.move(to: CGPoint(x: 12, y: size.height / 2))
                        line.addLine(to: CGPoint(x: size.width - 12, y: size.height / 2))
                        context.stroke(line, with: .color(tint.opacity(0.55)), lineWidth: 2)
                        return
                    }
                    let step = size.width / CGFloat(samples.count)
                    let barWidth = max(1, step * 0.55)
                    for (index, sample) in samples.enumerated() {
                        let height = max(2, CGFloat(sample) * (size.height - 22))
                        let rect = CGRect(
                            x: CGFloat(index) * step + (step - barWidth) / 2,
                            y: (size.height - height) / 2,
                            width: barWidth,
                            height: height
                        )
                        context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2), with: .color(tint.opacity(0.9)))
                    }
                }
                if showsTrimHandles, duration > 0 { trimOverlay(width: proxy.size.width) }
                if let playbackProgress {
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: 3)
                        .offset(x: playheadOffset(width: proxy.size.width, progress: playbackProgress))
                        .animation(.linear(duration: 1 / 30), value: playbackProgress)
                }
            }
        }
        .frame(height: 118)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(showsTrimHandles ? "Recording waveform with trim controls" : "Recording waveform")
    }

    @ViewBuilder
    private func trimOverlay(width: CGFloat) -> some View {
        let leftX = width * trimStart / duration
        let rightX = width * trimEnd / duration
        Color.black.opacity(0.24).frame(width: max(0, leftX))
        Color.black.opacity(0.24)
            .frame(width: max(0, width - rightX))
            .offset(x: rightX)

        trimHandle(symbol: "chevron.right")
            .offset(x: max(0, leftX - 13))
            .highPriorityGesture(handleDrag(isLeft: true, width: width))

        trimHandle(symbol: "chevron.left")
            .offset(x: max(0, rightX - 13))
            .highPriorityGesture(handleDrag(isLeft: false, width: width))
    }

    private func handleDrag(isLeft: Bool, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if isLeft {
                    if leftDragOrigin == nil { leftDragOrigin = trimStart }
                    let proposed = (leftDragOrigin ?? trimStart) + Double(value.translation.width / width) * duration
                    onTrimChanged?(max(0, min(proposed, trimEnd - 0.25)), trimEnd)
                } else {
                    if rightDragOrigin == nil { rightDragOrigin = trimEnd }
                    let proposed = (rightDragOrigin ?? trimEnd) + Double(value.translation.width / width) * duration
                    onTrimChanged?(trimStart, min(duration, max(proposed, trimStart + 0.25)))
                }
            }
            .onEnded { _ in
                leftDragOrigin = nil
                rightDragOrigin = nil
            }
    }

    private func trimHandle(symbol: String) -> some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(.white)
            .frame(width: 28)
            .overlay { Image(systemName: symbol).font(.caption.bold()).foregroundStyle(Color.blue) }
            .shadow(color: .black.opacity(0.22), radius: 3)
            .contentShape(Rectangle())
            .accessibilityLabel(symbol == "chevron.right" ? "Trim start" : "Trim end")
    }

    private func playheadOffset(width: CGFloat, progress: Double) -> CGFloat {
        if showsTrimHandles, duration > 0 {
            let startX = width * trimStart / duration
            let selectedWidth = width * (trimEnd - trimStart) / duration
            return startX + selectedWidth * progress
        }
        return width * progress
    }
}
