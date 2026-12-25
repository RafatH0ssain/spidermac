import XCTest
@testable import SpiderCore

/// How often bugs drop by on their own.
final class BugVisitTests: XCTestCase {
    /// New bugs in each of the given minutes.
    private func visits(minutes: Int, lively: Double = 0, _ settings: SpiderSettings = SpiderSettings()) -> [Int] {
        var bugs = BugSystem(), web = WebSystem(), counts: [Int] = [], seen: Set<Int> = []
        bugs.livelyTimeLeft = lively
        for _ in 0..<minutes {
            let before = seen.count
            for _ in 0..<1800 {
                _ = bugs.step(dt: 1.0 / 30.0, bounds: Rect2(x: 0, y: 0, width: 400, height: 400), settings: settings, web: &web)
                seen.formUnion(bugs.bugs.map(\.id))
            }
            counts.append(seen.count - before)
        }
        return counts
    }

    func testABugVisitsAboutOnceAMinuteByDefault() {
        XCTAssertEqual(SpiderSettings().ambientBugInterval, 60)
        XCTAssertEqual(visits(minutes: 6).dropFirst().reduce(0, +), 5, accuracy: 1)
    }

    func testTheFirstMinutesAreLivelyAndThenItCalmsDown() {
        let counts = visits(minutes: 10, lively: 240)
        XCTAssertGreaterThanOrEqual(counts[0..<4].reduce(0, +), 9)
        XCTAssertLessThanOrEqual(counts[5...].reduce(0, +), 6)
    }

    func testAChosenIntervalIsKeptFromTheStart() {
        XCTAssertLessThanOrEqual(visits(minutes: 4, lively: 240, SpiderSettings(ambientBugInterval: 120)).reduce(0, +), 3)
    }

    func testSavedIntervalsStayAsTheyWere() throws {
        let saved = try JSONEncoder().encode(SpiderSettings(ambientBugInterval: 25))
        XCTAssertEqual(try JSONDecoder().decode(SpiderSettings.self, from: saved).ambientBugInterval, 25)
    }
}
