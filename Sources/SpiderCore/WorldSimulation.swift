import Foundation

public struct WorldSimulation: Sendable {
    public var bounds: Rect2
    public var settings: SpiderSettings
    public var stats: SpiderStats
    public var web: WebSystem
    public var spider: SpiderAgent
    public var bugs: BugSystem

    public private(set) var cursorPosition: Vec2
    public private(set) var prevCursorPosition: Vec2
    public private(set) var cursorSpeed: Double = 0
    public private(set) var elapsedTime: Double = 0

    public init(
        bounds: Rect2,
        settings: SpiderSettings = SpiderSettings(),
        stats: SpiderStats = SpiderStats(),
        prebuildWebFraction: Double = 0.25
    ) {
        self.bounds = bounds
        self.settings = settings
        self.stats = stats
        self.web = WebSystem()
        self.web.generateLayout(
            in: bounds,
            corner: settings.homeCorner,
            territorySpan: settings.territorySpan,
            species: settings.species,
            sizeScale: settings.sizeScale,
            prebuildFraction: prebuildWebFraction
        )
        let startHeading = settings.homeCorner.inwardDiagonal.angle
        self.spider = SpiderAgent(position: self.web.hubPosition, heading: startHeading)
        self.spider.ik.reset(
            bodyPosition: self.web.hubPosition,
            heading: startHeading,
            species: settings.species,
            sizeScale: settings.sizeScale
        )
        self.bugs = BugSystem()
        self.cursorPosition = Vec2(x: -9999, y: -9999)
        self.prevCursorPosition = self.cursorPosition
    }

    public mutating func resize(bounds newBounds: Rect2) {
        guard newBounds != bounds, newBounds.width > 80, newBounds.height > 80 else { return }
        bounds = newBounds
        rebuildWeb(prebuildFraction: 0.25)
    }

    public mutating func applySettings(_ newSettings: SpiderSettings) {
        let needsLayoutRebuild =
            newSettings.homeCorner != settings.homeCorner ||
            newSettings.species != settings.species ||
            newSettings.territorySpan != settings.territorySpan ||
            abs(newSettings.sizeScale - settings.sizeScale) > 0.01

        settings = newSettings
        if needsLayoutRebuild {
            rebuildWeb(prebuildFraction: 0.25)
        }
    }

    public mutating func setWebFill(_ fraction: Double) {
        web.setBuiltFraction(fraction)
        if fraction <= 0.01 {
            spider.activity = .perched
        }
    }

    public mutating func rebuildWeb(prebuildFraction: Double = 0.0) {
        web.generateLayout(
            in: bounds,
            corner: settings.homeCorner,
            territorySpan: settings.territorySpan,
            species: settings.species,
            sizeScale: settings.sizeScale,
            prebuildFraction: prebuildFraction
        )
        let heading = settings.homeCorner.inwardDiagonal.angle
        spider = SpiderAgent(position: web.hubPosition, heading: heading)
        spider.ik.reset(
            bodyPosition: web.hubPosition,
            heading: heading,
            species: settings.species,
            sizeScale: settings.sizeScale
        )
    }

    public mutating func clearWeb() {
        web.clearAllStrands()
        spider.activity = .perched
    }

    @discardableResult
    public mutating func spawnBug(kind: BugKind? = nil) -> DesktopBug {
        bugs.spawnBug(in: bounds, corner: settings.homeCorner, webHub: web.hubPosition, kind: kind)
    }

    public mutating func updateCursor(to newPosition: Vec2, dt: Double) {
        if prevCursorPosition.x < -5000 {
            prevCursorPosition = newPosition
            cursorPosition = newPosition
            cursorSpeed = 0
            return
        }
        prevCursorPosition = cursorPosition
        cursorPosition = newPosition
        let safeDt = max(1.0 / 240.0, dt)
        let instantSpeed = cursorPosition.distance(to: prevCursorPosition) / safeDt
        cursorSpeed = Math2D.lerp(cursorSpeed, instantSpeed, t: 0.45)
    }

    public func isCursorOverSpider(_ point: Vec2) -> Bool {
        let hitRadius = 26.0 * settings.sizeScale
        return point.distance(to: spider.position) <= hitRadius
    }

    public mutating func beginSpiderDrag(at point: Vec2) {
        spider.beginDangle(at: point, anchor: web.hubPosition)
    }

    public mutating func updateSpiderDrag(to point: Vec2, dt: Double = 1.0 / 60.0) {
        spider.updateDangle(to: point, dt: dt)
    }

    public mutating func endSpiderDrag() {
        spider.releaseDangle()
    }

    public var needsActiveRendering: Bool {
        if settings.isHidden || settings.isPaused { return false }
        if spider.isMoving { return true }
        if !bugs.bugs.isEmpty { return true }
        if web.kineticEnergy > 0.03 { return true }
        if !web.danglingThreads.isEmpty { return true }
        if web.nextStrandToBuild() != nil || web.nextStrandToRepair() != nil { return true }
        if cursorPosition.distance(to: spider.position) < max(web.webRadius * 1.45, 220) && cursorSpeed > 4.0 {
            return true
        }
        return false
    }

    public mutating func step(dt: Double) {
        guard !settings.isHidden else { return }
        let clampedDt = Math2D.clamp(dt, min: 1.0 / 240.0, max: 1.0 / 20.0)
        elapsedTime += clampedDt

        var vibrations = web.interactWithCursor(
            from: prevCursorPosition,
            to: cursorPosition,
            speed: cursorSpeed
        )
        prevCursorPosition = cursorPosition
        cursorSpeed *= 0.86

        let bugVibrations = bugs.step(dt: clampedDt, bounds: bounds, settings: settings, web: &web)
        vibrations.append(contentsOf: bugVibrations)

        web.step(dt: clampedDt)

        spider.step(
            dt: clampedDt,
            bounds: bounds,
            cursor: cursorPosition,
            cursorSpeed: cursorSpeed,
            vibrations: vibrations,
            settings: settings,
            web: &web,
            bugs: &bugs,
            stats: &stats
        )
    }
}
