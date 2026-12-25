import AVFoundation
import XCTest
@testable import SpiderCore
@testable import SpiderMacApp

@MainActor
final class ShowOffTests: XCTestCase {
    func testTheClipIsAnUprightVideoThatPlays() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("showoff-test.mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        var last = 0.0
        try await ShowOffClip.write(ShowOffScene(slot: .builtIn(.jumpingSpider), name: "Gerald", settings: SpiderSettings()), to: url, seconds: 1) { last = $0 }
        let asset = AVURLAsset(url: url), track = try await asset.loadTracks(withMediaType: .video).first
        let size = try await XCTUnwrap(track).load(.naturalSize), length = try await asset.load(.duration).seconds
        XCTAssertEqual(size, ShowOffScene.size)
        XCTAssertEqual(length, 1, accuracy: 0.1)
        XCTAssertEqual(last, 1)
    }

    func testAFailedClipSaysSoAndLeavesNothingBehind() async {
        let url = URL(fileURLWithPath: "/nowhere/at/all.mp4")
        do {
            try await ShowOffClip.write(ShowOffScene(slot: .builtIn(.jumpingSpider), name: "", settings: SpiderSettings()), to: url, seconds: 0.1)
            XCTFail("should have thrown")
        } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testAnEmptyNameFallsBackToHerOwn() {
        let settings = SpiderSettings.firstRun
        XCTAssertEqual(ShowOffScene(slot: settings.activeRoster[0], name: "  ", settings: settings).name, "Copper")
        XCTAssertEqual(ShowOffScene(slot: .builtIn(.orbWeaver), name: "", settings: settings).name, "Ruby")
        XCTAssertEqual(ShowOffScene(slot: .builtIn(.orbWeaver), name: " Gerald ", settings: settings).name, "Gerald")
    }
}
