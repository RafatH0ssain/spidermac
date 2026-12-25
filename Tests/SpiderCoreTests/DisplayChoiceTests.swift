import XCTest
@testable import SpiderCore
@testable import SpiderMacApp

final class DisplayChoiceTests: XCTestCase {
    private func saved(_ display: Int, span: TerritorySpan = .corner, second: SecondaryColonyConfig? = nil) -> SpiderSettings {
        SpiderSettings(homeCorner: .topRight, territorySpan: span, displayIndex: display, secondaryColony: second)
    }

    func testChoosingADisplayIsFreeAndSurvivesSaving() throws {
        let data = try JSONEncoder().encode(saved(2))
        let loaded = try JSONDecoder().decode(SpiderSettings.self, from: data)
        XCTAssertEqual(loaded.effective(isPro: false, monitorCount: 3).displayIndex, 2)
    }

    func testOldSettingsStayOnTheMainDisplay() throws {
        XCTAssertEqual(try JSONDecoder().decode(SpiderSettings.self, from: Data("{}".utf8)).displayIndex, 0)
        XCTAssertEqual(try JSONDecoder().decode(SpiderSettings.self, from: Data(#"{"displayIndex": -3}"#.utf8)).displayIndex, 0)
    }

    /// Unplugging a display moves the web, plugging it back in returns it.
    func testComesBackWhenTheDisplayDoes() {
        let settings = saved(1)
        let alone = settings.effective(isPro: true, monitorCount: 1)
        XCTAssertEqual(alone.displayIndex, 0)
        var edited = alone
        edited.sizeScale = 1.3
        let kept = settings.applyingEdits(from: alone, to: edited)
        XCTAssertEqual(kept.effective(isPro: true, monitorCount: 2).displayIndex, 1)
        XCTAssertEqual(kept.sizeScale, 1.3)
    }

    func testColoniesOnTheSameDisplayGetDifferentCorners() {
        let result = saved(1, second: SecondaryColonyConfig(homeCorner: .topRight, territorySpan: .corner, displayIndex: 1)).effective(isPro: true, monitorCount: 2)
        XCTAssertEqual(result.displayIndex, 1)
        XCTAssertEqual(result.secondaryColony?.displayIndex, 1)
        XCTAssertEqual(result.secondaryColony?.homeCorner, .topLeft)
    }

    func testColoniesOnDifferentDisplaysMayShareACorner() {
        let result = saved(1, second: SecondaryColonyConfig(homeCorner: .topRight, territorySpan: .fullTop, displayIndex: 0)).effective(isPro: true, monitorCount: 2)
        XCTAssertEqual(result.secondaryColony?.homeCorner, .topRight)
        XCTAssertEqual(result.secondaryColony?.territorySpan, .fullTop)
    }

    func testAFullWebPushesTheSecondColonyToAnotherDisplay() {
        let result = saved(1, span: .fullTop, second: SecondaryColonyConfig(homeCorner: .topLeft, territorySpan: .corner, displayIndex: 1)).effective(isPro: true, monitorCount: 3)
        XCTAssertEqual(result.displayIndex, 1)
        XCTAssertEqual(result.secondaryColony?.displayIndex, 0)
        XCTAssertEqual(ColonyRules.defaultSecondaryColony(for: saved(1, span: .fullTop), monitorCount: 2)?.displayIndex, 0)
        XCTAssertEqual(ColonyRules.defaultSecondaryColony(for: saved(2), monitorCount: 3)?.displayIndex, 2)
    }

    func testADropIsForgottenWhenTheDisplayChanges() throws {
        var settings = saved(0)
        settings.stayWhereDropped = true
        let record = try XCTUnwrap(DropRecord(frame: Rect2(x: 0, y: 0, width: 9, height: 9), point: Vec2(x: 1, y: 1), colony: 0, settings: settings))
        XCTAssertTrue(record.isValid(for: settings, colony: 0))
        settings.displayIndex = 1
        XCTAssertFalse(record.isValid(for: settings, colony: 0))
    }

    // The same display can change place in the list, for example when another becomes the main one.

    func testAChosenDisplayIsRememberedByIdentity() {
        var settings = saved(1, second: SecondaryColonyConfig(homeCorner: .topLeft, displayIndex: 2)).onDisplays(["mac", "tall", "wide"])
        XCTAssertEqual(settings.displayID, "tall")
        XCTAssertEqual(settings.secondaryColony?.displayID, "wide")
        settings = settings.onDisplays(["wide", "mac", "tall"])
        XCTAssertEqual(settings.displayIndex, 2)
        XCTAssertEqual(settings.secondaryColony?.displayIndex, 0)
    }

    func testAnUnpluggedDisplayWaitsOnTheMainOne() {
        let chosen = saved(1).onDisplays(["mac", "tall", "wide"])
        let away = chosen.onDisplays(["mac", "wide"])
        XCTAssertEqual(away.displayIndex, 0, "not whichever display took its place in the list")
        XCTAssertEqual(away.onDisplays(["mac", "wide", "tall"]).displayIndex, 2)
    }

    func testNeverHavingChosenMeansTheMainDisplay() {
        let settings = saved(0).onDisplays(["mac", "wide"])
        XCTAssertNil(settings.displayID)
        XCTAssertEqual(settings.onDisplays(["wide", "mac"]).displayIndex, 0)
        XCTAssertEqual(saved(1).onDisplays([]), saved(1), "nothing connected yet")
    }

    func testTheIdentitySurvivesSavingAndEdits() throws {
        let chosen = saved(1).onDisplays(["mac", "tall"])
        let loaded = try JSONDecoder().decode(SpiderSettings.self, from: JSONEncoder().encode(chosen))
        XCTAssertEqual(loaded.displayID, "tall")
        let running = loaded.onDisplays(["mac"]).effective(isPro: true, monitorCount: 1)
        var edited = running
        edited.sizeScale = 1.2
        XCTAssertEqual(loaded.applyingEdits(from: running, to: edited).displayID, "tall")
    }

    func testADropSurvivesItsDisplayMovingInTheList() throws {
        var settings = saved(1).onDisplays(["mac", "tall"])
        settings.stayWhereDropped = true
        let record = try XCTUnwrap(DropRecord(frame: Rect2(x: 0, y: 0, width: 9, height: 9), point: Vec2(x: 1, y: 1), colony: 0, settings: settings))
        XCTAssertTrue(record.isValid(for: settings.onDisplays(["tall", "mac"]), colony: 0))
        var moved = settings
        moved.displayIndex = 0
        moved.displayID = "mac"
        XCTAssertFalse(record.isValid(for: moved, colony: 0))
    }

    @MainActor
    func testPickingADisplayInTheMenuPinsIt() {
        let model = SpiderAppViewModel(settings: SpiderSettings(), stats: SpiderStats(), displayIDs: ["mac", "tall"], isPro: false)
        model.setActiveDisplayIndex(1)
        XCTAssertEqual(model.saved.displayID, "tall")
        model.updateDisplays(["tall", "mac"])
        XCTAssertEqual(model.settings.displayIndex, 0)
        var asked: [Int] = []
        model.onBringHome = { asked.append($0) }
        model.setActiveDisplayIndex(0)
        XCTAssertEqual(asked, [0], "picking the display it already has brings a dropped web back")
    }

    /// A drop belongs to the display it was made on, wherever that display sits now.
    func testADropFollowsItsDisplay() throws {
        var settings = saved(0)
        settings.stayWhereDropped = true
        let made = try XCTUnwrap(DropRecord(frame: Rect2(x: 500, y: 300, width: 400, height: 400), point: Vec2(x: 200, y: 200), screenID: "mac", screenOrigin: Vec2(x: 0, y: 0), colony: 0, settings: settings))
        let record = try JSONDecoder().decode(DropRecord.self, from: JSONEncoder().encode(made))
        XCTAssertEqual(record.frame(on: ["mac": Vec2(x: 0, y: 0)]), Rect2(x: 500, y: 300, width: 400, height: 400))
        XCTAssertEqual(record.frame(on: ["wide": Vec2(x: 0, y: 0), "mac": Vec2(x: 2560, y: -100)]), Rect2(x: 3060, y: 200, width: 400, height: 400))
        XCTAssertNil(record.frame(on: ["wide": Vec2(x: 0, y: 0)]), "it waits for its own display")
    }
}
