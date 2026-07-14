import Foundation
import SwiftUI
import UIKit

struct VoiceTile: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var title: String
    var colorHex: String
    var audioFilename: String
    var order: Int
    var createdAt: Date
    var modifiedAt: Date
}

struct TileEditorDraft: Identifiable, Equatable {
    let id = UUID()
    var tileID: UUID?
    var originalAudioFilename: String?
    var title: String
    var colorHex: String
    var audioURL: URL?
    var duration: TimeInterval
    var trimStart: TimeInterval
    var trimEnd: TimeInterval

    var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            audioURL != nil && duration > 0 && trimEnd - trimStart >= 0.25
    }
}

enum VoiceItPalette {
    static let colors = [
        "#E85D75", "#F28C28", "#E6B422", "#43AA8B",
        "#2D9CDB", "#577590", "#7B61FF", "#B65FCF"
    ]

    static func random() -> String { colors.randomElement() ?? "#2D9CDB" }
}

extension Color {
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }

    func voiceItHex() -> String {
        guard let components = UIColor(self).cgColor.components else { return "#2D9CDB" }
        let red: CGFloat
        let green: CGFloat
        let blue: CGFloat
        if components.count >= 3 {
            red = components[0]
            green = components[1]
            blue = components[2]
        } else {
            red = components[0]
            green = components[0]
            blue = components[0]
        }
        return String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
    }
}

enum TileContrast {
    static func foreground(for hex: String) -> Color {
        contrastChoice(for: hex) == .white ? .white : .black
    }

    enum Choice { case black, white }

    static func contrastChoice(for hex: String) -> Choice {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0
        let channels = [Double((value >> 16) & 0xFF), Double((value >> 8) & 0xFF), Double(value & 0xFF)].map { $0 / 255 }
        let linear = channels.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        let whiteContrast = 1.05 / (luminance + 0.05)
        let blackContrast = (luminance + 0.05) / 0.05
        return whiteContrast > blackContrast ? .white : .black
    }
}

enum TitleRules {
    static let maximumCharacters = 27

    static func limited(_ value: String) -> String {
        String(value.prefix(maximumCharacters))
    }
}

enum SharedAudioFilename {
    static func make(from title: String) -> String {
        let invalidCharacters = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let pieces = title.components(separatedBy: invalidCharacters)
        let safeTitle = pieces
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return (safeTitle.isEmpty ? "Voice Tile" : safeTitle) + ".m4a"
    }
}
