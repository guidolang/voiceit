import XCTest

final class VoiceItUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testInitialBoardAndNewTileValidation() throws {
        let app = XCUIApplication()
        app.launch()

        let addTile = app.descendants(matching: .any)["add-tile"]
        XCTAssertTrue(addTile.waitForExistence(timeout: 3))
        addTile.tap()

        XCTAssertTrue(app.navigationBars["New Voice Tile"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["Save"].isEnabled)
        XCTAssertTrue(app.buttons["Record"].exists)
        XCTAssertTrue(app.buttons["Play"].exists)
        XCTAssertFalse(app.buttons["Play"].isEnabled)
        XCTAssertTrue(app.textFields["hex-color"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["color-spectrum-popover"].exists)

        app.swipeDown()
        XCTAssertTrue(app.navigationBars["New Voice Tile"].exists)

        app.buttons["color-swatch"].tap()
        let colorPicker = app.descendants(matching: .any)["color-spectrum-popover"]
        XCTAssertTrue(colorPicker.waitForExistence(timeout: 2))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.15)).tap()
        XCTAssertTrue(colorPicker.waitForNonExistence(timeout: 2))

        let editorScreenshot = XCTAttachment(screenshot: app.screenshot())
        editorScreenshot.name = "New Voice Tile editor"
        editorScreenshot.lifetime = .keepAlways
        add(editorScreenshot)
    }

    func testLongPressEntersJiggleModeAndTapOpensTileEditor() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSeedTile"]
        app.launch()

        let tile = app.descendants(matching: .any)["voice-tile-11111111-1111-1111-1111-111111111111"]
        let addTile = app.descendants(matching: .any)["add-tile"]
        XCTAssertTrue(tile.waitForExistence(timeout: 3))
        XCTAssertFalse(addTile.exists)
        tile.press(forDuration: 0.7)
        XCTAssertTrue(app.descendants(matching: .any)["jiggle-mode"].waitForExistence(timeout: 2))
        XCTAssertTrue(addTile.waitForExistence(timeout: 2))
        tile.tap()
        XCTAssertTrue(app.navigationBars["Edit Voice Tile"].waitForExistence(timeout: 2))
        let duplicate = app.buttons["Duplicate"]
        XCTAssertTrue(duplicate.exists)
        XCTAssertTrue(app.buttons["Share"].exists)
        duplicate.tap()
        XCTAssertTrue(app.alerts["Duplicate Tile?"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["Do you want to duplicate this tile?"].exists)
        app.alerts["Duplicate Tile?"].buttons["Cancel"].tap()

        app.buttons["Hide"].tap()
        XCTAssertTrue(app.navigationBars["Edit Voice Tile"].waitForNonExistence(timeout: 2))
        XCTAssertTrue(app.descendants(matching: .any)["jiggle-mode"].exists)
        XCTAssertEqual(tile.label, "Hidden, Supercalifragilisticexpialidocious Hello")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).tap()
        XCTAssertTrue(tile.waitForNonExistence(timeout: 2))
        XCTAssertTrue(addTile.waitForExistence(timeout: 2))
    }

    func testLongPressPlusEntersJiggleModeAndTapOpensNewTileEditor() throws {
        let app = XCUIApplication()
        app.launch()

        let addTile = app.descendants(matching: .any)["add-tile"]
        XCTAssertTrue(addTile.waitForExistence(timeout: 3))
        addTile.press(forDuration: 0.7)
        XCTAssertTrue(app.descendants(matching: .any)["jiggle-mode"].waitForExistence(timeout: 2))
        addTile.tap()
        XCTAssertTrue(app.navigationBars["New Voice Tile"].waitForExistence(timeout: 2))
    }

    func testTappingOutsideTileExitsJiggleMode() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSeedTile"]
        app.launch()

        let tile = app.descendants(matching: .any)["voice-tile-11111111-1111-1111-1111-111111111111"]
        let marker = app.descendants(matching: .any)["jiggle-mode"]
        XCTAssertTrue(tile.waitForExistence(timeout: 3))
        tile.press(forDuration: 0.7)
        XCTAssertTrue(marker.waitForExistence(timeout: 2))

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).tap()
        XCTAssertTrue(marker.waitForNonExistence(timeout: 2))
    }

    func testHiddenTileIsOnlyVisibleInJiggleModeAndCanBeShown() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSeedHiddenTile"]
        app.launch()

        let tile = app.descendants(matching: .any)["voice-tile-11111111-1111-1111-1111-111111111111"]
        let addTile = app.descendants(matching: .any)["add-tile"]
        XCTAssertFalse(tile.exists)
        XCTAssertTrue(addTile.waitForExistence(timeout: 3))

        addTile.press(forDuration: 0.7)
        XCTAssertTrue(tile.waitForExistence(timeout: 2))
        XCTAssertEqual(tile.label, "Hidden, Supercalifragilisticexpialidocious Hello")
        tile.tap()
        XCTAssertTrue(app.navigationBars["Edit Voice Tile"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["Show"].exists)
        app.buttons["Show"].tap()
        XCTAssertTrue(app.navigationBars["Edit Voice Tile"].waitForNonExistence(timeout: 2))
        XCTAssertTrue(app.descendants(matching: .any)["jiggle-mode"].exists)
        XCTAssertEqual(tile.label, "Supercalifragilisticexpialidocious Hello")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).tap()
        XCTAssertTrue(tile.exists)
    }
}
