import XCTest
import UIKit
@testable import VoiceIt

final class PresentationRulesTests: XCTestCase {
    func testTitleIsLimitedByGraphemeClusters() {
        let input = String(repeating: "🙂", count: 45)
        XCTAssertEqual(TitleRules.limited(input).count, 27)
    }

    func testLongTitleUsesTwoPeriods() {
        let result = TileTitleMeasurer.displayText(
            "This title is much too long to fit inside a tiny tile",
            size: CGSize(width: 70, height: 60),
            font: .systemFont(ofSize: 20, weight: .semibold)
        )
        XCTAssertTrue(result.contains("\n"))
        XCTAssertTrue(result.hasSuffix(".."))
        XCTAssertFalse(result.hasSuffix("…"))
    }

    func testLongWordBreaksAcrossLinesBeforeTruncating() {
        let result = TileTitleMeasurer.displayText(
            "Supercalifragilisticexpialidocious",
            size: CGSize(width: 72, height: 78),
            font: .systemFont(ofSize: 20, weight: .semibold)
        )
        XCTAssertGreaterThanOrEqual(result.filter { $0 == "\n" }.count, 1)
        XCTAssertTrue(result.hasSuffix(".."))
    }

    func testContrastSelectsBlackForLightAndWhiteForDark() {
        XCTAssertEqual(TileContrast.contrastChoice(for: "#FFFFFF"), .black)
        XCTAssertEqual(TileContrast.contrastChoice(for: "#000000"), .white)
    }

    func testDraftRequiresTitleAudioAndQuarterSecondSelection() {
        var draft = TileEditorDraft(
            tileID: nil,
            originalAudioFilename: nil,
            title: "Hello",
            colorHex: "#FFFFFF",
            audioURL: URL(fileURLWithPath: "/tmp/sample.m4a"),
            duration: 1,
            trimStart: 0,
            trimEnd: 1
        )
        XCTAssertTrue(draft.canSave)
        draft.trimEnd = 0.2
        XCTAssertFalse(draft.canSave)
        draft.trimEnd = 1
        draft.title = "  "
        XCTAssertFalse(draft.canSave)
    }

    func testUsingPreviousRecordingSwapsItWithCurrentRecording() {
        let currentID = UUID()
        let previousID = UUID()
        let currentURL = URL(fileURLWithPath: "/tmp/current.m4a")
        let previousURL = URL(fileURLWithPath: "/tmp/previous.m4a")
        let currentDate = Date(timeIntervalSince1970: 200)
        let previousDate = Date(timeIntervalSince1970: 100)
        var draft = TileEditorDraft(
            tileID: UUID(),
            originalAudioFilename: "current.m4a",
            title: "Hello",
            colorHex: "#FFFFFF",
            audioURL: currentURL,
            audioRecordingID: currentID,
            audioRecordedAt: currentDate,
            duration: 2,
            trimStart: 0.2,
            trimEnd: 1.8,
            previousRecordings: [TileRecordingDraft(
                id: previousID,
                originalAudioFilename: "previous.m4a",
                audioURL: previousURL,
                recordedAt: previousDate,
                duration: 1,
                trimStart: 0,
                trimEnd: 1
            )]
        )

        XCTAssertTrue(draft.usePreviousRecording(id: previousID))
        XCTAssertEqual(draft.audioRecordingID, previousID)
        XCTAssertEqual(draft.audioURL, previousURL)
        XCTAssertEqual(draft.audioRecordedAt, previousDate)
        XCTAssertEqual(draft.previousRecordings.map(\.id), [currentID])
        XCTAssertEqual(draft.previousRecordings[0].audioURL, currentURL)
        XCTAssertEqual(draft.previousRecordings[0].trimStart, 0.2)
        XCTAssertEqual(draft.previousRecordings[0].trimEnd, 1.8)
    }
}
