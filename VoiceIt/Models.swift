import Foundation
import SwiftUI
import UIKit

struct VoiceRecording: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var audioFilename: String
    var recordedAt: Date
    var duration: TimeInterval
}

struct VoiceTile: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var title: String
    var colorHex: String
    var audioFilename: String
    var audioRecordingID: UUID
    var audioRecordedAt: Date
    var audioDuration: TimeInterval
    var previousRecordings: [VoiceRecording]
    var isHidden: Bool
    var order: Int
    var createdAt: Date
    var modifiedAt: Date

    init(
        id: UUID,
        title: String,
        colorHex: String,
        audioFilename: String,
        audioRecordingID: UUID = UUID(),
        audioRecordedAt: Date = .distantPast,
        audioDuration: TimeInterval = 0,
        previousRecordings: [VoiceRecording] = [],
        isHidden: Bool = false,
        order: Int,
        createdAt: Date,
        modifiedAt: Date
    ) {
        self.id = id
        self.title = title
        self.colorHex = colorHex
        self.audioFilename = audioFilename
        self.audioRecordingID = audioRecordingID
        self.audioRecordedAt = audioRecordedAt
        self.audioDuration = audioDuration
        self.previousRecordings = previousRecordings
        self.isHidden = isHidden
        self.order = order
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, colorHex, audioFilename, audioRecordingID, audioRecordedAt, audioDuration
        case previousRecordings, isHidden, order, createdAt, modifiedAt
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        colorHex = try values.decode(String.self, forKey: .colorHex)
        audioFilename = try values.decode(String.self, forKey: .audioFilename)
        audioRecordingID = try values.decodeIfPresent(UUID.self, forKey: .audioRecordingID) ?? UUID()
        audioRecordedAt = try values.decodeIfPresent(Date.self, forKey: .audioRecordedAt) ?? .distantPast
        audioDuration = try values.decodeIfPresent(TimeInterval.self, forKey: .audioDuration) ?? 0
        previousRecordings = try values.decodeIfPresent([VoiceRecording].self, forKey: .previousRecordings) ?? []
        isHidden = try values.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false
        order = try values.decode(Int.self, forKey: .order)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        modifiedAt = try values.decode(Date.self, forKey: .modifiedAt)
    }
}

struct TileRecordingDraft: Identifiable, Equatable {
    let id: UUID
    var originalAudioFilename: String?
    var audioURL: URL
    var recordedAt: Date
    var duration: TimeInterval
    var trimStart: TimeInterval
    var trimEnd: TimeInterval
}

struct TileEditorDraft: Identifiable, Equatable {
    let id = UUID()
    var tileID: UUID?
    var originalAudioFilename: String?
    var title: String
    var colorHex: String
    var audioURL: URL?
    var audioRecordingID: UUID = UUID()
    var audioRecordedAt: Date = Date()
    var duration: TimeInterval
    var trimStart: TimeInterval
    var trimEnd: TimeInterval
    var previousRecordings: [TileRecordingDraft] = []
    var isHidden: Bool = false

    var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            audioURL != nil && duration > 0 && trimEnd - trimStart >= 0.25
    }

    mutating func archiveCurrentRecording() {
        guard let audioURL else { return }
        previousRecordings.append(TileRecordingDraft(
            id: audioRecordingID,
            originalAudioFilename: originalAudioFilename,
            audioURL: audioURL,
            recordedAt: audioRecordedAt,
            duration: duration,
            trimStart: trimStart,
            trimEnd: trimEnd
        ))
    }

    @discardableResult
    mutating func usePreviousRecording(id: UUID) -> Bool {
        guard let selectedIndex = previousRecordings.firstIndex(where: { $0.id == id }),
              let currentURL = audioURL else { return false }
        let selected = previousRecordings.remove(at: selectedIndex)
        previousRecordings.append(TileRecordingDraft(
            id: audioRecordingID,
            originalAudioFilename: originalAudioFilename,
            audioURL: currentURL,
            recordedAt: audioRecordedAt,
            duration: duration,
            trimStart: trimStart,
            trimEnd: trimEnd
        ))
        audioRecordingID = selected.id
        originalAudioFilename = selected.originalAudioFilename
        audioURL = selected.audioURL
        audioRecordedAt = selected.recordedAt
        duration = selected.duration
        trimStart = selected.trimStart
        trimEnd = selected.trimEnd
        return true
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
