import AVFAudio
import Combine
import Foundation

@MainActor
final class SoundboardViewModel: ObservableObject {
    @Published private(set) var tiles: [VoiceTile] = []
    @Published var isJiggleMode = false
    @Published var editorDraft: TileEditorDraft?
    @Published var errorMessage: String?

    let playback = AudioPlaybackController()
    private let store: VoiceTileStoring
    private var cancellables: Set<AnyCancellable> = []

    init(store: VoiceTileStoring? = nil) {
        let resolvedStore = store ?? Self.defaultStore()
        self.store = resolvedStore
        playback.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        do {
            tiles = try resolvedStore.load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private static func defaultStore() -> VoiceTileStoring {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTestSeedTile") ||
            ProcessInfo.processInfo.arguments.contains("-uiTestSeedHiddenTile") {
            return UITestVoiceTileStore(
                isHidden: ProcessInfo.processInfo.arguments.contains("-uiTestSeedHiddenTile")
            )
        }
#endif
        return VoiceTileStore()
    }

    func addTile() {
        playback.stop()
        editorDraft = TileEditorDraft(
            tileID: nil,
            originalAudioFilename: nil,
            title: "",
            colorHex: VoiceItPalette.random(),
            audioURL: nil,
            duration: 0,
            trimStart: 0,
            trimEnd: 0
        )
    }

    func enterJiggleMode() {
        playback.stop()
        isJiggleMode = true
    }

    func exitJiggleMode() {
        isJiggleMode = false
    }

    func edit(_ tile: VoiceTile) {
        playback.stop()
        let url = store.audioURL(for: tile)
        let duration = tile.audioDuration > 0
            ? tile.audioDuration
            : (try? AVAudioPlayer(contentsOf: url).duration) ?? 0
        editorDraft = TileEditorDraft(
            tileID: tile.id,
            originalAudioFilename: tile.audioFilename,
            title: tile.title,
            colorHex: tile.colorHex,
            audioURL: url,
            audioRecordingID: tile.audioRecordingID,
            audioRecordedAt: tile.audioRecordedAt,
            duration: duration,
            trimStart: 0,
            trimEnd: duration,
            previousRecordings: tile.previousRecordings.map { recording in
                TileRecordingDraft(
                    id: recording.id,
                    originalAudioFilename: recording.audioFilename,
                    audioURL: store.audioURL(for: recording),
                    recordedAt: recording.recordedAt,
                    duration: recording.duration,
                    trimStart: 0,
                    trimEnd: recording.duration
                )
            },
            isHidden: tile.isHidden
        )
    }

    func tap(_ tile: VoiceTile) {
        do {
            try playback.playTile(id: tile.id, url: store.audioURL(for: tile))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func save(_ draft: TileEditorDraft) throws {
        playback.stop()
        tiles = try store.save(draft, currentTiles: tiles)
        editorDraft = nil
    }

    func duplicate(tileID: UUID) throws {
        guard let tile = tiles.first(where: { $0.id == tileID }) else { return }
        playback.stop()
        tiles = try store.duplicate(tile, currentTiles: tiles)
        editorDraft = nil
    }

    func delete(tileID: UUID) throws {
        guard let tile = tiles.first(where: { $0.id == tileID }) else { return }
        playback.stop()
        tiles = try store.delete(tile, currentTiles: tiles)
        editorDraft = nil
    }

    func setHidden(tileID: UUID, isHidden: Bool) throws {
        guard let tile = tiles.first(where: { $0.id == tileID }) else { return }
        playback.stop()
        tiles = try store.setHidden(isHidden, for: tile, currentTiles: tiles)
        editorDraft = nil
    }

    func moveGridItem(draggedID: String, relativeTo targetID: String, placeAfter: Bool) {
        guard draggedID != targetID,
              draggedID != Self.addTileID,
              let source = tiles.firstIndex(where: { $0.id.uuidString == draggedID }) else { return }
        var updated = tiles
        let moved = updated.remove(at: source)
        if targetID == Self.addTileID {
            updated.append(moved)
        } else {
            guard let target = updated.firstIndex(where: { $0.id.uuidString == targetID }) else { return }
            let insertionIndex = min(target + (placeAfter ? 1 : 0), updated.count)
            updated.insert(moved, at: insertionIndex)
        }
        guard updated.map(\.id) != tiles.map(\.id) else { return }
        do {
            tiles = try store.reorder(updated)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func stopForInactivity() {
        playback.stop()
        isJiggleMode = false
    }

    nonisolated static let addTileID = "add-tile"
}

#if DEBUG
private final class UITestVoiceTileStore: VoiceTileStoring {
    private var tiles: [VoiceTile]
    private let testAudioURL: URL

    init(isHidden: Bool) {
        testAudioURL = Self.makeTestAudio()
        tiles = [VoiceTile(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            title: "Supercalifragilisticexpialidocious Hello",
            colorHex: "#2D9CDB",
            audioFilename: "ui-test.m4a",
            audioRecordedAt: Date(timeIntervalSince1970: 0),
            audioDuration: 0.6,
            isHidden: isHidden,
            order: 0,
            createdAt: Date(timeIntervalSince1970: 0),
            modifiedAt: Date(timeIntervalSince1970: 0)
        )]
    }

    func load() throws -> [VoiceTile] { tiles }
    func audioURL(for tile: VoiceTile) -> URL { testAudioURL }
    func audioURL(for recording: VoiceRecording) -> URL { testAudioURL }
    func save(_ draft: TileEditorDraft, currentTiles: [VoiceTile]) throws -> [VoiceTile] { currentTiles }
    func duplicate(_ tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile] {
        var updated = currentTiles
        updated.append(VoiceTile(
            id: UUID(),
            title: tile.title,
            colorHex: tile.colorHex,
            audioFilename: tile.audioFilename,
            order: updated.count,
            createdAt: tile.createdAt,
            modifiedAt: tile.modifiedAt
        ))
        return updated
    }
    func delete(_ tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile] {
        currentTiles.filter { $0.id != tile.id }
    }
    func setHidden(_ isHidden: Bool, for tile: VoiceTile, currentTiles: [VoiceTile]) throws -> [VoiceTile] {
        currentTiles.map { existing in
            guard existing.id == tile.id else { return existing }
            var updated = existing
            updated.isHidden = isHidden
            return updated
        }
    }
    func reorder(_ tiles: [VoiceTile]) throws -> [VoiceTile] { tiles }

    deinit {
        try? FileManager.default.removeItem(at: testAudioURL)
    }

    private static func makeTestAudio() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("VoiceItUITest-\(UUID().uuidString).m4a")
        let sampleRate = 44_100.0
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 128_000
        ]
        guard let file = try? AVAudioFile(forWriting: url, settings: settings),
              let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: AVAudioFrameCount(0.6 * sampleRate)
              ) else { return URL(fileURLWithPath: "/dev/null") }
        buffer.frameLength = buffer.frameCapacity
        try? file.write(from: buffer)
        return url
    }
}
#endif
