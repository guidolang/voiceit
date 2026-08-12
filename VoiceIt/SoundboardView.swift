import SwiftUI
import TipKit
import UIKit
import UniformTypeIdentifiers

struct SoundboardView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = SoundboardViewModel()
    @State private var tileFrames: [String: CGRect] = [:]
    @State private var draggedGridID: String?
    private let addAndEditTilesTip = AddAndEditTilesTip()
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    private enum GridEntry: Identifiable {
        case tile(VoiceTile)
        case add

        var id: String {
            switch self {
            case .tile(let tile): tile.id.uuidString
            case .add: SoundboardViewModel.addTileID
            }
        }
    }

    private var gridEntries: [GridEntry] {
        let displayedTiles = model.isJiggleMode ? model.tiles : model.tiles.filter { !$0.isHidden }
        var entries = displayedTiles.map(GridEntry.tile)
        if model.isJiggleMode || displayedTiles.isEmpty {
            entries.append(.add)
        }
        return entries
    }

    private var hasNoVisibleTiles: Bool {
        !model.tiles.contains { !$0.isHidden }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                (model.isJiggleMode || hasNoVisibleTiles
                    ? Color.gray
                    : Color(uiColor: .systemBackground))
                    .ignoresSafeArea()

                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(gridEntries) { entry in
                            gridCell(entry)
                                .background(tileFrameReader(for: entry.id))
                        }
                    }
                    .animation(
                        .spring(response: 0.38, dampingFraction: 0.82),
                        value: gridEntries.map(\.id)
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 44)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize)

                if model.isJiggleMode {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .accessibilityElement()
                        .accessibilityIdentifier("jiggle-mode")
                }
            }
            .coordinateSpace(name: "soundboard")
            .contentShape(Rectangle())
            .onPreferenceChange(TileFramePreferenceKey.self) { tileFrames = $0 }
            .simultaneousGesture(
                SpatialTapGesture().onEnded { value in
                    guard model.isJiggleMode else { return }
                    if !tileFrames.values.contains(where: { $0.contains(value.location) }) {
                        model.exitJiggleMode()
                    }
                }
            )
            .fullScreenCover(item: $model.editorDraft) { draft in
                TileEditorView(
                    draft: draft,
                    onSave: { try model.save($0) },
                    onDuplicate: { try model.duplicate(tileID: $0) },
                    onDelete: { try model.delete(tileID: $0) },
                    onSetVisibility: { try model.setHidden(tileID: $0, isHidden: $1) }
                )
            }
            .alert("VoiceIt", isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { model.errorMessage = nil }
            } message: {
                Text(model.errorMessage ?? "Something went wrong.")
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.stopForInactivity() }
        }
        .onChange(of: model.tiles.count) { previousCount, currentCount in
            if previousCount == 0 && currentCount > 0 {
                AddAndEditTilesTip.hasCreatedFirstTile = true
            }
        }
        .onChange(of: model.isJiggleMode) { _, isJiggleMode in
            if isJiggleMode {
                addAndEditTilesTip.invalidate(reason: .actionPerformed)
            }
        }
    }

    @ViewBuilder
    private func gridCell(_ entry: GridEntry) -> some View {
        switch entry {
        case .tile(let tile):
            savedTileCell(tile)
        case .add:
            addTileCell
        }
    }

    @ViewBuilder
    private func savedTileCell(_ tile: VoiceTile) -> some View {
        let tileView = VoiceTileView(
            tile: tile,
            playbackProgress: model.playback.activeTileID == tile.id ? model.playback.progress : nil,
            isJiggling: model.isJiggleMode,
            jiggleDirection: tile.order.isMultiple(of: 2) ? 1 : -1
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

        let tippedTileView = Group {
            if tile.id == (model.tiles.first(where: { !$0.isHidden }) ?? model.tiles.first)?.id {
                tileView.popoverTip(addAndEditTilesTip, arrowEdge: .top)
            } else {
                tileView
            }
        }

        if model.isJiggleMode {
            tippedTileView
                .onTapGesture { model.edit(tile) }
                .onDrag {
                    draggedGridID = tile.id.uuidString
                    return NSItemProvider(object: tile.id.uuidString as NSString)
                }
                .onDrop(
                    of: [UTType.plainText],
                    delegate: TileMoveDropDelegate(
                        targetID: tile.id.uuidString,
                        tileWidth: gridTileWidth,
                        draggedID: $draggedGridID,
                        onMove: model.moveGridItem
                    )
                )
        } else {
            tippedTileView
                .onTapGesture { model.tap(tile) }
                .highPriorityGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    model.enterJiggleMode()
                })
        }
    }

    @ViewBuilder
    private var addTileCell: some View {
        let tileView = AddTileView()
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

        if model.isJiggleMode {
            tileView
                .onTapGesture { model.addTile() }
                .onDrop(
                    of: [UTType.plainText],
                    delegate: TileMoveDropDelegate(
                        targetID: SoundboardViewModel.addTileID,
                        tileWidth: gridTileWidth,
                        draggedID: $draggedGridID,
                        onMove: model.moveGridItem
                    )
                )
        } else {
            tileView
                .onTapGesture { model.addTile() }
                .highPriorityGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                    model.enterJiggleMode()
                })
        }
    }

    private func tileFrameReader(for id: String) -> some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: TileFramePreferenceKey.self,
                value: [id: proxy.frame(in: .named("soundboard"))]
            )
        }
    }

    private var gridTileWidth: CGFloat {
        (UIScreen.main.bounds.width - 56) / 3
    }
}

private struct TileMoveDropDelegate: DropDelegate {
    let targetID: String
    let tileWidth: CGFloat
    @Binding var draggedID: String?
    let onMove: (String, String, Bool) -> Void

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func dropEntered(info: DropInfo) {
        guard let draggedID else { return }
        onMove(draggedID, targetID, info.location.x > tileWidth / 2)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard let draggedID else { return false }
        onMove(draggedID, targetID, info.location.x > tileWidth / 2)
        self.draggedID = nil
        return true
    }
}

private struct TileFramePreferenceKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

#Preview {
    SoundboardView()
}
