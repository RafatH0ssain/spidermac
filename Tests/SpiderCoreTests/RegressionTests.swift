import XCTest
import AppKit
@testable import SpiderCore
@testable import SpiderMacApp

/// One test per problem found in the independent review of 25 December 2026.
final class ReviewFindingsTests: XCTestCase {
    private let corner = Rect2(x: 0, y: 0, width: 400, height: 400)

    /// Runs time the way the app does: full steps while something moves, idle time otherwise.
    private func run(_ sim: inout WorldSimulation, seconds: Double) {
        var t = 0.0
        while t < seconds {
            if sim.needsActiveRendering { sim.advance(dt: 1.0 / 36); t += 1.0 / 36 } else { sim.advanceIdleTime(dt: 0.2); t += 0.2 }
        }
    }

    func testCraneFadesFullyBeforeSheRests() throws {
        let crane = try XCTUnwrap(CustomSpiderPreset.curatedAlternates(for: .suitSpider).first { $0.name == "Crane" })
        let settings = SpiderSettings(activeRoster: [.custom(crane.id)], windowEdgeWebbing: false, ambientBugsEnabled: false)
        for _ in 0..<6 {
            var sim = WorldSimulation(bounds: corner, settings: settings, prebuildWebFraction: 1)
            var resting: [Double] = []
            for _ in 0..<40 {
                run(&sim, seconds: 0.5)
                if !sim.needsActiveRendering, case .perched = sim.spider.activity { resting.append(sim.spider.cloakAlpha) }
            }
            XCTAssertFalse(resting.isEmpty, "she never goes idle")
            XCTAssertLessThan(resting.max() ?? 1, 0.40, "she stopped fading halfway")
        }
    }

    func testAWebWithNobodyToFinishItIsComplete() {
        var empty = SpiderSettings(activeRoster: [], ambientBugsEnabled: false)
        var sim = WorldSimulation(bounds: corner, settings: empty)
        XCTAssertEqual(sim.web.builtFraction, 1, accuracy: 0.001, "at launch")
        empty.homeCorner = .topLeft
        sim.applySettings(empty)
        XCTAssertEqual(sim.web.builtFraction, 1, accuracy: 0.001, "after changing corner")
        sim.resize(bounds: Rect2(x: 0, y: 0, width: 390, height: 390))
        XCTAssertEqual(sim.web.builtFraction, 1, accuracy: 0.001, "after a display change")
    }

