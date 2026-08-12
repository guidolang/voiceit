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
    @State private var recordingPendingDeletion: TileRecordingDraft?
    @State private var showMicrophoneSettings = false
    @State private var shareItem: SharedAudioItem?
    @State private var shareDirectoryURL: URL?
    @State private var errorMessage: String?
    @State private var previewSourceID: UUID?
    @State private var recordingStartedAt: Date?
    @State private var pendingArchivedRecordingID: UUID?
    @State private var temporaryDraftURLs: Set<URL> = []

    let onSave: (TileEditorDraft) throws -> Void
    let onDuplicate: (UUID) throws -> Void
    let onDelete: (UUID) throws -> Void
    let onSetVisibility: (UUID, Bool) throws -> Void

    init(
        draft: TileEditorDraft,
        onSave: @escaping (TileEditorDraft) throws -> Void,
        onDuplicate: @escaping (UUID) throws -> Void,
        onDelete: @escaping (UUID) throws -> Void,
        onSetVisibility: @escaping (UUID, Bool) throws -> Void
    ) {
        _draft = State(initialValue: draft)
        self.onSave = onSave
        self.onDuplicate = onDuplicate
        self.onDelete = onDelete
        self.onSetVisibility = onSetVisibility
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    audioSection
                    if !draft.previousRecordings.isEmpty { previousRecordingsSection }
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
            .interactiveDismissDisabled(true)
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
            .alert("Delete Recording?", isPresented: Binding(
                get: { recordingPendingDeletion != nil },
                set: { if !$0 { recordingPendingDeletion = nil } }
            )) {
                Button("Cancel", role: .cancel) { recordingPendingDeletion = nil }
                Button("Delete", role: .destructive) { deletePendingRecording() }
            } message: {
                if let recordingPendingDeletion {
                    Text("Do you want to delete the recording from \(formattedDate(recordingPendingDeletion.recordedAt))?")
                }
            }
            .sheet(item: $shareItem, onDismiss: cleanupSharedAudio) { item in
                ActivityViewController(items: [item.url]) {
                    shareItem = nil
                }
            }
        }
        .onAppear {
            recorder.onFinished = { url, duration in recordingFinished(url: url, duration: duration) }
            recorder.onDiscarded = { recordingDiscarded() }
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
            CollapsibleSpectrumColorPicker(colorHex: $draft.colorHex)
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
                    isCurrentPreviewPlaying ? "Stop" : "Play",
                    systemImage: isCurrentPreviewPlaying ? "stop.fill" : "play.fill",
                    tint: .blue,
                    disabled: draft.audioURL == nil || recorder.isRecording
                ) {
                    isCurrentPreviewPlaying ? stopPreview() : playCurrentPreview()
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
                    playbackProgress: isCurrentPreviewPlaying ? preview.progress : nil,
                    showsTrimHandles: true
                ) { start, end in
                    stopPreview()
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

    private var previousRecordingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Previous Recordings").font(.headline)
            ForEach(draft.previousRecordings.sorted { $0.recordedAt > $1.recordedAt }) { recording in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(formattedDate(recording.recordedAt))
                            .font(.subheadline.weight(.medium))
                        Text("\(recording.duration, format: .number.precision(.fractionLength(1))) sec")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("\(recording.duration, format: .number.precision(.fractionLength(1))) seconds")
                    }
                    Spacer(minLength: 4)
                    Button {
                        togglePreviousPreview(recording)
                    } label: {
                        Image(systemName: isPreviewing(recording) ? "stop.fill" : "play.fill")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(isPreviewing(recording) ? "Stop recording" : "Play recording")

                    Button("Use") { usePreviousRecording(recording.id) }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Use recording from \(formattedDate(recording.recordedAt))")

                    Button(role: .destructive) {
                        recordingPendingDeletion = recording
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Delete recording from \(formattedDate(recording.recordedAt))")
                }
                .padding(10)
                .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .disabled(recorder.isRecording)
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
                title: draft.isHidden ? "Show" : "Hide",
                color: VoiceItSurface.primaryOutline(for: colorScheme),
                background: VoiceItSurface.background(for: colorScheme)
            ) {
                setVisibility()
            }
            .accessibilityIdentifier("toggle-tile-visibility")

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
        stopPreview()
        Task {
            do {
                try await recorder.start()
                recordingStartedAt = Date()
                if draft.audioURL != nil {
                    pendingArchivedRecordingID = draft.audioRecordingID
                    draft.archiveCurrentRecording()
                }
            } catch AudioServiceError.microphoneDenied {
                showMicrophoneSettings = true
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func recordingFinished(url: URL, duration: TimeInterval) {
        temporaryDraftURLs.insert(url)
        draft.audioURL = url
        draft.audioRecordingID = UUID()
        draft.originalAudioFilename = nil
        draft.audioRecordedAt = recordingStartedAt ?? Date()
        draft.duration = duration
        draft.trimStart = 0
        draft.trimEnd = duration
        recordingStartedAt = nil
        pendingArchivedRecordingID = nil
        loadWaveform()
    }

    private func recordingDiscarded() {
        guard let pendingArchivedRecordingID else { return }
        draft.previousRecordings.removeAll { $0.id == pendingArchivedRecordingID }
        self.pendingArchivedRecordingID = nil
        recordingStartedAt = nil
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

    private func playCurrentPreview() {
        guard let url = draft.audioURL else { return }
        do {
            preview.stop()
            previewSourceID = nil
            try preview.playPreview(url: url, from: draft.trimStart, to: draft.trimEnd)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var isCurrentPreviewPlaying: Bool {
        preview.isPlaying && previewSourceID == nil
    }

    private func isPreviewing(_ recording: TileRecordingDraft) -> Bool {
        preview.isPlaying && previewSourceID == recording.id
    }

    private func togglePreviousPreview(_ recording: TileRecordingDraft) {
        if isPreviewing(recording) {
            stopPreview()
            return
        }
        do {
            preview.stop()
            previewSourceID = recording.id
            try preview.playPreview(
                url: recording.audioURL,
                from: recording.trimStart,
                to: recording.trimEnd
            )
        } catch {
            previewSourceID = nil
            errorMessage = error.localizedDescription
        }
    }

    private func stopPreview() {
        preview.stop()
        previewSourceID = nil
    }

    private func usePreviousRecording(_ id: UUID) {
        stopPreview()
        if draft.usePreviousRecording(id: id) { loadWaveform() }
    }

    private func deletePendingRecording() {
        guard let recordingPendingDeletion else { return }
        if previewSourceID == recordingPendingDeletion.id { stopPreview() }
        draft.previousRecordings.removeAll { $0.id == recordingPendingDeletion.id }
        self.recordingPendingDeletion = nil
    }

    private func formattedDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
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

    private func setVisibility() {
        guard let id = draft.tileID else { return }
        do {
            try onSetVisibility(id, !draft.isHidden)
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
        stopPreview()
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
        temporaryDraftURLs.forEach { try? FileManager.default.removeItem(at: $0) }
    }
}
