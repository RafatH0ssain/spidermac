import XCTest
@testable import SpiderCore

/// Questions come once, at a good moment, or not at all.
final class AskingTests: XCTestCase {
    func testKeepingHerIsAskedAfterThreeCatchesAndTenMinutes() {
        let start = Date(timeIntervalSince1970: 0)
        func due(_ caught: Int, _ minutes: Double, answered: Bool = false, atLogin: Bool = false) -> Bool {
            Asking.toKeepHer(caught: caught, since: start, now: start + minutes * 60, asked: answered, opensAtLogin: atLogin)
        }
        XCTAssertFalse(due(2, 60))
        XCTAssertFalse(due(5, 9), "too soon to have settled in")
        XCTAssertTrue(due(3, 10))
        XCTAssertFalse(due(30, 60, answered: true))
        XCTAssertFalse(due(30, 60, atLogin: true))
        XCTAssertFalse(Asking.toKeepHer(caught: 30, since: nil, now: start, asked: false, opensAtLogin: false))
    }

    func testARatingIsAskedForOnceAfterThreeDaysAndTenCatches() {
        let start = Date(timeIntervalSince1970: 0), day = 86_400.0
        XCTAssertFalse(Asking.forRating(caught: 9, since: start, now: start + 9 * day, asked: false))
        XCTAssertFalse(Asking.forRating(caught: 50, since: start, now: start + 2.9 * day, asked: false))
        XCTAssertTrue(Asking.forRating(caught: 10, since: start, now: start + 3 * day, asked: false))
        XCTAssertFalse(Asking.forRating(caught: 50, since: start, now: start + 30 * day, asked: true))
        XCTAssertFalse(Asking.forRating(caught: 50, since: nil, now: start + 30 * day, asked: false))
    }
}
