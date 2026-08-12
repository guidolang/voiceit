import SwiftUI
import UIKit

struct CollapsibleSpectrumColorPicker: View {
    @Binding var colorHex: String
    @State private var hexText: String
    @State private var isPickerPresented = false

    init(colorHex: Binding<String>) {
        _colorHex = colorHex
        _hexText = State(initialValue: Self.normalizedHex(colorHex.wrappedValue))
    }

    var body: some View {
        HStack(spacing: 8) {
            TextField("#RRGGBB", text: $hexText)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
                .onChange(of: hexText) { _, value in updateFromHexInput(value) }
                .accessibilityIdentifier("hex-color")

            Button {
                isPickerPresented = true
            } label: {
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color(hex: colorHex))
                    .frame(width: 38, height: 38)
                    .overlay { RoundedRectangle(cornerRadius: 7).stroke(.black.opacity(0.2)) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Choose background color")
            .accessibilityIdentifier("color-swatch")
            .popover(isPresented: $isPickerPresented, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
                SpectrumColorPicker(colorHex: $colorHex)
                    .frame(width: 300, height: 190)
                    .padding()
                    .accessibilityIdentifier("color-spectrum-popover")
                    .presentationCompactAdaptation(.popover)
            }
        }
        .onChange(of: colorHex) { _, value in
            let normalized = Self.normalizedHex(value)
            if hexText != normalized { hexText = normalized }
        }
    }

    private func updateFromHexInput(_ value: String) {
        var filtered = value.uppercased().filter { $0.isHexDigit || $0 == "#" }
        filtered.removeAll { $0 == "#" }
        filtered = String(filtered.prefix(6))
        let formatted = "#" + filtered
        if hexText != formatted { hexText = formatted }
        if filtered.count == 6 { colorHex = formatted }
    }

    private static func normalizedHex(_ value: String) -> String {
        let digits = value.uppercased().filter(\.isHexDigit)
        return "#" + String(digits.prefix(6))
    }
}

struct SpectrumColorPicker: View {
    @Binding var colorHex: String

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Canvas { context, size in
                    let columns = 72
                    let rows = 48
                    let cellWidth = size.width / CGFloat(columns)
                    let cellHeight = size.height / CGFloat(rows)
                    for row in 0..<rows {
                        for column in 0..<columns {
                            let point = CGPoint(
                                x: (CGFloat(column) + 0.5) / CGFloat(columns),
                                y: (CGFloat(row) + 0.5) / CGFloat(rows)
                            )
                            let hsb = hsb(at: point)
                            let rect = CGRect(
                                x: CGFloat(column) * cellWidth,
                                y: CGFloat(row) * cellHeight,
                                width: cellWidth + 1,
                                height: cellHeight + 1
                            )
                            context.fill(
                                Path(rect),
                                with: .color(Color(hue: hsb.hue, saturation: hsb.saturation, brightness: hsb.brightness))
                            )
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Circle()
                    .strokeBorder(.white, lineWidth: 3)
                    .background(Circle().stroke(.black.opacity(0.55), lineWidth: 5))
                    .frame(width: 22, height: 22)
                    .position(cursorPosition(in: proxy.size))
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in select(at: value.location, size: proxy.size) }
            )
            .accessibilityLabel("Color spectrum")
        }
    }

    private func select(at location: CGPoint, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let point = CGPoint(
            x: min(1, max(0, location.x / size.width)),
            y: min(1, max(0, location.y / size.height))
        )
        let value = hsb(at: point)
        let color = UIColor(hue: value.hue, saturation: value.saturation, brightness: value.brightness, alpha: 1)
        colorHex = Self.hex(from: color)
    }

    private func hsb(at point: CGPoint) -> (hue: CGFloat, saturation: CGFloat, brightness: CGFloat) {
        if point.y <= 0.5 {
            return (point.x, point.y * 2, 1)
        }
        return (point.x, 1, max(0, 2 - point.y * 2))
    }

    private func cursorPosition(in size: CGSize) -> CGPoint {
        let color = UIColor(Color(hex: colorHex))
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let y = saturation < 0.995 ? saturation / 2 : 1 - brightness / 2
        return CGPoint(x: hue * size.width, y: y * size.height)
    }

    private static func hex(from color: UIColor) -> String {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
    }
}
