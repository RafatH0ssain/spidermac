import XCTest
@testable import SpiderCore

/// Sizes measured on a 1470x956 MacBook with a 32pt notch.
final class FullscreenRuleTests: XCTestCase {
    private func check(_ width: Double, _ height: Double, screen: (Double, Double) = (1470, 956), notch: Double = 32, desktop: Bool, front: Bool = true) -> Bool {
        FullscreenRule.isFullscreen(
            windowWidth: width, windowHeight: height,
            screenWidth: screen.0, screenHeight: screen.1,
            notchInset: notch, desktopVisible: desktop, isFrontApp: front
        )
    }

    func testNativeFullscreenBelowNotch() {
        XCTAssertTrue(check(1470, 923, desktop: false))
    }

    func testMaximizedWindowOnNotchedScreenIsNotFullscreen() {
        XCTAssertFalse(check(1470, 924, desktop: true))
    }

    func testWindowCoveringTheWholeScreenIsFullscreenEvenOverTheDesktop() {
        XCTAssertTrue(check(1470, 956, desktop: true))
        XCTAssertTrue(check(1920, 1080, screen: (1920, 1080), notch: 0, desktop: true))
    }

    func testMaximizedWindowOnPlainDisplayIsNotFullscreen() {
        XCTAssertFalse(check(1920, 1050, screen: (1920, 1080), notch: 0, desktop: true))
        XCTAssertFalse(check(1920, 1050, screen: (1920, 1080), notch: 0, desktop: false))
    }

    func testFullscreenVideoStaysFullscreenWhileAnotherAppIsInFront() {
        XCTAssertTrue(check(1920, 1080, screen: (1920, 1080), notch: 0, desktop: false, front: false))
        XCTAssertTrue(check(1470, 923, desktop: false, front: false))
    }

    func testBackgroundWindowOverTheDesktopIsNotFullscreen() {
        XCTAssertFalse(check(1470, 956, desktop: true, front: false))
    }

    func testSplitViewIsNotFullscreen() {
        XCTAssertFalse(check(735, 923, desktop: false))
    }
}
