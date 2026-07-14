import SwiftUI
import UIKit

struct TileTitleView: View {
    let title: String
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let font = UIFontMetrics(forTextStyle: .title3)
                .scaledFont(for: .systemFont(ofSize: 20, weight: .semibold))
            Text(TileTitleMeasurer.displayText(title, size: proxy.size, font: font))
                .font(.system(size: font.pointSize, weight: .semibold))
                .foregroundStyle(color)
                .multilineTextAlignment(.center)
                .lineSpacing(0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .padding(10)
        .allowsHitTesting(false)
        .accessibilityLabel(title)
    }
}

enum TileTitleMeasurer {
    static func displayText(_ title: String, size: CGSize, font: UIFont) -> String {
        guard size.width > 0, size.height > 0 else { return title }
        var remaining = Array(title)
        let lineLimit = max(1, min(3, Int(size.height / font.lineHeight)))
        var lines: [String] = []

        for lineIndex in 0..<lineLimit where !remaining.isEmpty {
            let isLastLine = lineIndex == lineLimit - 1
            let entireRemainder = String(remaining).trimmingCharacters(in: .whitespaces)
            if textWidth(entireRemainder, font: font) <= size.width {
                lines.append(entireRemainder)
                remaining.removeAll()
                break
            }

            if isLastLine {
                lines.append(truncatedLine(from: remaining, width: size.width, font: font))
                remaining.removeAll()
                break
            }

            let fitCount = longestPrefix(in: remaining, width: size.width, suffix: "", font: font)
            let safeCount = max(1, fitCount)
            let candidate = Array(remaining.prefix(safeCount))
            let whitespaceIndex = candidate.lastIndex(where: { $0.isWhitespace })
            let breakCount = whitespaceIndex.map { candidate.distance(from: candidate.startIndex, to: $0) } ?? safeCount
            lines.append(String(remaining.prefix(max(1, breakCount))).trimmingCharacters(in: .whitespaces))
            remaining.removeFirst(max(1, whitespaceIndex == nil ? safeCount : breakCount + 1))
            while remaining.first?.isWhitespace == true { remaining.removeFirst() }
        }

        return lines.joined(separator: "\n")
    }

    private static func truncatedLine(from characters: [Character], width: CGFloat, font: UIFont) -> String {
        let count = longestPrefix(in: characters, width: width, suffix: "..", font: font)
        return String(characters.prefix(count)).trimmingCharacters(in: .whitespaces) + ".."
    }

    private static func longestPrefix(in characters: [Character], width: CGFloat, suffix: String, font: UIFont) -> Int {
        var low = 0
        var high = characters.count
        while low < high {
            let middle = (low + high + 1) / 2
            let candidate = String(characters.prefix(middle)) + suffix
            if textWidth(candidate, font: font) <= width { low = middle } else { high = middle - 1 }
        }
        return low
    }

    private static func textWidth(_ text: String, font: UIFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }
}
