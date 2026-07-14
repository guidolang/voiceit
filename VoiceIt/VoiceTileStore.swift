import AVFAudio
import Foundation

protocol VoiceTileStoring {
    func load() throws -> [VoiceTile]
    func audioURL(for tile: VoiceTile) -> URL
    func save(_ draft: TileEditorDraft, currentTiles: [VoiceTile]) throws -> [VoiceTile]
    func duplicate(_ tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile]
    func delete(_ tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile]
    func reorder(_ tiles: [VoiceTile]) throws -> [VoiceTile]
}

enum VoiceTileStoreError: LocalizedError {
    case missingAudio
    case invalidTrim

    var errorDescription: String? {
        switch self {
        case .missingAudio: "Record a voice sample before saving."
        case .invalidTrim: "The selected part of the recording is too short."
        }
    }
}

final class VoiceTileStore: VoiceTileStoring {
    private let fileManager: FileManager
    private let rootURL: URL
    private let recordingsURL: URL
    private let metadataURL: URL

    init(rootURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let defaultRoot = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoiceIt", isDirectory: true)
        self.rootURL = rootURL ?? defaultRoot
        recordingsURL = self.rootURL.appendingPathComponent("Recordings", isDirectory: true)
        metadataURL = self.rootURL.appendingPathComponent("tiles.json")
    }

    func load() throws -> [VoiceTile] {
        try prepareDirectories()
        let tiles: [VoiceTile]
        if fileManager.fileExists(atPath: metadataURL.path) {
            tiles = try JSONDecoder().decode([VoiceTile].self, from: Data(contentsOf: metadataURL))
        } else {
            tiles = []
        }
        let normalized = reindex(
            tiles.filter { fileManager.fileExists(atPath: audioURL(for: $0).path) }
                .sorted { $0.order < $1.order }
        )
        try reconcileAudioFiles(with: normalized)
        try cleanupDraftFiles()
        if normalized != tiles { try persist(normalized) }
        return normalized
    }

    func audioURL(for tile: VoiceTile) -> URL {
        recordingsURL.appendingPathComponent(tile.audioFilename)
    }

    func save(_ draft: TileEditorDraft, currentTiles: [VoiceTile]) throws -> [VoiceTile] {
        guard let sourceURL = draft.audioURL else { throw VoiceTileStoreError.missingAudio }
        guard draft.trimEnd - draft.trimStart >= 0.25 else { throw VoiceTileStoreError.invalidTrim }
        try prepareDirectories()

        let filename = UUID().uuidString + ".m4a"
        let stagedURL = rootURL.appendingPathComponent("staged-" + filename)
        let destinationURL = recordingsURL.appendingPathComponent(filename)
        defer { try? fileManager.removeItem(at: stagedURL) }
        try AudioTrimmer.export(sourceURL: sourceURL, destinationURL: stagedURL, start: draft.trimStart, end: draft.trimEnd)
        try fileManager.moveItem(at: stagedURL, to: destinationURL)

        var tiles = currentTiles
        let now = Date()
        let trimmedTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        var oldFilename: String?
        if let tileID = draft.tileID, let index = tiles.firstIndex(where: { $0.id == tileID }) {
            oldFilename = tiles[index].audioFilename
            tiles[index].title = TitleRules.limited(trimmedTitle)
            tiles[index].colorHex = draft.colorHex
            tiles[index].audioFilename = filename
            tiles[index].modifiedAt = now
        } else {
            tiles.append(VoiceTile(
                id: UUID(),
                title: TitleRules.limited(trimmedTitle),
                colorHex: draft.colorHex,
                audioFilename: filename,
                order: tiles.count,
                createdAt: now,
                modifiedAt: now
            ))
        }

        tiles = reindex(tiles)
        do {
            try persist(tiles)
            if let oldFilename, oldFilename != filename {
                try? fileManager.removeItem(at: recordingsURL.appendingPathComponent(oldFilename))
            }
            return tiles
        } catch {
            try? fileManager.removeItem(at: destinationURL)
            throw error
        }
    }

    func delete(_ tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile] {
        let updated = reindex(currentTiles.filter { $0.id != tile.id })
        try persist(updated)
        try? fileManager.removeItem(at: audioURL(for: tile))
        return updated
    }

    func duplicate(_ tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile] {
        try prepareDirectories()
        let filename = UUID().uuidString + ".m4a"
        let destinationURL = recordingsURL.appendingPathComponent(filename)
        try fileManager.copyItem(at: audioURL(for: tile), to: destinationURL)

        let now = Date()
        var updated = currentTiles
        updated.append(VoiceTile(
            id: UUID(),
            title: tile.title,
            colorHex: tile.colorHex,
            audioFilename: filename,
            order: updated.count,
            createdAt: now,
            modifiedAt: now
        ))
        updated = reindex(updated)
        do {
            try persist(updated)
            return updated
        } catch {
            try? fileManager.removeItem(at: destinationURL)
            throw error
        }
    }

    func reorder(_ tiles: [VoiceTile]) throws -> [VoiceTile] {
        let updated = reindex(tiles)
        try persist(updated)
        return updated
    }

    private func prepareDirectories() throws {
        try fileManager.createDirectory(at: recordingsURL, withIntermediateDirectories: true)
    }

    private func reindex(_ tiles: [VoiceTile]) -> [VoiceTile] {
        tiles.enumerated().map { offset, tile in
            var copy = tile
            copy.order = offset
            return copy
        }
    }

    private func persist(_ tiles: [VoiceTile]) throws {
        try prepareDirectories()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(tiles).write(to: metadataURL, options: .atomic)
    }

    private func reconcileAudioFiles(with tiles: [VoiceTile]) throws {
        let retained = Set(tiles.map(\.audioFilename))
        let files = try fileManager.contentsOfDirectory(at: recordingsURL, includingPropertiesForKeys: nil)
        for file in files where file.pathExtension.lowercased() == "m4a" && !retained.contains(file.lastPathComponent) {
            try? fileManager.removeItem(at: file)
        }
    }

    private func cleanupDraftFiles() throws {
        let files = try fileManager.contentsOfDirectory(at: fileManager.temporaryDirectory, includingPropertiesForKeys: nil)
        for file in files where file.lastPathComponent.hasPrefix("VoiceItDraft-") {
            try? fileManager.removeItem(at: file)
        }
        let rootFiles = try fileManager.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: nil)
        for file in rootFiles where file.lastPathComponent.hasPrefix("staged-") {
            try? fileManager.removeItem(at: file)
        }
    }
}

enum AudioTrimmer {
    static func export(sourceURL: URL, destinationURL: URL, start: TimeInterval, end: TimeInterval) throws {
        let source = try AVAudioFile(forReading: sourceURL)
        let sampleRate = source.processingFormat.sampleRate
        let startFrame = AVAudioFramePosition(max(0, start) * sampleRate)
        let endFrame = min(source.length, AVAudioFramePosition(max(start, end) * sampleRate))
        guard endFrame > startFrame else { throw VoiceTileStoreError.invalidTrim }

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 128_000
        ]
        let output = try AVAudioFile(forWriting: destinationURL, settings: settings)
        source.framePosition = startFrame
        var remaining = endFrame - startFrame
        while remaining > 0 {
            let count = AVAudioFrameCount(min(remaining, 16_384))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: source.processingFormat, frameCapacity: count) else { break }
            try source.read(into: buffer, frameCount: count)
            if buffer.frameLength == 0 { break }
            try output.write(from: buffer)
            remaining -= AVAudioFramePosition(buffer.frameLength)
        }
    }
}
