import AVFAudio
import XCTest
@testable import VoiceIt

final class VoiceTileStoreTests: XCTestCase {
    private var root: URL!
    private var store: VoiceTileStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("VoiceItTests-\(UUID().uuidString)")
        store = VoiceTileStore(rootURL: root)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testNewStoreStartsEmpty() throws {
        XCTAssertEqual(try store.load(), [])
    }

    func testSaveReorderDeleteAndReload() throws {
        var tiles: [VoiceTile] = []
        let firstAudio = try makeAudio(name: "first.m4a", duration: 0.6)
        let secondAudio = try makeAudio(name: "second.m4a", duration: 0.6)

        tiles = try store.save(draft(title: "First", audio: firstAudio), currentTiles: tiles)
        tiles = try store.save(draft(title: "Second", audio: secondAudio), currentTiles: tiles)
        XCTAssertEqual(tiles.map(\.title), ["First", "Second"])

        tiles = try store.reorder([tiles[1], tiles[0]])
        XCTAssertEqual(try store.load().map(\.title), ["Second", "First"])

        let removed = tiles[0]
        tiles = try store.delete(removed, currentTiles: tiles)
        XCTAssertEqual(tiles.map(\.title), ["First"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.audioURL(for: removed).path))
    }

    func testLoadRemovesOrphanedAudio() throws {
        _ = try store.load()
        let orphan = root.appendingPathComponent("Recordings/orphan.m4a")
        try Data("orphan".utf8).write(to: orphan)
        _ = try store.load()
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.path))
    }

    func testDuplicateCopiesAudioAndAppendsTile() throws {
        let source = try makeAudio(name: "duplicate-source.m4a", duration: 0.6)
        var tiles = try store.save(draft(title: "Again", audio: source), currentTiles: [])
        let original = tiles[0]

        tiles = try store.duplicate(original, currentTiles: tiles)

        XCTAssertEqual(tiles.count, 2)
        XCTAssertEqual(tiles.map(\.title), ["Again", "Again"])
        XCTAssertEqual(tiles.map(\.colorHex), [original.colorHex, original.colorHex])
        XCTAssertNotEqual(tiles[0].id, tiles[1].id)
        XCTAssertNotEqual(tiles[0].audioFilename, tiles[1].audioFilename)
        XCTAssertEqual(
            try Data(contentsOf: store.audioURL(for: tiles[0])),
            try Data(contentsOf: store.audioURL(for: tiles[1]))
        )
        XCTAssertEqual(try store.load().map(\.id), tiles.map(\.id))
    }

    func testSavePersistsVisibilityAndPreviousRecordings() throws {
        let originalDate = Date(timeIntervalSince1970: 1_000)
        let replacementDate = Date(timeIntervalSince1970: 2_000)
        let originalAudio = try makeAudio(name: "original.m4a", duration: 0.8)
        var tiles = try store.save(
            draft(title: "History", audio: originalAudio, recordedAt: originalDate),
            currentTiles: []
        )
        let original = tiles[0]
        let replacementAudio = try makeAudio(name: "replacement.m4a", duration: 0.7)
        let replacementDraft = TileEditorDraft(
            tileID: original.id,
            originalAudioFilename: original.audioFilename,
            title: original.title,
            colorHex: original.colorHex,
            audioURL: replacementAudio,
            audioRecordedAt: replacementDate,
            duration: 0.7,
            trimStart: 0,
            trimEnd: 0.7,
            previousRecordings: [TileRecordingDraft(
                id: UUID(),
                originalAudioFilename: original.audioFilename,
                audioURL: store.audioURL(for: original),
                recordedAt: originalDate,
                duration: original.audioDuration,
                trimStart: 0,
                trimEnd: original.audioDuration
            )],
            isHidden: true
        )

        tiles = try store.save(replacementDraft, currentTiles: tiles)
        let saved = try XCTUnwrap(tiles.first)
        XCTAssertTrue(saved.isHidden)
        XCTAssertEqual(saved.audioRecordedAt, replacementDate)
        XCTAssertEqual(saved.previousRecordings.count, 1)
        XCTAssertEqual(saved.previousRecordings[0].recordedAt, originalDate)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.audioURL(for: saved.previousRecordings[0]).path))

        let reloaded = try XCTUnwrap(store.load().first)
        XCTAssertEqual(reloaded, saved)
    }

    func testSetHiddenPersistsImmediatelyWithoutReplacingAudio() throws {
        let audio = try makeAudio(name: "visibility.m4a", duration: 0.6)
        var tiles = try store.save(draft(title: "Visibility", audio: audio), currentTiles: [])
        let original = try XCTUnwrap(tiles.first)

        tiles = try store.setHidden(true, for: original, currentTiles: tiles)

        let hidden = try XCTUnwrap(tiles.first)
        XCTAssertTrue(hidden.isHidden)
        XCTAssertEqual(hidden.audioFilename, original.audioFilename)
        XCTAssertEqual(hidden.audioRecordingID, original.audioRecordingID)
        XCTAssertTrue(try XCTUnwrap(store.load().first).isHidden)
    }

    func testDuplicateCopiesOnlyCurrentRecording() throws {
        let firstAudio = try makeAudio(name: "duplicate-current.m4a", duration: 0.7)
        let pastAudio = try makeAudio(name: "duplicate-past.m4a", duration: 0.6)
        var tiles = try store.save(
            TileEditorDraft(
                tileID: nil,
                originalAudioFilename: nil,
                title: "Again",
                colorHex: "#2D9CDB",
                audioURL: firstAudio,
                duration: 0.7,
                trimStart: 0,
                trimEnd: 0.7,
                previousRecordings: [TileRecordingDraft(
                    id: UUID(),
                    originalAudioFilename: nil,
                    audioURL: pastAudio,
                    recordedAt: Date(timeIntervalSince1970: 100),
                    duration: 0.6,
                    trimStart: 0,
                    trimEnd: 0.6
                )]
            ),
            currentTiles: []
        )

        tiles = try store.duplicate(tiles[0], currentTiles: tiles)

        XCTAssertEqual(tiles.count, 2)
        XCTAssertEqual(tiles[0].previousRecordings.count, 1)
        XCTAssertTrue(tiles[1].previousRecordings.isEmpty)
        XCTAssertEqual(tiles[1].audioRecordedAt, tiles[0].audioRecordedAt)
        XCTAssertNotEqual(tiles[1].audioRecordingID, tiles[0].audioRecordingID)
    }

    func testDeletingTileRemovesCurrentAndPreviousAudio() throws {
        let currentAudio = try makeAudio(name: "delete-current.m4a", duration: 0.7)
        let pastAudio = try makeAudio(name: "delete-past.m4a", duration: 0.6)
        var tiles = try store.save(
            TileEditorDraft(
                tileID: nil,
                originalAudioFilename: nil,
                title: "Delete",
                colorHex: "#2D9CDB",
                audioURL: currentAudio,
                duration: 0.7,
                trimStart: 0,
                trimEnd: 0.7,
                previousRecordings: [TileRecordingDraft(
                    id: UUID(),
                    originalAudioFilename: nil,
                    audioURL: pastAudio,
                    recordedAt: Date(timeIntervalSince1970: 100),
                    duration: 0.6,
                    trimStart: 0,
                    trimEnd: 0.6
                )]
            ),
            currentTiles: []
        )
        let tile = try XCTUnwrap(tiles.first)
        let currentURL = store.audioURL(for: tile)
        let previousURL = store.audioURL(for: tile.previousRecordings[0])

        tiles = try store.delete(tile, currentTiles: tiles)

        XCTAssertTrue(tiles.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: currentURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: previousURL.path))
    }

    func testLegacyMetadataLoadsWithCompatibleDefaults() throws {
        _ = try store.load()
        let legacyAudio = try makeAudio(name: "legacy-source.m4a", duration: 0.6)
        let storedAudio = root.appendingPathComponent("Recordings/legacy.m4a")
        try FileManager.default.copyItem(at: legacyAudio, to: storedAudio)
        let legacy = LegacyVoiceTile(
            id: UUID(),
            title: "Legacy",
            colorHex: "#2D9CDB",
            audioFilename: "legacy.m4a",
            order: 0,
            createdAt: Date(timeIntervalSince1970: 10),
            modifiedAt: Date(timeIntervalSince1970: 20)
        )
        try JSONEncoder().encode([legacy]).write(to: root.appendingPathComponent("tiles.json"), options: .atomic)

        let loaded = try XCTUnwrap(store.load().first)

        XCTAssertFalse(loaded.isHidden)
        XCTAssertTrue(loaded.previousRecordings.isEmpty)
        XCTAssertGreaterThan(loaded.audioDuration, 0)
        XCTAssertNotEqual(loaded.audioRecordedAt, .distantPast)
        XCTAssertEqual(try store.load().first?.audioRecordingID, loaded.audioRecordingID)
    }

    func testExportedTrimHasExpectedDuration() throws {
        let source = try makeAudio(name: "trim-source.m4a", duration: 1.0)
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("trim-output-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: output) }
        try AudioTrimmer.export(sourceURL: source, destinationURL: output, start: 0.2, end: 0.7)
        let duration = try AVAudioPlayer(contentsOf: output).duration
        XCTAssertEqual(duration, 0.5, accuracy: 0.08)
    }

    func testSharedAudioFilenameUsesTileTitleAndRemovesUnsafeCharacters() {
        XCTAssertEqual(SharedAudioFilename.make(from: "More Juice"), "More Juice.m4a")
        XCTAssertEqual(SharedAudioFilename.make(from: "Yes/No?"), "Yes-No-.m4a")
        XCTAssertEqual(SharedAudioFilename.make(from: "..."), "Voice Tile.m4a")
    }

    private func draft(title: String, audio: URL, recordedAt: Date = Date()) -> TileEditorDraft {
        TileEditorDraft(
            tileID: nil,
            originalAudioFilename: nil,
            title: title,
            colorHex: "#2D9CDB",
            audioURL: audio,
            audioRecordedAt: recordedAt,
            duration: 0.6,
            trimStart: 0,
            trimEnd: 0.6
        )
    }

    private struct LegacyVoiceTile: Codable {
        let id: UUID
        let title: String
        let colorHex: String
        let audioFilename: String
        let order: Int
        let createdAt: Date
        let modifiedAt: Date
    }

    private func makeAudio(name: String, duration: TimeInterval) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("VoiceItDraft-\(UUID().uuidString)-\(name)")
        let sampleRate = 44_100.0
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 128_000
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let frameCount = AVAudioFrameCount(duration * sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)!
        buffer.frameLength = frameCount
        if let samples = buffer.floatChannelData?[0] {
            for frame in 0..<Int(frameCount) {
                samples[frame] = sin(Float(frame) * 2 * .pi * 440 / Float(sampleRate)) * 0.2
            }
        }
        try file.write(from: buffer)
        return url
    }
}
