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

    private func draft(title: String, audio: URL) -> TileEditorDraft {
        TileEditorDraft(
            tileID: nil,
            originalAudioFilename: nil,
            title: title,
            colorHex: "#2D9CDB",
            audioURL: audio,
            duration: 0.6,
            trimStart: 0,
            trimEnd: 0.6
        )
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
