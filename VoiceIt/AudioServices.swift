@preconcurrency import AVFAudio
import Foundation

enum AudioServiceError: LocalizedError {
    case microphoneDenied
    case recordingFailed
    case playbackFailed

    var errorDescription: String? {
        switch self {
        case .microphoneDenied: "VoiceIt needs microphone access to record a voice sample."
        case .recordingFailed: "The recording could not be started."
        case .playbackFailed: "The recording could not be played."
        }
    }
}

@MainActor
final class AudioRecorderController: NSObject, ObservableObject, @preconcurrency AVAudioRecorderDelegate {
    static let maximumDuration: TimeInterval = 30

    @Published private(set) var isRecording = false
    @Published private(set) var liveSamples: [Float] = []
    @Published private(set) var elapsed: TimeInterval = 0

    var onFinished: ((URL, TimeInterval) -> Void)?
    var onDiscarded: (() -> Void)?
    private var recorder: AVAudioRecorder?
    private var meterTimer: Timer?
    private var interruptionObserver: NSObjectProtocol?

    override init() {
        super.init()
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: typeValue) == .began else { return }
            Task { @MainActor in self?.stop() }
        }
    }

    deinit {
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
    }

    func start() async throws {
        guard await microphonePermissionGranted() else { throw AudioServiceError.microphoneDenied }
        stop(discard: true)

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("VoiceItDraft-\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 128_000,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        recorder.isMeteringEnabled = true
        guard recorder.record(forDuration: Self.maximumDuration) else { throw AudioServiceError.recordingFailed }
        self.recorder = recorder
        liveSamples = []
        elapsed = 0
        isRecording = true
        meterTimer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateMeters() }
        }
    }

    func stop(discard: Bool = false) {
        guard let recorder else { return }
        let url = recorder.url
        let duration = min(recorder.currentTime, Self.maximumDuration)
        self.recorder = nil
        recorder.stop()
        meterTimer?.invalidate()
        meterTimer = nil
        isRecording = false
        elapsed = duration
        if discard {
            try? FileManager.default.removeItem(at: url)
            onDiscarded?()
        } else if duration > 0 {
            onFinished?(url, duration)
        } else {
            try? FileManager.default.removeItem(at: url)
            onDiscarded?()
        }
    }

    func cancel() { stop(discard: true) }

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        guard self.recorder === recorder else { return }
        stop(discard: !flag)
    }

    private func updateMeters() {
        guard let recorder else { return }
        recorder.updateMeters()
        elapsed = min(recorder.currentTime, Self.maximumDuration)
        let power = recorder.averagePower(forChannel: 0)
        let normalized = max(0.025, min(1, pow(10, power / 35)))
        liveSamples.append(normalized)
        if liveSamples.count > 300 { liveSamples.removeFirst(liveSamples.count - 300) }
        if elapsed >= Self.maximumDuration { stop() }
    }

    private func microphonePermissionGranted() async -> Bool {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return true
        case .denied: return false
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
            }
        @unknown default: return false
        }
    }
}

@MainActor
final class AudioPlaybackController: NSObject, ObservableObject, @preconcurrency AVAudioPlayerDelegate {
    @Published private(set) var activeTileID: UUID?
    @Published private(set) var progress: Double = 0
    @Published private(set) var isPlaying = false

    private var player: AVAudioPlayer?
    private var endTime: TimeInterval = 0
    private var startTime: TimeInterval = 0
    private var progressTimer: Timer?

    func playTile(id: UUID, url: URL) throws {
        let player = try AVAudioPlayer(contentsOf: url)
        try start(player: player, from: 0, to: player.duration, tileID: id)
    }

    func playPreview(url: URL, from start: TimeInterval, to end: TimeInterval) throws {
        let player = try AVAudioPlayer(contentsOf: url)
        try self.start(player: player, from: start, to: min(end, player.duration), tileID: nil)
    }

    func stop() {
        player?.stop()
        player = nil
        progressTimer?.invalidate()
        progressTimer = nil
        activeTileID = nil
        progress = 0
        isPlaying = false
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { stop() }

    private func start(player: AVAudioPlayer, from start: TimeInterval, to end: TimeInterval, tileID: UUID?) throws {
        stop()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio)
        try session.setActive(true)
        guard end > start else { throw AudioServiceError.playbackFailed }
        self.player = player
        self.startTime = start
        endTime = end
        activeTileID = tileID
        player.delegate = self
        player.currentTime = start
        player.prepareToPlay()
        guard player.play() else { throw AudioServiceError.playbackFailed }
        isPlaying = true
        progressTimer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateProgress() }
        }
        updateProgress()
    }

    private func updateProgress() {
        guard let player else { return }
        if player.currentTime >= endTime {
            stop()
            return
        }
        progress = max(0, min(1, (player.currentTime - startTime) / (endTime - startTime)))
    }
}
