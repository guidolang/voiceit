import SwiftUI
import UIKit

struct TileEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var draft: TileEditorDraft
    @StateObject private var recorder = AudioRecorderController()
    @StateObject private var preview = AudioPlaybackController()
    @State private var waveformSamples: [Float] = []
    @State private var showDeleteConfirmation = false
    @State private var showDuplicateConfirmation = false
    @State private var showMicrophoneSettings = false
    @State private var shareItem: SharedAudioItem?
    @State private var shareDirectoryURL: URL?
    @State private var errorMessage: String?

    let onSave: (TileEditorDraft) throws -> Void
    let onDuplicate: (UUID) throws -> Void
    let onDelete: (UUID) throws -> Void

    init(
        draft: TileEditorDraft,
        onSave: @escaping (TileEditorDraft) throws -> Void,
        onDuplicate: @escaping (UUID) throws -> Void,
        onDelete: @escaping (UUID) throws -> Void
    ) {
        _draft = State(initialValue: draft)
        self.onSave = onSave
        self.onDuplicate = onDuplicate
        self.onDelete = onDelete
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    audioSection
                    titleSection
                    colorSection
                    if draft.tileID != nil { existingTileActions }
                }
                .padding()
            }
            .navigationTitle(draft.tileID == nil ? "New Voice Tile" : "Edit Voice Tile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!draft.canSave || recorder.isRecording)
                        .accessibilityIdentifier("save-tile")
                }
            }
            .interactiveDismissDisabled(recorder.isRecording)
            .alert("Microphone Access Needed", isPresented: $showMicrophoneSettings) {
                Button("Cancel", role: .cancel) {}
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            } message: {
                Text("Allow microphone access in Settings to record a voice sample.")
            }
            .alert("VoiceIt", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "Something went wrong.")
            }
            .alert("Delete Tile?", isPresented: $showDeleteConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) { deleteTile() }
            } message: {
                Text("Do you want to delete this tile?")
            }
            .alert("Duplicate Tile?", isPresented: $showDuplicateConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Duplicate") { duplicateTile() }
            } message: {
                Text("Do you want to duplicate this tile?")
            }
            .sheet(item: $shareItem, onDismiss: cleanupSharedAudio) { item in
                ActivityViewController(items: [item.url]) {
                    shareItem = nil
                }
            }
        }
        .presentationDetents([.large])
        .onAppear {
            recorder.onFinished = { url, duration in recordingFinished(url: url, duration: duration) }
            loadWaveform()
        }
        .onDisappear {
            recorder.cancel()
            preview.stop()
            removeTemporaryDraftIfNeeded()
            cleanupSharedAudio()
        }
    }

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Title").font(.headline)
                Spacer()
                Text("\(draft.title.count)/\(TitleRules.maximumCharacters)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextField("What should this tile say?", text: $draft.title)
                .textFieldStyle(.roundedBorder)
                .onChange(of: draft.title) { _, value in draft.title = TitleRules.limited(value) }
                .accessibilityIdentifier("tile-title")
        }
    }

    private var colorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Background Color").font(.headline)
            SpectrumColorPicker(colorHex: $draft.colorHex)
        }
    }

    private var audioSection: some View {
        VStack(spacing: 16) {
            HStack(spacing: 14) {
                controlButton(
                    recorder.isRecording ? "Stop" : "Record",
                    systemImage: recorder.isRecording ? "stop.fill" : "mic.fill",
                    tint: .red
                ) {
                    recorder.isRecording ? recorder.stop() : beginRecording()
                }
                .accessibilityIdentifier("record-audio")

                controlButton(
                    preview.isPlaying ? "Stop" : "Play",
                    systemImage: preview.isPlaying ? "stop.fill" : "play.fill",
                    tint: .blue,
                    disabled: draft.audioURL == nil || recorder.isRecording
                ) {
                    preview.isPlaying ? preview.stop() : playPreview()
                }
            }

            if recorder.isRecording {
                WaveformView(
                    samples: recorder.liveSamples,
                    tint: .blue
                )
                Text("\(recorder.elapsed, format: .number.precision(.fractionLength(1))) / 30.0 sec")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            } else if draft.audioURL != nil {
                WaveformView(
                    samples: waveformSamples,
                    tint: .blue,
                    trimStart: draft.trimStart,
                    trimEnd: draft.trimEnd,
                    duration: draft.duration,
                    playbackProgress: preview.isPlaying ? preview.progress : nil,
                    showsTrimHandles: true
                ) { start, end in
                    preview.stop()
                    draft.trimStart = start
                    draft.trimEnd = end
                }
                Text("Selected: \((draft.trimEnd - draft.trimStart), format: .number.precision(.fractionLength(1))) sec")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            } else {
                WaveformView(samples: [], tint: .blue)
            }

        }
    }

    private var existingTileActions: some View {
        VStack(spacing: 14) {
            EditorActionButton(
                title: "Duplicate",
                color: VoiceItSurface.primaryOutline(for: colorScheme),
                background: VoiceItSurface.background(for: colorScheme)
            ) {
                showDuplicateConfirmation = true
            }
            .accessibilityIdentifier("duplicate-tile")

            EditorActionButton(
                title: "Share",
                color: VoiceItSurface.primaryOutline(for: colorScheme),
                background: VoiceItSurface.background(for: colorScheme)
            ) {
                shareAudio()
            }
            .disabled(draft.audioURL == nil || recorder.isRecording)
            .accessibilityIdentifier("share-tile")

            EditorActionButton(
                title: "Delete",
                color: .red,
                background: VoiceItSurface.background(for: colorScheme)
            ) {
                showDeleteConfirmation = true
            }
            .accessibilityIdentifier("delete-tile")
        }
        .padding(.top, 12)
    }

    private func controlButton(
        _ title: String,
        systemImage: String,
        tint: Color,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
        .disabled(disabled)
    }

    private func beginRecording() {
        preview.stop()
        Task {
            do {
                try await recorder.start()
            } catch AudioServiceError.microphoneDenied {
                showMicrophoneSettings = true
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func recordingFinished(url: URL, duration: TimeInterval) {
        if let oldURL = draft.audioURL, isTemporaryDraft(oldURL), oldURL != url {
            try? FileManager.default.removeItem(at: oldURL)
        }
        draft.audioURL = url
        draft.duration = duration
        draft.trimStart = 0
        draft.trimEnd = duration
        loadWaveform()
    }

    private func loadWaveform() {
        guard let url = draft.audioURL else { waveformSamples = []; return }
        do {
            waveformSamples = try WaveformExtractor().samples(from: url, count: 300)
        } catch {
            waveformSamples = []
            errorMessage = error.localizedDescription
        }
    }

    private func playPreview() {
        guard let url = draft.audioURL else { return }
        do {
            try preview.playPreview(url: url, from: draft.trimStart, to: draft.trimEnd)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        do {
            try onSave(draft)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteTile() {
        guard let id = draft.tileID else { return }
        do {
            try onDelete(id)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func duplicateTile() {
        guard let id = draft.tileID else { return }
        do {
            try onDuplicate(id)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func shareAudio() {
        guard let sourceURL = draft.audioURL else { return }
        preview.stop()
        cleanupSharedAudio()

        do {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("VoiceItShare-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent(SharedAudioFilename.make(from: draft.title))
            do {
                try AudioTrimmer.export(
                    sourceURL: sourceURL,
                    destinationURL: destination,
                    start: draft.trimStart,
                    end: draft.trimEnd
                )
            } catch {
                try? FileManager.default.removeItem(at: directory)
                throw error
            }
            shareDirectoryURL = directory
            shareItem = SharedAudioItem(url: destination)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func cleanupSharedAudio() {
        if let shareDirectoryURL {
            try? FileManager.default.removeItem(at: shareDirectoryURL)
        }
        shareDirectoryURL = nil
    }

    private func isTemporaryDraft(_ url: URL) -> Bool {
        url.lastPathComponent.hasPrefix("VoiceItDraft-") && url.deletingLastPathComponent() == FileManager.default.temporaryDirectory
    }

    private func removeTemporaryDraftIfNeeded() {
        if let url = draft.audioURL, isTemporaryDraft(url) { try? FileManager.default.removeItem(at: url) }
    }
}
