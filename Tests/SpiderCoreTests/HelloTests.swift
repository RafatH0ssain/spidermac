import XCTest
@testable import SpiderCore

/// The wave is what people download her for, so it has to be easy to get.
final class HelloTests: XCTestCase {
    private let fps = 36.0, far = Vec2(x: 20, y: 20), nobody = Vec2(x: -900, y: -900)

    private func world(_ settings: SpiderSettings = .firstRun) -> WorldSimulation {
        WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 400, height: 400), settings: settings)
    }
    private func isWaving(_ sim: WorldSimulation) -> Bool {
        if case .waving = sim.spider.activity { return true }
        return false
    }
    /// Counts separate waves.
    private func waves(_ sim: inout WorldSimulation, seconds: Double, pointer: (Double) -> Vec2) -> Int {
        var count = 0, was = isWaving(sim)
        for f in 0..<Int(seconds * fps) {
            sim.updateCursor(to: pointer(Double(f) / fps), dt: 1 / fps)
            if sim.needsActiveRendering { sim.advance(dt: 1 / fps) } else { sim.advanceIdleTime(dt: 1 / fps) }
            let now = isWaving(sim); if now && !was { count += 1 }; was = now
        }
        return count
    }

    func testSheWavesAtAPointerThatRestsNearHer() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        for gap in [20.0, 45] {
            var greeted = 0
            for run in 0..<12 {
                var sim = world(settings); _ = waves(&sim, seconds: 4 + Double(run) * 1.7) { _ in far }
                let toward = far - sim.spider.position, goal = sim.spider.position + toward * (gap / toward.length)
                if waves(&sim, seconds: 6, pointer: { Vec2.lerp(self.far, goal, t: min(1, $0 / 1.2)) }) > 0 { greeted += 1 }
            }
            XCTAssertGreaterThanOrEqual(greeted, 9, "pointer \(gap) points away")
        }
    }

    /// The app looks 36 times a second while something moves, 30 with the pointer on her, 5 at rest.
    private func liveStep(_ sim: inout WorldSimulation, pointer: Vec2) -> Double {
        let isBusy = sim.needsActiveRendering
        let dt = isBusy ? 1 / 36.0 : sim.isCursorOverDraggable(sim.cursorPosition) ? 1 / 30.0 : 0.2
        sim.updateCursor(to: pointer, dt: dt)
        if sim.needsActiveRendering { sim.advance(dt: dt) } else { sim.advanceIdleTime(dt: dt) }
        return dt
    }

    func testSheWavesAtRealHandsAtRealFrameRates() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        var greeted = 0, tries = 0
        for approach in [0.4, 0.6, 0.9, 1.3] { for gap in [30.0, 60] { for run in 0..<6 {
            var sim = world(settings), t = 0.0, waved = false
            while t < [5.0, 15, 30, 70, 85, 100][run] { t += liveStep(&sim, pointer: far) }
            let toward = far - sim.spider.position, goal = sim.spider.position + toward * (gap / toward.length)
            t = 0
            while t < 9 {
                let left = 1 - min(1, t / approach)
                t += liveStep(&sim, pointer: Vec2.lerp(goal, far, t: left * left * left))
                if isWaving(sim) { waved = true }
            }
            tries += 1; if waved { greeted += 1 }
        } } }
        XCTAssertGreaterThanOrEqual(Double(greeted) / Double(tries), 0.8, "\(greeted) of \(tries)")
    }

    func testAPointerThatComesBackIsGreetedAgain() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        var sim = world(settings), t = 0.0, greeted = 0; while t < 70 { t += liveStep(&sim, pointer: far) }
        for _ in 0..<5 {
            let toward = far - sim.spider.position, goal = sim.spider.position + toward * (35 / toward.length); var waved = false; t = 0
            while t < 9 { t += liveStep(&sim, pointer: Vec2.lerp(self.far, goal, t: min(1, t))); if isWaving(sim) { waved = true } }
            if waved { greeted += 1 }
            t = 0; while t < 30 { t += liveStep(&sim, pointer: Vec2(x: -400, y: -400)) }
        }
        XCTAssertGreaterThanOrEqual(greeted, 3)
    }

    func testAParkedPointerLetsTheAppRest() {
        for (gap, curiosity) in [(50.0, 0.6), (120, 0.6), (120, 0)] {
            var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false; settings.curiosity = curiosity
            var sim = world(settings), t = 0.0; while t < 70 { t += liveStep(&sim, pointer: far) }
            let toward = far - sim.spider.position, spot = sim.spider.position + toward * (gap / toward.length); var busy = 0.0; t = 0
            while t < 600 { let dt = liveStep(&sim, pointer: spot); t += dt; if dt < 0.03 { busy += dt } }
            XCTAssertLessThan(busy / t, 0.12, "\(gap) points away, curiosity \(curiosity)")
        }
    }

    func testAPointerLeftThereIsNotGreetedOverAndOver() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        var sim = world(settings); _ = waves(&sim, seconds: 20) { _ in far }
        let spot = sim.spider.position + Vec2(x: -30, y: -15)
        XCTAssertLessThanOrEqual(waves(&sim, seconds: 60) { _ in spot }, 6)
    }

    func testJumpingSpidersWaveOnTheirOwnNowAndThen() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        var sim = world(settings)
        let count = waves(&sim, seconds: 900) { _ in nobody }
        XCTAssertGreaterThanOrEqual(count, 2); XCTAssertLessThanOrEqual(count, 7)
        var widow = world(SpiderSettings(activeRoster: [.builtIn(.orbWeaver)], ambientBugsEnabled: false))
        XCTAssertEqual(waves(&widow, seconds: 300) { _ in nobody }, 0)
    }

    func testReduceMotionStopsHerWavingOnHerOwn() {
        var settings = SpiderSettings.firstRun; settings.ambientBugsEnabled = false
        var sim = world(settings); sim.reduceMotion = true
        XCTAssertEqual(waves(&sim, seconds: 500) { _ in nobody }, 0)
    }

    func testTheFirstThingSheDoesIsWalkOutAndWave() {
        for _ in 0..<8 {
            var sim = world(); sim.makeEntrance()
            XCTAssertGreaterThan(sim.spider.position.distance(to: sim.web.hubPosition), 30, "she comes from the edge")
            XCTAssertEqual(waves(&sim, seconds: 1.5) { _ in far }, 0, "not before she has come out")
            XCTAssertGreaterThanOrEqual(waves(&sim, seconds: 6.5) { _ in far }, 1)
        }
    }

    func testANewSpiderStartsBigEnoughToNotice() {
        XCTAssertEqual(SpiderSettings.firstRun.sizeScale, 1.4)
        XCTAssertEqual(SpiderSettings().sizeScale, 1, "saved and other settings keep their size")
    }
}
