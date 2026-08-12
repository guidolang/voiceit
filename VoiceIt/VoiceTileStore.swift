import AVFAudio
import Foundation

protocol VoiceTileStoring {
    func load() throws -> [VoiceTile]
    func audioURL(for tile: VoiceTile) -> URL
    func audioURL(for recording: VoiceRecording) -> URL
    func save(_ draft: TileEditorDraft, currentTiles: [VoiceTile]) throws -> [VoiceTile]
    func duplicate(_ tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile]
    func delete(_ tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile]
    func setHidden(_ isHidden: Bool, for tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile]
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
        let normalized = reindex(tiles.compactMap(normalize).sorted { $0.order < $1.order })
        try reconcileAudioFiles(with: normalized)
        try cleanupDraftFiles()
        if normalized != tiles { try persist(normalized) }
        return normalized
    }

    func audioURL(for tile: VoiceTile) -> URL {
        recordingsURL.appendingPathComponent(tile.audioFilename)
    }

    func audioURL(for recording: VoiceRecording) -> URL {
        recordingsURL.appendingPathComponent(recording.audioFilename)
    }

    func save(_ draft: TileEditorDraft, currentTiles: [VoiceTile]) throws -> [VoiceTile] {
        guard let sourceURL = draft.audioURL else { throw VoiceTileStoreError.missingAudio }
        guard draft.trimEnd - draft.trimStart >= 0.25 else { throw VoiceTileStoreError.invalidTrim }
        try prepareDirectories()

        var stagedURLs: [URL] = []
        var createdURLs: [URL] = []
        var didPersist = false
        defer { stagedURLs.forEach { try? fileManager.removeItem(at: $0) } }
        defer {
            if !didPersist { createdURLs.forEach { try? fileManager.removeItem(at: $0) } }
        }

        let currentRecording = try materialize(
            id: draft.audioRecordingID,
            sourceURL: sourceURL,
            originalFilename: nil,
            recordedAt: draft.audioRecordedAt,
            duration: draft.duration,
            trimStart: draft.trimStart,
            trimEnd: draft.trimEnd,
            stagedURLs: &stagedURLs,
            createdURLs: &createdURLs
        )
        let previousRecordings = try draft.previousRecordings.map { recording in
            try materialize(
                id: recording.id,
                sourceURL: recording.audioURL,
                originalFilename: recording.originalAudioFilename,
                recordedAt: recording.recordedAt,
                duration: recording.duration,
                trimStart: recording.trimStart,
                trimEnd: recording.trimEnd,
                stagedURLs: &stagedURLs,
                createdURLs: &createdURLs
            )
        }

        var tiles = currentTiles
        let now = Date()
        let trimmedTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let tileID = draft.tileID, let index = tiles.firstIndex(where: { $0.id == tileID }) {
            tiles[index].title = TitleRules.limited(trimmedTitle)
            tiles[index].colorHex = draft.colorHex
            tiles[index].audioFilename = currentRecording.audioFilename
            tiles[index].audioRecordingID = currentRecording.id
            tiles[index].audioRecordedAt = currentRecording.recordedAt
            tiles[index].audioDuration = currentRecording.duration
            tiles[index].previousRecordings = previousRecordings
            tiles[index].isHidden = draft.isHidden
            tiles[index].modifiedAt = now
        } else {
            tiles.append(VoiceTile(
                id: UUID(),
                title: TitleRules.limited(trimmedTitle),
                colorHex: draft.colorHex,
                audioFilename: currentRecording.audioFilename,
                audioRecordingID: currentRecording.id,
                audioRecordedAt: currentRecording.recordedAt,
                audioDuration: currentRecording.duration,
                previousRecordings: previousRecordings,
                isHidden: draft.isHidden,
                order: tiles.count,
                createdAt: now,
                modifiedAt: now
            ))
        }

        tiles = reindex(tiles)
        do {
            try persist(tiles)
            didPersist = true
            try? reconcileAudioFiles(with: tiles)
            return tiles
        } catch {
            throw error
        }
    }

    func delete(_ tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile] {
        let updated = reindex(currentTiles.filter { $0.id != tile.id })
        try persist(updated)
        try? fileManager.removeItem(at: audioURL(for: tile))
        tile.previousRecordings.forEach { try? fileManager.removeItem(at: audioURL(for: $0)) }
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
            audioRecordingID: UUID(),
            audioRecordedAt: tile.audioRecordedAt,
            audioDuration: tile.audioDuration,
            previousRecordings: [],
            isHidden: tile.isHidden,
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

    func setHidden(_ isHidden: Bool, for tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile] {
        guard let index = currentTiles.firstIndex(where: { $0.id == tile.id }) else { return currentTiles }
        var updated = currentTiles
        updated[index].isHidden = isHidden
        updated[index].modifiedAt = Date()
        try persist(updated)
        return updated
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
        let retained = Set(tiles.flatMap { tile in
            [tile.audioFilename] + tile.previousRecordings.map(\.audioFilename)
        })
        let files = try fileManager.contentsOfDirectory(at: recordingsURL, includingPropertiesForKeys: nil)
        for file in files where file.pathExtension.lowercased() == "m4a" && !retained.contains(file.lastPathComponent) {
            try? fileManager.removeItem(at: file)
        }
    }

    private func normalize(_ tile: VoiceTile) -> VoiceTile? {
        let currentURL = audioURL(for: tile)
        guard fileManager.fileExists(atPath: currentURL.path) else { return nil }
        var normalized = tile
        if normalized.audioRecordedAt == .distantPast {
            normalized.audioRecordedAt = creationDate(for: currentURL) ?? tile.modifiedAt
        }
        if normalized.audioDuration <= 0 {
            normalized.audioDuration = audioDuration(for: currentURL)
        }
        normalized.previousRecordings = tile.previousRecordings.compactMap { recording in
            let url = audioURL(for: recording)
            guard fileManager.fileExists(atPath: url.path) else { return nil }
            var copy = recording
            if copy.duration <= 0 { copy.duration = audioDuration(for: url) }
            return copy
        }
        return normalized
    }

    private func materialize(
        id: UUID,
        sourceURL: URL,
        originalFilename: String?,
        recordedAt: Date,
        duration: TimeInterval,
        trimStart: TimeInterval,
        trimEnd: TimeInterval,
        stagedURLs: inout [URL],
        createdURLs: inout [URL]
    ) throws -> VoiceRecording {
        let usesWholeRecording = trimStart <= 0.001 && abs(trimEnd - duration) <= 0.001
        if let originalFilename,
           usesWholeRecording,
           sourceURL.standardizedFileURL == recordingsURL.appendingPathComponent(originalFilename).standardizedFileURL,
           fileManager.fileExists(atPath: sourceURL.path) {
            return VoiceRecording(id: id, audioFilename: originalFilename, recordedAt: recordedAt, duration: duration)
        }

        let filename = UUID().uuidString + ".m4a"
        let stagedURL = rootURL.appendingPathComponent("staged-" + filename)
        let destinationURL = recordingsURL.appendingPathComponent(filename)
        stagedURLs.append(stagedURL)
        try AudioTrimmer.export(sourceURL: sourceURL, destinationURL: stagedURL, start: trimStart, end: trimEnd)
        try fileManager.moveItem(at: stagedURL, to: destinationURL)
        createdURLs.append(destinationURL)
        let selectedDuration = trimEnd - trimStart
        return VoiceRecording(id: id, audioFilename: filename, recordedAt: recordedAt, duration: selectedDuration)
    }

    private func creationDate(for url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
    }

    private func audioDuration(for url: URL) -> TimeInterval {
        (try? AVAudioPlayer(contentsOf: url).duration) ?? 0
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