    func testAWebAlongTheTopStartsFinished() {
        var settings = SpiderSettings(activeRoster: [.builtIn(.orbWeaver)], territorySpan: .halfTop, ambientBugsEnabled: false)
        var sim = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 800, height: 380), settings: settings)
        XCTAssertEqual(sim.web.builtFraction, 1, accuracy: 0.001, "at launch")
        settings.homeCorner = .topLeft
        sim.applySettings(settings)
        XCTAssertEqual(sim.web.builtFraction, 1, accuracy: 0.001, "after changing corner")
        settings.territorySpan = .corner
        XCTAssertEqual(WorldSimulation(bounds: corner, settings: settings).web.builtFraction, 0.75, accuracy: 0.02, "she still finishes a corner web herself")
    }

    func testTarantulasRespectReduceMotionAroundEachOther() {
        let settings = SpiderSettings(activeRoster: Array(repeating: .builtIn(.tarantula), count: 3), windowEdgeWebbing: false, ambientBugsEnabled: false)
        var sim = WorldSimulation(bounds: corner, settings: settings, prebuildWebFraction: 1)
        sim.reduceMotion = true
        for _ in 0..<(36 * 120) {
            sim.advance(dt: 1.0 / 36)
            XCTAssertTrue(sim.spider.hairPuffs.isEmpty && sim.companions.allSatisfy { $0.agent.hairPuffs.isEmpty })
        }
    }

    func testOneSwipeIsOnePuff() {
        let settings = SpiderSettings(activeRoster: [.builtIn(.tarantula)], windowEdgeWebbing: false, ambientBugsEnabled: false)
        var sim = WorldSimulation(bounds: corner, settings: settings, prebuildWebFraction: 1)
        run(&sim, seconds: 2)
        let home = sim.spider.position
        var most = 0
        for frame in 0..<9 {
            sim.updateCursor(to: home + Vec2(x: Double(frame) * 45 - 180, y: 6), dt: 1.0 / 36)
            sim.advance(dt: 1.0 / 36)
            most = max(most, sim.spider.hairPuffs.count)
        }
        XCTAssertEqual(most, 1)
    }

    @MainActor
    func testDeletingTheSecondWebsOnlySpiderLeavesOne() {
        let mine = CustomSpiderPreset(name: "Mine", behaviorSpecies: .orbWeaver)
        var settings = SpiderSettings(customSpiders: [mine], activeRoster: [.builtIn(.orbWeaver)])
        settings.secondaryColony = SecondaryColonyConfig(activeRoster: [.custom(mine.id)])
        let model = SpiderAppViewModel(settings: settings, stats: SpiderStats(), monitorCount: 1, isPro: true)
        model.deleteCustomSpider(id: mine.id)
        XCTAssertEqual(model.saved.secondaryColony?.activeRoster, [.builtIn(.orbWeaver)])
    }

    @MainActor
    func testPickingTheSameCornerAsksForTheWebBack() {
        let model = SpiderAppViewModel(settings: SpiderSettings(), stats: SpiderStats(), monitorCount: 1, isPro: true)
        var asked: [Int] = []
        model.onBringHome = { asked.append($0) }
        model.setActiveCorner(model.activeHomeCorner)
        XCTAssertEqual(asked, [0])
        model.setActiveCorner(.bottomLeft)
        XCTAssertEqual(asked, [0], "a new corner moves the web by itself")
    }

    /// Nothing is drawn right up to the edge, where it would look cut off.
    @MainActor
    func testEveryPixelPortraitFits() throws {
        for species in SpiderSpecies.allCases {
            for custom in [nil] + CustomSpiderPreset.curatedAlternates(for: species).map(Optional.some) {
                let image = try XCTUnwrap(SpiderMiniIcon.portrait(species: species, custom: custom, lowRes: true, closeUp: false, dark: false))
                let side = image.width
                var pixels = [UInt8](repeating: 0, count: side * side * 4)
                let ctx = try XCTUnwrap(CGContext(data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
                var edge: [Int] = []
                for i in 0..<side {
                    let row = i * side
                    edge += [i, row, side * side - side + i, row + side - 1]
                }
                XCTAssertFalse(edge.contains { pixels[$0 * 4 + 3] > 40 }, "\(custom?.name ?? species.classicVariantName) is cut off")
            }
        }
    }

    @MainActor
    func testPixelModeShowsTheSpidersImage() throws {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 40, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        let png = try XCTUnwrap(NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:]))
        var preset = CustomSpiderPreset(name: "Pink square", behaviorSpecies: .orbWeaver)
        preset.spritePNGData = png
        let image = try XCTUnwrap(SpiderMiniIcon.portrait(species: .orbWeaver, custom: preset, lowRes: true, closeUp: false, dark: false))
        let middle = try XCTUnwrap(NSBitmapImageRep(cgImage: image).colorAt(x: image.width / 2, y: image.height / 2)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(middle.redComponent, 0.9)
        XCTAssertGreaterThan(middle.blueComponent, 0.9)
        XCTAssertLessThan(middle.greenComponent, 0.35)
    }

    /// A customer's webs must not start out as the free ones.
    @MainActor
    func testProIsRememberedUntilStoreKitAnswers() async throws {
        let name = "spidermac.tests.\(UUID().uuidString)", memory = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { memory.removePersistentDomain(forName: name) }
        XCTAssertFalse(ProStoreManager(memory: memory).isPro)
        memory.set(true, forKey: "spidermac.wasPro")
        let store = ProStoreManager(memory: memory)
        XCTAssertTrue(store.isPro, "from the first frame")
        await store.refreshEntitlements()
        XCTAssertFalse(store.isPro, "nothing was really bought, and StoreKit has the last word")
        XCTAssertFalse(memory.bool(forKey: "spidermac.wasPro"))
    }
}
