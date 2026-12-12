import AppKit
import CoreGraphics
import SpiderCore

enum SpiderRenderer {
    private static let gnatBodyColor = CGColor(srgbRed: 0.14, green: 0.14, blue: 0.16, alpha: 0.92)
    private static let gnatWingColor = CGColor(srgbRed: 0.88, green: 0.92, blue: 0.98, alpha: 0.52)
    private static let venomTrailColor = CGColor(srgbRed: 0.22, green: 0.96, blue: 0.56, alpha: 0.55)
    private static let venomGlowColor = CGColor(srgbRed: 0.30, green: 1.0, blue: 0.62, alpha: 0.30)
    private static let venomCoreColor = CGColor(srgbRed: 0.65, green: 1.0, blue: 0.78, alpha: 0.96)
    private static let inkRippleDarkBase = CGColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 1.0)
    private static let inkRippleLightBase = CGColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: 1.0)
    private static let silkHaloColor = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1.0)
    @MainActor private static let fireflyGradient: CGGradient = {
        let colors = [
            CGColor(srgbRed: 1.0, green: 0.88, blue: 0.30, alpha: 0.90),
            CGColor(srgbRed: 1.0, green: 0.88, blue: 0.30, alpha: 0.0)
        ] as CFArray
        return CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors, locations: [0.0, 1.0])!
    }()

    private static let orbWeaverFemur = CGColor(srgbRed: 0.10, green: 0.07, blue: 0.05, alpha: 0.98)
    private static let orbWeaverTibia = CGColor(srgbRed: 0.07, green: 0.05, blue: 0.04, alpha: 0.98)
    private static let orbWeaverTarsus = CGColor(srgbRed: 0.04, green: 0.03, blue: 0.02, alpha: 0.95)
    private static let orbWeaverJoint = CGColor(srgbRed: 0.46, green: 0.32, blue: 0.17, alpha: 0.92)
    private static let jumpingFemur = CGColor(srgbRed: 0.05, green: 0.07, blue: 0.09, alpha: 0.99)
    private static let jumpingTibia = CGColor(srgbRed: 0.08, green: 0.12, blue: 0.15, alpha: 0.99)
    private static let jumpingTarsus = CGColor(srgbRed: 0.04, green: 0.06, blue: 0.07, alpha: 0.98)
    private static let jumpingJoint = CGColor(srgbRed: 0.08, green: 0.42, blue: 0.39, alpha: 0.92)
    private static let legInkDark = CGColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 0.95)
    private static let legInkLight = CGColor(srgbRed: 0.07, green: 0.08, blue: 0.10, alpha: 0.95)
    private static let radioactiveFemur = CGColor(srgbRed: 0.05, green: 0.17, blue: 0.48, alpha: 0.99)
    private static let radioactiveTibia = CGColor(srgbRed: 0.74, green: 0.08, blue: 0.14, alpha: 0.99)
    private static let radioactiveTarsus = CGColor(srgbRed: 0.04, green: 0.11, blue: 0.32, alpha: 0.98)
    private static let radioactiveJoint = CGColor(srgbRed: 0.22, green: 0.76, blue: 0.98, alpha: 0.95)
    private static let suitFemur = CGColor(srgbRed: 0.86, green: 0.10, blue: 0.16, alpha: 0.99)
    private static let suitTibia = CGColor(srgbRed: 0.09, green: 0.29, blue: 0.77, alpha: 0.99)
    private static let suitTarsus = CGColor(srgbRed: 0.86, green: 0.10, blue: 0.16, alpha: 0.99)
    private static let suitJoint = CGColor(srgbRed: 0.07, green: 0.07, blue: 0.09, alpha: 0.95)

    @MainActor static func render(
        simulation sim: WorldSimulation,
        in ctx: CGContext,
        isDarkMode: Bool
    ) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Ink Minimal smooth calm-dimming alpha
        if sim.spider.calmOpacity < 0.99 {
            ctx.setAlpha(CGFloat(sim.spider.calmOpacity))
        }

        // 1. Organic catenary curved web + stabilimentum + cached cocoons
        renderWeb(simulation: sim, in: ctx, isDarkMode: isDarkMode)

        renderLive(simulation: sim, in: ctx, isDarkMode: isDarkMode)
    }

    @MainActor static func renderWeb(
        simulation sim: WorldSimulation,
        in ctx: CGContext,
        isDarkMode: Bool
    ) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        drawWeb(sim: sim, in: ctx, isDarkMode: isDarkMode)
        ctx.restoreGState()
    }

    @MainActor static func renderLive(
        simulation sim: WorldSimulation,
        in ctx: CGContext,
        isDarkMode: Bool
    ) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Actively vibrating/glowing silk remains above the rasterized calm web.
        drawLiveWeb(sim: sim, in: ctx, isDarkMode: isDarkMode)

        // 2. Live silk dragline & travel thread for primary + companion spiders
        if let anchor = sim.spider.draglineAnchor {
            drawSilkLine(from: anchor, to: sim.spider.position, sim: sim, isDarkMode: isDarkMode, in: ctx)
        }
        if let zipEnd = sim.spider.webZipLineEnd {
            drawSilkLine(from: sim.spider.position, to: zipEnd, sim: sim, isDarkMode: isDarkMode, in: ctx)
        }
        for comp in sim.companions {
            if let anchor = comp.agent.draglineAnchor {
                drawSilkLine(from: anchor, to: comp.agent.position, sim: sim, isDarkMode: isDarkMode, in: ctx)
            }
            if let zipEnd = comp.agent.webZipLineEnd {
                drawSilkLine(from: comp.agent.position, to: zipEnd, sim: sim, isDarkMode: isDarkMode, in: ctx)
            }
        }

        // 3. Ambient / trapped / wrapped bugs
        drawBugs(sim: sim, in: ctx)

        // 4. Venom projectiles/splatters & Ink ripples (primary + companions) + Firefly Lure
        drawVenom(agent: sim.spider, in: ctx)
        drawInkRipples(agent: sim.spider, in: ctx, isDarkMode: isDarkMode)
        for comp in sim.companions {
            drawVenom(agent: comp.agent, in: ctx)
            drawInkRipples(agent: comp.agent, in: ctx, isDarkMode: isDarkMode)
        }
        if sim.isLureActive && sim.bounds.contains(sim.cursorPosition) {
            drawFireflyLure(at: sim.cursorPosition, time: sim.elapsedTime, in: ctx)
        }

        // 5. Render companion spiders (Colony Mode) and the primary spider (built-in and custom presets).
        for companion in sim.companions {
            let customPreset = companion.customId.flatMap { CustomSpiderPreset.resolve(id: $0, in: sim.settings.customSpiders) }
            drawSpider(
                agent: companion.agent,
                species: companion.species,
                custom: customPreset,
                scale: sim.settings.sizeScale * companion.agent.scaleMultiplier,
                elapsedTime: sim.elapsedTime,
                in: ctx,
                isDarkMode: isDarkMode
            )
        }
        let primaryCustom = sim.primaryCustomId.flatMap { CustomSpiderPreset.resolve(id: $0, in: sim.settings.customSpiders) }
        drawSpider(
            agent: sim.spider,
            species: sim.settings.species,
            custom: primaryCustom,
            scale: sim.settings.sizeScale,
            elapsedTime: sim.elapsedTime,
            in: ctx,
            isDarkMode: isDarkMode
        )

        ctx.restoreGState()
    }

    struct WebSnapshot {
        private var nodePositions: [Vec2] = []
        private var staticStrands: [Bool] = []
        private var tetherPoints: [Vec2] = []
        private var cocoonPositions: [Vec2] = []
        private var moltPositions: [Vec2] = []
        private var nodeCount = -1
        private var strandCount = -1
        private var cocoonCount = -1
        private var moltCount = -1
        private var tetherCount = -1
        private var webOpacity = -1.0
        private var silkTint: SilkTint?
        private var species: SpiderSpecies?
        private var homeCorner: HomeCorner?
        private var darkMode = false
        private var size = CGSize.zero
        private var scale: CGFloat = 0
        private var lastRasterTime: CFTimeInterval = 0

        mutating func needsRedraw(
            sim: WorldSimulation,
            isDarkMode: Bool,
            size: CGSize,
            scale: CGFloat,
            now: CFTimeInterval
        ) -> Bool {
            let web = sim.web
            var redraw = nodeCount < 0 || nodeCount != web.nodes.count || strandCount != web.strands.count
            redraw = redraw || cocoonCount != web.cachedCocoons.count || moltCount != web.shedMolts.count || tetherCount != web.windowTethers.count
            redraw = redraw || webOpacity != sim.settings.webOpacity || silkTint != sim.settings.silkTint
            redraw = redraw || species != sim.settings.species || homeCorner != sim.settings.homeCorner
            redraw = redraw || darkMode != isDarkMode || self.size != size || self.scale != scale

            if !redraw {
                for (index, node) in web.nodes.enumerated() {
                    if node.position.distanceSquared(to: nodePositions[index]) > 0.25 * 0.25 {
                        redraw = true
                        break
                    }
                }
            }
            if !redraw {
                for (index, strand) in web.strands.enumerated() {
                    let isStatic = strand.isActive && !(strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25)
                    if staticStrands[index] != isStatic {
                        redraw = true
                        break
                    }
                }
            }
            if !redraw {
                for (index, tether) in web.windowTethers.enumerated() where tether.windowPoint.distanceSquared(to: tetherPoints[index]) > 0.25 * 0.25 {
                    _ = index
                    redraw = true
                    break
                }
            }
            if !redraw {
                for (index, cocoon) in web.cachedCocoons.enumerated() where cocoon.position != cocoonPositions[index] {
                    _ = index
                    redraw = true
                    break
                }
            }
            if !redraw {
                for (index, molt) in web.shedMolts.enumerated() where molt.position != moltPositions[index] {
                    _ = index
                    redraw = true
                    break
                }
            }
            if !redraw && ((!web.cachedCocoons.isEmpty || !web.shedMolts.isEmpty) && now - lastRasterTime >= 0.5) {
                redraw = true
            }
            if !redraw && web.isUniformCanopy && now - lastRasterTime >= 1.0 / 6.0 {
                redraw = true
            }

            guard redraw else { return false }
            nodePositions = web.nodes.map(\.position)
            staticStrands = web.strands.map { strand in
                strand.isActive && !(strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25)
            }
            tetherPoints = web.windowTethers.map(\.windowPoint)
            cocoonPositions = web.cachedCocoons.map(\.position)
            moltPositions = web.shedMolts.map(\.position)
            nodeCount = web.nodes.count
            strandCount = web.strands.count
            cocoonCount = web.cachedCocoons.count
            moltCount = web.shedMolts.count
            tetherCount = web.windowTethers.count
            webOpacity = sim.settings.webOpacity
            silkTint = sim.settings.silkTint
            species = sim.settings.species
            homeCorner = sim.settings.homeCorner
            darkMode = isDarkMode
            self.size = size
            self.scale = scale
            lastRasterTime = now
            return true
        }
    }

    @MainActor private static var cachedMorningCheckTime: CFAbsoluteTime = 0
    @MainActor private static var cachedIsMorning: Bool = false

    @MainActor private static func isMorningHour() -> Bool {
        let now = CFAbsoluteTimeGetCurrent()
        if now - cachedMorningCheckTime > 60.0 || cachedMorningCheckTime == 0 {
            cachedMorningCheckTime = now
            let hour = Calendar.current.component(.hour, from: Date())
            cachedIsMorning = hour >= 5 && hour <= 10
        }
        return cachedIsMorning
    }

    private static func silkBaseColor(for sim: WorldSimulation, isDarkMode: Bool) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        switch sim.settings.silkTint {
        case .golden:
            return isDarkMode ? (0.98, 0.84, 0.42) : (0.68, 0.48, 0.14)
        case .cyan:
            return isDarkMode ? (0.45, 0.90, 1.0) : (0.14, 0.50, 0.68)
        case .crimson:
            return isDarkMode ? (1.0, 0.48, 0.54) : (0.68, 0.16, 0.22)
        case .natural:
            switch sim.settings.species {
            case .inkMinimal:
                return isDarkMode ? (0.86, 0.88, 0.92) : (0.14, 0.16, 0.20)
            case .radioactiveOrigin:
                return isDarkMode ? (0.76, 0.92, 1.0) : (0.34, 0.46, 0.62)
            case .suitSpider:
                return isDarkMode ? (0.95, 0.97, 1.0) : (0.24, 0.26, 0.32)
            case .orbWeaver, .jumpingSpider:
                return isDarkMode ? (0.90, 0.93, 0.97) : (0.38, 0.41, 0.46)
            }
        }
    }

    private static func drawWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        guard opacity > 0.01 else { return }

        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)

        // Batch calm strands by kind into 3 CoreGraphics draw calls (5x+ faster than stroking 150 paths individually).
        let anchorAlpha = CGFloat(Math2D.clamp(opacity * 0.68, min: 0.08, max: 0.92))
        let spokeAlpha = CGFloat(Math2D.clamp(opacity * 0.58, min: 0.08, max: 0.90))
        let spiralAlpha = CGFloat(Math2D.clamp(opacity * 0.44, min: 0.08, max: 0.85))
        let spokeWidth: CGFloat = 0.85
        let spiralWidth = spokeWidth * 0.70

        let anchorPath = CGMutablePath()
        let spokePath = CGMutablePath()
        let spiralPath = CGMutablePath()
        let spiralBeadPath = CGMutablePath()
        let bridgePath = CGMutablePath()

        for i in web.strands.indices {
            let strand = web.strands[i]
            guard strand.isActive else { continue }
            if strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25 {
                continue
            }
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let ctrl = web.controlPoint(for: strand)
            if strand.kind == .spiral {
                let chord = a.distance(to: b)
                let curveLength = chord + a.distance(to: ctrl) + ctrl.distance(to: b)
                let beadCount = max(1, Int(ceil(curveLength / 13.0)))
                // lazy: beads are rebuilt every active frame; cache per web build if profiling shows cost.
                for beadIndex in 0...beadCount {
                    let t = Double(beadIndex) / Double(beadCount)
                    let oneMinusT = 1.0 - t
                    let point = a * (oneMinusT * oneMinusT) + ctrl * (2.0 * oneMinusT * t) + b * (t * t)
                    let r = 0.55
                    spiralBeadPath.addEllipse(in: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
                }
            }
            let p: CGMutablePath
            switch strand.kind {
            case .anchor: p = anchorPath
            case .spoke: p = spokePath
            case .spiral: p = spiralPath
            case .bridge: p = bridgePath
            }
            p.move(to: CGPoint(x: a.x, y: a.y))
            p.addQuadCurve(to: CGPoint(x: b.x, y: b.y), control: CGPoint(x: ctrl.x, y: ctrl.y))
        }

        if !anchorPath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: anchorAlpha))
            ctx.setLineWidth(1.1)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(anchorAlpha * 0.26)
            ctx.setLineWidth(2.2)
            ctx.addPath(anchorPath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: anchorAlpha))
            ctx.setLineWidth(1.1)
            ctx.addPath(anchorPath)
            ctx.strokePath()
        }
        if !spokePath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spokeAlpha))
            ctx.setLineWidth(spokeWidth)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(spokeAlpha * 0.26)
            ctx.setLineWidth(spokeWidth + 0.55)
            ctx.addPath(spokePath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spokeAlpha))
            ctx.setLineWidth(spokeWidth)
            ctx.addPath(spokePath)
            ctx.strokePath()
        }
        if !spiralPath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spiralAlpha))
            ctx.setLineWidth(spiralWidth)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(spiralAlpha * 0.26)
            ctx.setLineWidth(spiralWidth + 0.55)
            ctx.addPath(spiralPath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spiralAlpha))
            ctx.setLineWidth(spiralWidth)
            ctx.addPath(spiralPath)
            ctx.strokePath()
            if !spiralBeadPath.isEmpty {
                ctx.setFillColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(0.5 * opacity)))
                ctx.addPath(spiralBeadPath)
                ctx.fillPath()
            }
        }
        if !bridgePath.isEmpty {
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spokeAlpha * 0.9))
            ctx.setLineWidth(0.95)
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(spokeAlpha * 0.9 * 0.26)
            ctx.setLineWidth(2.05)
            ctx.addPath(bridgePath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: spokeAlpha * 0.9))
            ctx.setLineWidth(0.95)
            ctx.addPath(bridgePath)
            ctx.strokePath()
        }

        // Orb Weaver signature zig-zag stabilimentum through hub
        if web.hasStabilimentum && web.builtStrandCount > 18 {
            let hub = web.hubPosition
            let diag = sim.settings.homeCorner.inwardDiagonal
            let perp = diag.perpendicular()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.58)))
            ctx.setLineWidth(1.35)
            ctx.beginPath()
            for i in -5...5 {
                let along = Double(i) * 4.2
                let zig = (i % 2 == 0 ? -3.0 : 3.0)
                let pt = hub + diag * along + perp * zig
                if i == -5 {
                    ctx.move(to: CGPoint(x: pt.x, y: pt.y))
                } else {
                    ctx.addLine(to: CGPoint(x: pt.x, y: pt.y))
                }
            }
            ctx.strokePath()
        }

        // Subtle dew glints batched into a single path (extra morning dew between 5am and 10am, cached 60s).
        if opacity > 0.35 && sim.settings.species != .inkMinimal {
            let isMorning = MainActor.assumeIsolated { isMorningHour() }
            let dewPath = CGMutablePath()
            let strideStep = isMorning ? 4 : 7
            let r: CGFloat = isMorning ? 1.55 : 1.25
            for node in web.nodes where !node.isPinned && !node.isHub && (node.id % strideStep == 0) {
                dewPath.addEllipse(in: CGRect(x: node.position.x - r, y: node.position.y - r, width: r * 2, height: r * 2))
            }
            if !dewPath.isEmpty {
                let dewColor: CGColor = sim.settings.species == .radioactiveOrigin
                    ? CGColor(srgbRed: 0.25, green: 0.88, blue: 1.0, alpha: CGFloat(opacity * 0.42))
                    : CGColor(srgbRed: 0.94, green: 0.98, blue: 1.0, alpha: CGFloat(opacity * (isMorning ? 0.44 : 0.28)))
                ctx.setFillColor(dewColor)
                ctx.addPath(dewPath)
                ctx.fillPath()
            }
        }

        // Translucent shed molts hanging gently on the web
        for molt in web.shedMolts {
            let alpha = Math2D.clamp(molt.life / molt.maxLife, min: 0, max: 1) * 0.38
            ctx.saveGState()
            ctx.translateBy(x: molt.position.x, y: molt.position.y)
            ctx.rotate(by: CGFloat(molt.heading))
            ctx.setStrokeColor(CGColor(srgbRed: 0.86, green: 0.88, blue: 0.92, alpha: CGFloat(alpha)))
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: CGRect(x: -11, y: -4.5, width: 10, height: 9))
            ctx.strokeEllipse(in: CGRect(x: -2, y: -3.5, width: 7, height: 7))
            ctx.restoreGState()
        }

        // Orb Weaver cached silk cocoons tucked near corner
        for cocoon in web.cachedCocoons {
            let fade = Math2D.clamp(cocoon.life / 30.0, min: 0.2, max: 1.0)
            ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.94, blue: 0.96, alpha: CGFloat(0.85 * fade * opacity)))
            let r = CGFloat(cocoon.radius)
            let cocoonRect = CGRect(x: cocoon.position.x - r, y: cocoon.position.y - r * 0.72, width: r * 2, height: r * 1.44)
            ctx.fillEllipse(in: cocoonRect)
            ctx.setStrokeColor(CGColor(srgbRed: 0.30, green: 0.33, blue: 0.38, alpha: CGFloat(0.45 * fade * opacity)))
            ctx.setLineWidth(0.6)
            ctx.strokeEllipse(in: cocoonRect)
            ctx.saveGState()
            ctx.addEllipse(in: cocoonRect)
            ctx.clip()
            ctx.setStrokeColor(CGColor(srgbRed: 0.36, green: 0.40, blue: 0.46, alpha: CGFloat(0.6 * fade * opacity)))
            ctx.setLineWidth(0.55)
            for offset in [-0.38, 0.0, 0.38] as [CGFloat] {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: cocoon.position.x - r, y: cocoon.position.y + offset * r - r * 0.72))
                ctx.addLine(to: CGPoint(x: cocoon.position.x + r, y: cocoon.position.y + offset * r + r * 0.72))
                ctx.strokePath()
            }
            ctx.restoreGState()

            if let nearest = web.nodes.min(by: { $0.position.distanceSquared(to: cocoon.position) < $1.position.distanceSquared(to: cocoon.position) }) {
                let threadAlpha = CGFloat(opacity * 0.55 * fade)
                let top = Vec2(x: cocoon.position.x, y: cocoon.position.y + r * 0.72)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: top.x, y: top.y))
                ctx.addLine(to: CGPoint(x: nearest.position.x, y: nearest.position.y))
                ctx.saveGState()
                ctx.setStrokeColor(silkHaloColor)
                ctx.setAlpha(threadAlpha * 0.26)
                ctx.setLineWidth(1.8)
                ctx.strokePath()
                ctx.restoreGState()
                ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: threadAlpha))
                ctx.setLineWidth(0.7)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: top.x, y: top.y))
                ctx.addLine(to: CGPoint(x: nearest.position.x, y: nearest.position.y))
                ctx.strokePath()
            }
        }

        // Window-edge silk tethers (stretch and snap dynamically when the user moves active app windows).
        if !web.windowTethers.isEmpty {
            let tetherPath = CGMutablePath()
            for tether in web.windowTethers where tether.webNodeIndex < web.nodes.count {
                let a = web.nodes[tether.webNodeIndex].position
                let b = tether.windowPoint
                tetherPath.move(to: CGPoint(x: a.x, y: a.y))
                tetherPath.addLine(to: CGPoint(x: b.x, y: b.y))
            }
            if !tetherPath.isEmpty {
                ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.56)))
                ctx.setLineWidth(0.8)
                ctx.saveGState()
                ctx.setStrokeColor(silkHaloColor)
                ctx.setAlpha(CGFloat(opacity * 0.56 * 0.45))
                ctx.setLineWidth(1.9)
                ctx.addPath(tetherPath)
                ctx.strokePath()
                ctx.restoreGState()
                ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.56)))
                ctx.setLineWidth(0.8)
                ctx.addPath(tetherPath)
                ctx.strokePath()
            }
        }

    }

    private static func drawLiveWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        guard opacity > 0.01 else { return }
        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let spokeWidth: CGFloat = 0.85
        let spiralWidth = spokeWidth * 0.70

        for strand in web.strands where strand.isActive && (strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25) {
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let ctrl = web.controlPoint(for: strand)
            let vibBoost = min(0.42, abs(strand.vibrationAmp) * 0.16)
            let glowBoost = strand.glow * 0.42 + vibBoost
            let alpha = CGFloat(Math2D.clamp(
                opacity * (strand.kind == .spiral ? 0.44 : 0.65) + glowBoost,
                min: 0.08,
                max: 0.96
            ))
            let width = strand.kind == .anchor ? 1.1 : (strand.kind == .spoke ? spokeWidth : spiralWidth)
            let strandPath = CGMutablePath()
            strandPath.move(to: CGPoint(x: a.x, y: a.y))
            strandPath.addQuadCurve(to: CGPoint(x: b.x, y: b.y), control: CGPoint(x: ctrl.x, y: ctrl.y))
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(alpha * 0.26)
            ctx.setLineWidth(width + 0.55)
            ctx.addPath(strandPath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: alpha))
            ctx.setLineWidth(width)
            ctx.addPath(strandPath)
            ctx.strokePath()
        }

        for thread in web.danglingThreads {
            guard thread.anchorNode < web.nodes.count else { continue }
            let anchor = web.nodes[thread.anchorNode].position
            let fade = Math2D.clamp(thread.life / 7.0, min: 0, max: 1)
            let threadPath = CGMutablePath()
            threadPath.move(to: CGPoint(x: anchor.x, y: anchor.y))
            threadPath.addLine(to: CGPoint(x: thread.tip.x, y: thread.tip.y))
            ctx.saveGState()
            ctx.setStrokeColor(silkHaloColor)
            ctx.setAlpha(CGFloat(opacity * 0.55 * fade * 0.45))
            ctx.setLineWidth(1.8)
            ctx.addPath(threadPath)
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: CGFloat(opacity * 0.55 * fade)))
            ctx.setLineWidth(0.7)
            ctx.addPath(threadPath)
            ctx.strokePath()
        }
    }

    private static func drawSilkLine(from a: Vec2, to b: Vec2, sim: WorldSimulation, isDarkMode: Bool, in ctx: CGContext) {
        let baseColor = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let alpha = CGFloat(Math2D.clamp(sim.settings.webOpacity * 0.62, min: 0.16, max: 0.88))
        ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: alpha))
        ctx.setLineWidth(0.85)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: a.x, y: a.y))
        ctx.addLine(to: CGPoint(x: b.x, y: b.y))
        ctx.saveGState()
        ctx.setStrokeColor(silkHaloColor)
        ctx.setAlpha(alpha * 0.26)
        ctx.setLineWidth(1.95)
        ctx.strokePath()
        ctx.restoreGState()
        ctx.setStrokeColor(CGColor(srgbRed: baseColor.r, green: baseColor.g, blue: baseColor.b, alpha: alpha))
        ctx.setLineWidth(0.85)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: a.x, y: a.y))
        ctx.addLine(to: CGPoint(x: b.x, y: b.y))
        ctx.strokePath()
    }

    // MARK: - Bugs & Venom

    private static func drawBugs(sim: WorldSimulation, in ctx: CGContext) {
        for bug in sim.bugs.bugs {
            ctx.saveGState()
            ctx.translateBy(x: bug.position.x, y: bug.position.y)

            let wingFlap = sin(bug.wingPhase) * 0.55
            switch bug.kind {
            case .gnat:
                ctx.setFillColor(gnatBodyColor)
                ctx.fillEllipse(in: CGRect(x: -1.8, y: -1.4, width: 3.6, height: 2.8))
                ctx.setFillColor(gnatWingColor)
                ctx.fillEllipse(in: CGRect(x: -3.5, y: 0.5 + wingFlap * 1.3, width: 3.2, height: 1.7))
                ctx.fillEllipse(in: CGRect(x: 0.3, y: 0.5 - wingFlap * 1.3, width: 3.2, height: 1.7))

            case .moth:
                ctx.setFillColor(CGColor(srgbRed: 0.85, green: 0.81, blue: 0.72, alpha: 0.88))
                ctx.fillEllipse(in: CGRect(x: -5.6, y: -1.4 + wingFlap * 2.2, width: 5.4, height: 3.5))
                ctx.fillEllipse(in: CGRect(x: 0.2, y: -1.4 - wingFlap * 2.2, width: 5.4, height: 3.5))
                ctx.setFillColor(CGColor(srgbRed: 0.34, green: 0.28, blue: 0.22, alpha: 0.95))
                ctx.fillEllipse(in: CGRect(x: -1.4, y: -3.0, width: 2.8, height: 6.0))

            case .mosquito:
                ctx.setStrokeColor(CGColor(srgbRed: 0.22, green: 0.20, blue: 0.20, alpha: 0.85))
                ctx.setLineWidth(0.8)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: -4.5, y: 0))
                ctx.addLine(to: CGPoint(x: 4.5, y: 0))
                ctx.strokePath()
                ctx.setFillColor(CGColor(srgbRed: 0.85, green: 0.90, blue: 0.96, alpha: 0.5))
                ctx.fillEllipse(in: CGRect(x: -3.2, y: 0.6 + wingFlap * 1.8, width: 3.6, height: 1.4))
                ctx.fillEllipse(in: CGRect(x: -0.4, y: 0.6 - wingFlap * 1.8, width: 3.6, height: 1.4))

            case .butterfly:
                let flapY = wingFlap * 3.0
                ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.56, blue: 0.16, alpha: 0.92))
                ctx.fillEllipse(in: CGRect(x: -7.5, y: -2.0 + flapY, width: 7.0, height: 5.5))
                ctx.fillEllipse(in: CGRect(x: 0.5, y: -2.0 - flapY, width: 7.0, height: 5.5))
                ctx.setFillColor(CGColor(srgbRed: 0.15, green: 0.12, blue: 0.10, alpha: 0.96))
                ctx.fillEllipse(in: CGRect(x: -1.1, y: -4.0, width: 2.2, height: 8.0))

            case .goldenBeetle:
                let glint = 0.7 + 0.3 * sin(sim.elapsedTime * 7.0)
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.84, blue: 0.22, alpha: CGFloat(0.28 * glint)))
                ctx.fillEllipse(in: CGRect(x: -6.5, y: -6.5, width: 13.0, height: 13.0))
                ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.76, blue: 0.16, alpha: 0.98))
                ctx.fillEllipse(in: CGRect(x: -3.2, y: -4.2, width: 6.4, height: 8.4))
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.96, blue: 0.72, alpha: 0.9))
                ctx.fillEllipse(in: CGRect(x: -1.2, y: 0.5, width: 2.0, height: 2.8))

            case .ladybug:
                // Glossy crimson shell with crisp black spots
                ctx.setFillColor(CGColor(srgbRed: 0.88, green: 0.14, blue: 0.16, alpha: 0.98))
                ctx.fillEllipse(in: CGRect(x: -3.5, y: -3.8, width: 7.0, height: 7.6))
                ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.08, blue: 0.10, alpha: 0.98))
                ctx.fillEllipse(in: CGRect(x: -1.6, y: 2.4, width: 3.2, height: 2.2))
                ctx.fillEllipse(in: CGRect(x: -2.0, y: -0.5, width: 1.4, height: 1.4))
                ctx.fillEllipse(in: CGRect(x: 0.6, y: -0.5, width: 1.4, height: 1.4))
                ctx.fillEllipse(in: CGRect(x: -0.7, y: -2.4, width: 1.4, height: 1.4))

            case .dragonfly:
                // Sleek iridescent cyan-teal body + 4 shimmering long narrow wings
                let dfFlap = wingFlap * 1.6
                ctx.setFillColor(CGColor(srgbRed: 0.72, green: 0.96, blue: 1.0, alpha: 0.55))
                ctx.fillEllipse(in: CGRect(x: -9.5, y: 0.4 + dfFlap, width: 9.0, height: 2.2))
                ctx.fillEllipse(in: CGRect(x: 0.5, y: 0.4 - dfFlap, width: 9.0, height: 2.2))
                ctx.fillEllipse(in: CGRect(x: -7.5, y: -1.8 - dfFlap, width: 7.0, height: 1.8))
                ctx.fillEllipse(in: CGRect(x: 0.5, y: -1.8 + dfFlap, width: 7.0, height: 1.8))
                ctx.setStrokeColor(CGColor(srgbRed: 0.08, green: 0.78, blue: 0.86, alpha: 0.98))
                ctx.setLineWidth(1.8)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: 0, y: 4.5))
                ctx.addLine(to: CGPoint(x: 0, y: -7.5))
                ctx.strokePath()

            case .bumblebee:
                // Plump fuzzy gold-and-black striped bee with fluttering wings
                ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.95, blue: 1.0, alpha: 0.58))
                ctx.fillEllipse(in: CGRect(x: -5.5, y: 0.5 + wingFlap * 2.0, width: 5.0, height: 3.0))
                ctx.fillEllipse(in: CGRect(x: 0.5, y: 0.5 - wingFlap * 2.0, width: 5.0, height: 3.0))
                ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.80, blue: 0.12, alpha: 0.98))
                ctx.fillEllipse(in: CGRect(x: -3.2, y: -4.2, width: 6.4, height: 8.4))
                ctx.setFillColor(CGColor(srgbRed: 0.10, green: 0.09, blue: 0.08, alpha: 0.96))
                ctx.fill(CGRect(x: -3.0, y: -1.6, width: 6.0, height: 1.5))
                ctx.fill(CGRect(x: -2.8, y: 1.0, width: 5.6, height: 1.5))

            case .glitchBug:
                // Neon cyan and magenta software glitch bug.
                let jitterX = CGFloat(sin(sim.elapsedTime * 38.0 + Double(bug.id)) * 1.4)
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.16, blue: 0.62, alpha: 0.75))
                ctx.fill(CGRect(x: -3.2 + jitterX, y: -2.6, width: 5.4, height: 5.2))
                ctx.setFillColor(CGColor(srgbRed: 0.10, green: 0.96, blue: 1.0, alpha: 0.92))
                ctx.fill(CGRect(x: -2.6 - jitterX * 0.5, y: -2.2, width: 5.2, height: 4.4))
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.95))
                ctx.fill(CGRect(x: -1.0, y: -1.0, width: 2.0, height: 2.0))

            case .firefly:
                let pulse = 0.55 + 0.45 * sin(sim.elapsedTime * 5.0 + Double(bug.id))
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.88, blue: 0.30, alpha: CGFloat(0.28 * pulse)))
                ctx.fillEllipse(in: CGRect(x: -7.0, y: -7.0, width: 14.0, height: 14.0))
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.94, blue: 0.45, alpha: CGFloat(0.92 * pulse)))
                ctx.fillEllipse(in: CGRect(x: -2.2, y: -2.2, width: 4.4, height: 4.4))
            }

            if case .wrapped(let progress) = bug.state {
                let r = CGFloat(3.4 + progress * 2.6)
                ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.97, blue: 1.0, alpha: CGFloat(0.35 + progress * 0.55)))
                ctx.fillEllipse(in: CGRect(x: -r, y: -r * 0.82, width: r * 2, height: r * 1.64))
            }

            ctx.restoreGState()
        }
    }

    private static func drawVenom(agent: SpiderAgent, in ctx: CGContext) {
        // Flying glowing venom droplets
        for proj in agent.venomProjectiles {
            let p = proj.position
            let tail = p - proj.velocity.normalized * 8.0
            ctx.setStrokeColor(venomTrailColor)
            ctx.setLineWidth(2.4)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tail.x, y: tail.y))
            ctx.addLine(to: CGPoint(x: p.x, y: p.y))
            ctx.strokePath()

            ctx.setFillColor(venomGlowColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 5.5, y: p.y - 5.5, width: 11, height: 11))
            ctx.setFillColor(venomCoreColor)
            ctx.fillEllipse(in: CGRect(x: p.x - 2.3, y: p.y - 2.3, width: 4.6, height: 4.6))
        }

        // Fading venom splatters
        for splat in agent.venomSplatters {
            let alpha = Math2D.clamp(splat.life / splat.maxLife, min: 0, max: 1)
            let r = CGFloat(splat.radius)
            ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.92, blue: 0.48, alpha: CGFloat(0.28 * alpha)))
            ctx.fillEllipse(in: CGRect(x: splat.position.x - r * 1.5, y: splat.position.y - r * 1.5, width: r * 3.0, height: r * 3.0))
            ctx.setFillColor(CGColor(srgbRed: 0.42, green: 1.0, blue: 0.64, alpha: CGFloat(0.75 * alpha)))
            ctx.fillEllipse(in: CGRect(x: splat.position.x - r, y: splat.position.y - r, width: r * 2.0, height: r * 2.0))
        }
    }

    @MainActor private static func drawFireflyLure(at pt: Vec2, time: Double, in ctx: CGContext) {
        let flicker = (sin(time * 9.0) + 0.5 * sin(time * 23.0)) / 1.5
        let outerR = CGFloat(26.0 * (1.0 + 0.08 * flicker))
        ctx.drawRadialGradient(
            fireflyGradient,
            startCenter: CGPoint(x: pt.x, y: pt.y),
            startRadius: 0,
            endCenter: CGPoint(x: pt.x, y: pt.y),
            endRadius: outerR,
            options: [.drawsAfterEndLocation]
        )
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.96, blue: 0.62, alpha: 0.95))
        ctx.fillEllipse(in: CGRect(x: pt.x - 3.0, y: pt.y - 3.0, width: 6.0, height: 6.0))
    }

    private static func drawInkRipples(agent: SpiderAgent, in ctx: CGContext, isDarkMode: Bool) {
        guard !agent.inkRipples.isEmpty else { return }
        for ripple in agent.inkRipples {
            let alpha = Math2D.clamp(ripple.life / ripple.maxLife, min: 0, max: 1) * 0.35
            let r = CGFloat(ripple.radius)
            let base = isDarkMode ? inkRippleDarkBase : inkRippleLightBase
            ctx.setStrokeColor(base.copy(alpha: CGFloat(alpha)) ?? base)
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: CGRect(x: ripple.position.x - r, y: ripple.position.y - r, width: r * 2, height: r * 2))
        }
    }

    // MARK: - 5 Locked-In Species Renderers (3-Segment Legs)

    private struct LegStyle {
        let femurColor: CGColor
        let tibiaColor: CGColor
        let tarsusColor: CGColor
        let jointColor: CGColor?
        let femurW: CGFloat
        let tibiaW: CGFloat
        let tarsusW: CGFloat
        let shadow: Bool
    }

    private static func legStyle(for species: SpiderSpecies, scale: Double, isDarkMode: Bool) -> LegStyle {
        let s = CGFloat(scale)
        switch species {
        case .orbWeaver: // 1A Midnight Cross (dark espresso-black with subtle antique gold joints)
            return LegStyle(
                femurColor: orbWeaverFemur,
                tibiaColor: orbWeaverTibia,
                tarsusColor: orbWeaverTarsus,
                jointColor: orbWeaverJoint,
                femurW: 2.3 * s, tibiaW: 1.55 * s, tarsusW: 0.85 * s, shadow: true
            )
        case .jumpingSpider: // 2C Nocturne Emerald (compact thick onyx legs with dark teal joint sheen)
            return LegStyle(
                femurColor: jumpingFemur,
                tibiaColor: jumpingTibia,
                tarsusColor: jumpingTarsus,
                jointColor: jumpingJoint,
                femurW: 3.4 * s, tibiaW: 2.4 * s, tarsusW: 1.4 * s, shadow: true
            )
        case .inkMinimal: // 3A Sumi-e Brush (crisp tapered calligraphic strokes)
            let ink = isDarkMode ? legInkDark : legInkLight
            return LegStyle(
                femurColor: ink, tibiaColor: ink, tarsusColor: ink,
                jointColor: nil, femurW: 2.5 * s, tibiaW: 1.45 * s, tarsusW: 0.6 * s, shadow: false
            )
        case .radioactiveOrigin: // 4A 2002 Raimi Lab (metallic dark cobalt + crimson tibia + cyan joint glint)
            return LegStyle(
                femurColor: radioactiveFemur,
                tibiaColor: radioactiveTibia,
                tarsusColor: radioactiveTarsus,
                jointColor: radioactiveJoint,
                femurW: 2.35 * s, tibiaW: 1.65 * s, tarsusW: 0.85 * s, shadow: true
            )
        case .suitSpider: // 5A Classic Suit (vibrant crimson femur + cobalt tibia + crimson tarsus)
            return LegStyle(
                femurColor: suitFemur,
                tibiaColor: suitTibia,
                tarsusColor: suitTarsus,
                jointColor: suitJoint,
                femurW: 2.55 * s, tibiaW: 1.8 * s, tarsusW: 1.0 * s, shadow: true
            )
        }
    }

    @MainActor private static var spriteCache: [UUID: (data: Data, image: CGImage)] = [:]
    @MainActor private static var failedSpriteDecodes: [UUID: Int] = [:]
    private struct WebBackdropKey: Hashable {
        let width: Int
        let height: Int
        let dark: Bool
    }
    @MainActor private static var webBackdropCache: [WebBackdropKey: CGImage] = [:]

    @MainActor private static func cachedSpriteImage(for preset: CustomSpiderPreset) -> CGImage? {
        guard let data = preset.spritePNGData, !data.isEmpty else { return nil }
        if let entry = spriteCache[preset.id], entry.data == data {
            return entry.image
        }
        if failedSpriteDecodes[preset.id] == data.count {
            return nil
        }
        guard let nsImage = NSImage(data: data),
              let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            if failedSpriteDecodes.count >= 16 {
                failedSpriteDecodes.removeAll(keepingCapacity: true)
            }
            failedSpriteDecodes[preset.id] = data.count
            return nil
        }
        if spriteCache.count >= 16 {
            spriteCache.removeAll(keepingCapacity: true)
        }
        failedSpriteDecodes[preset.id] = nil
        spriteCache[preset.id] = (data: data, image: cg)
        return cg
    }

    private static func cgColor(_ c: SpiderCore.RGBColor, alpha: CGFloat = 1.0, darken: CGFloat = 1.0) -> CGColor {
        CGColor(
            srgbRed: CGFloat(c.r) * darken,
            green: CGFloat(c.g) * darken,
            blue: CGFloat(c.b) * darken,
            alpha: alpha
        )
    }

    private static func customLegStyle(for preset: CustomSpiderPreset, scale: Double) -> LegStyle {
        let s = CGFloat(scale)
        let (fw, tw, taw, shadow): (CGFloat, CGFloat, CGFloat, Bool) = {
            switch preset.legSilhouette {
            case .slender: return (2.35 * s, 1.60 * s, 0.85 * s, true)
            case .stocky: return (3.35 * s, 2.35 * s, 1.35 * s, true)
            case .calligraphic: return (2.50 * s, 1.45 * s, 0.60 * s, false)
            }
        }()
        return LegStyle(
            femurColor: cgColor(preset.legColor, alpha: 0.99),
            tibiaColor: cgColor(preset.legColor, alpha: 0.98, darken: 0.85),
            tarsusColor: cgColor(preset.legColor, alpha: 0.96, darken: 0.72),
            jointColor: preset.legSilhouette == .calligraphic ? nil : cgColor(preset.accentColor, alpha: 0.88),
            femurW: fw,
            tibiaW: tw,
            tarsusW: taw,
            shadow: shadow
        )
    }

    /// Renders a live animated preview of a CustomSpiderPreset for the Spider Studio designer window.
    @MainActor static func renderCustomPreview(
        preset: CustomSpiderPreset,
        agent: inout SpiderAgent,
        in ctx: CGContext,
        size: CGSize,
        phase: Double,
        isDarkMode: Bool
    ) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if let backdrop = cachedWebBackdrop(size: size, isDarkMode: isDarkMode, ctx: ctx) {
            ctx.draw(backdrop, in: CGRect(origin: .zero, size: size))
        }
        drawSpider(
            agent: agent,
            species: preset.behaviorSpecies,
            custom: preset,
            scale: 2.6,
            elapsedTime: phase,
            in: ctx,
            isDarkMode: isDarkMode
        )
        ctx.restoreGState()
    }

    @MainActor private static func cachedWebBackdrop(size: CGSize, isDarkMode: Bool, ctx: CGContext) -> CGImage? {
        let pixelScale = max(1, abs(ctx.userSpaceToDeviceSpaceTransform.a))
        let width = max(1, Int((size.width * pixelScale).rounded(.up)))
        let height = max(1, Int((size.height * pixelScale).rounded(.up)))
        let key = WebBackdropKey(width: width, height: height, dark: isDarkMode)
        if let cached = webBackdropCache[key] { return cached }
        if webBackdropCache.count >= 4 { webBackdropCache.removeAll() }
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let imageContext = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: 0, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        imageContext.scaleBy(x: pixelScale, y: pixelScale)
        imageContext.setLineCap(.round)

        let hub = CGPoint(x: size.width * 0.5, y: size.height * 0.56)
        let spoke = isDarkMode
            ? CGColor(srgbRed: 0.92, green: 0.95, blue: 1.0, alpha: 0.30)
            : CGColor(srgbRed: 0.18, green: 0.22, blue: 0.28, alpha: 0.30)
        let spiral = isDarkMode
            ? CGColor(srgbRed: 0.92, green: 0.95, blue: 1.0, alpha: 0.22)
            : CGColor(srgbRed: 0.18, green: 0.22, blue: 0.28, alpha: 0.22)
        let halo = isDarkMode
            ? CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.30 * 0.26)
            : CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.30 * 0.5)

        func stroke(_ path: CGPath, color: CGColor, width: CGFloat, haloColor: CGColor) {
            imageContext.addPath(path)
            imageContext.setStrokeColor(haloColor)
            imageContext.setLineWidth(width + 0.55)
            imageContext.strokePath()
            imageContext.addPath(path)
            imageContext.setStrokeColor(color)
            imageContext.setLineWidth(width)
            imageContext.strokePath()
        }

        for i in 0..<12 {
            let angle = CGFloat(i) * (.pi * 2.0 / 12.0)
            let dx = cos(angle)
            let dy = sin(angle)
            let tx = dx == 0 ? CGFloat.greatestFiniteMagnitude : (dx > 0 ? size.width - hub.x : -hub.x) / dx
            let ty = dy == 0 ? CGFloat.greatestFiniteMagnitude : (dy > 0 ? size.height - hub.y : -hub.y) / dy
            let end = CGPoint(x: hub.x + dx * min(tx, ty), y: hub.y + dy * min(tx, ty))
            let path = CGMutablePath()
            path.move(to: hub)
            path.addLine(to: end)
            stroke(path, color: spoke, width: 0.9, haloColor: halo)
        }

        let spiralPath = CGMutablePath()
        // Sample only at spoke angles so the spiral is straight chords between spokes, like a real orb web.
        let maxRadius = size.height * 0.78
        let turns = 9.0
        let step = 2.0 * Double.pi / 12.0
        for index in 0...Int((turns * 2.0 * .pi / step).rounded()) {
            let theta = CGFloat(index) * CGFloat(step)
            let radius = min(maxRadius, 20.0 + (maxRadius - 20.0) * theta / CGFloat(turns * 2.0 * .pi))
            let point = CGPoint(x: hub.x + cos(theta) * radius, y: hub.y + sin(theta) * radius)
            if index == 0 { spiralPath.move(to: point) } else { spiralPath.addLine(to: point) }
        }
        let spiralHalo = isDarkMode
            ? CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.22 * 0.26)
            : CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.22 * 0.5)
        stroke(spiralPath, color: spiral, width: 0.65, haloColor: spiralHalo)

        guard let image = imageContext.makeImage() else { return nil }
        webBackdropCache[key] = image
        return image
    }

    @MainActor private static func drawSpider(
        agent spider: SpiderAgent,
        species: SpiderSpecies,
        custom: CustomSpiderPreset? = nil,
        scale: Double,
        elapsedTime: Double,
        in ctx: CGContext,
        isDarkMode: Bool
    ) {
        let profile = species.profile
        let ls = custom.map { customLegStyle(for: $0, scale: scale) } ?? legStyle(for: species, scale: scale, isDarkMode: isDarkMode)
        let spriteImage = custom.flatMap { cachedSpriteImage(for: $0) }
        let drawLegs = spriteImage == nil || (custom?.spriteDrawsProceduralLegs ?? true)

        let bodyPos = Vec2(x: spider.position.x, y: spider.position.y + spider.hopOffset)
        let breath = 1.0 + sin(spider.breathPhase) * 0.03

        // Ground shadow
        if ls.shadow {
            let shadowAlpha = CGFloat(Math2D.clamp(0.24 - spider.hopOffset * 0.004, min: 0.06, max: 0.24))
            ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: shadowAlpha))
            let sr = CGFloat((profile.bodyRadius + 5.5) * scale)
            ctx.fillEllipse(in: CGRect(
                x: spider.position.x - sr * 0.9 + 2.0,
                y: spider.position.y - sr * 0.75 - 3.5,
                width: sr * 1.8,
                height: sr * 1.5
            ))
        }

        // Radioactive Origin pulsing bio-halo (tinted to the custom accent color if custom).
        if species == .radioactiveOrigin {
            let basePulse = 0.16 + 0.08 * sin(elapsedTime * 4.0) + spider.bioPulse * 0.26
            let haloR = CGFloat((17.0 + spider.bioPulse * 9.0) * scale)
            let haloColor = custom.map { cgColor($0.accentColor, alpha: CGFloat(basePulse)) }
                ?? CGColor(srgbRed: 0.16, green: 0.84, blue: 0.98, alpha: CGFloat(basePulse))
            ctx.setFillColor(haloColor)
            ctx.fillEllipse(in: CGRect(x: bodyPos.x - haloR, y: bodyPos.y - haloR, width: haloR * 2, height: haloR * 2))
        }

        // 1. Batch all 8 three-segment legs into 5 draw calls (down from ~40).
        if drawLegs {
            let shadowPath = CGMutablePath()
            let femurPath = CGMutablePath()
            let tibiaPath = CGMutablePath()
            let tarsusPath = CGMutablePath()
            let jointPath = CGMutablePath()
            let jr = ls.tibiaW * 0.575

            for leg in spider.ik.legs {
                let hip = Vec2(x: leg.worldHip.x, y: leg.worldHip.y + spider.hopOffset)
                let lift = leg.liftAmount * 4.2 * scale
                let knee = Vec2(x: leg.worldKnee.x, y: leg.worldKnee.y + spider.hopOffset + lift)
                let ankle = Vec2(x: leg.worldAnkle.x, y: leg.worldAnkle.y + spider.hopOffset + lift * 0.6)
                let foot = Vec2(x: leg.worldFoot.x, y: leg.worldFoot.y + spider.hopOffset * 0.55 + lift * 0.25)

                if ls.shadow {
                    shadowPath.move(to: CGPoint(x: hip.x + 1.5, y: hip.y - 3.0))
                    shadowPath.addLine(to: CGPoint(x: knee.x + 2.0, y: knee.y - 4.0))
                    shadowPath.addLine(to: CGPoint(x: ankle.x + 1.5, y: ankle.y - 3.0))
                    shadowPath.addLine(to: CGPoint(x: foot.x + 1.0, y: foot.y - 2.0))
                }

                femurPath.move(to: CGPoint(x: hip.x, y: hip.y))
                femurPath.addLine(to: CGPoint(x: knee.x, y: knee.y))

                tibiaPath.move(to: CGPoint(x: knee.x, y: knee.y))
                tibiaPath.addLine(to: CGPoint(x: ankle.x, y: ankle.y))

                tarsusPath.move(to: CGPoint(x: ankle.x, y: ankle.y))
                tarsusPath.addLine(to: CGPoint(x: foot.x, y: foot.y))

                if ls.jointColor != nil {
                    jointPath.addEllipse(in: CGRect(x: knee.x - jr, y: knee.y - jr, width: jr * 2, height: jr * 2))
                }
            }

            if ls.shadow && !shadowPath.isEmpty {
                ctx.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.18))
                ctx.setLineWidth(ls.femurW * 0.8)
                ctx.addPath(shadowPath)
                ctx.strokePath()
            }
            ctx.setStrokeColor(ls.femurColor)
            ctx.setLineWidth(ls.femurW)
            ctx.addPath(femurPath)
            ctx.strokePath()

            ctx.setStrokeColor(ls.tibiaColor)
            ctx.setLineWidth(ls.tibiaW)
            ctx.addPath(tibiaPath)
            ctx.strokePath()

            ctx.setStrokeColor(ls.tarsusColor)
            ctx.setLineWidth(ls.tarsusW)
            ctx.addPath(tarsusPath)
            ctx.strokePath()

            if let jc = ls.jointColor, !jointPath.isEmpty {
                // Gray colors have [white, alpha]; RGB colors have [r, g, b, a].
                let components = jc.components ?? []
                let gray = components.first ?? 0
                let red = components.count > 2 ? components[0] : gray
                let green = components.count > 2 ? components[1] : gray
                let blue = components.count > 2 ? components[2] : gray
                let alpha = components.count > 3 ? components[3] : (components.count == 2 ? components[1] : 1.0)
                ctx.setFillColor(CGColor(
                    srgbRed: red * 0.82 + 0.18,
                    green: green * 0.82 + 0.18,
                    blue: blue * 0.82 + 0.18,
                    alpha: alpha
                ))
                ctx.addPath(jointPath)
                ctx.fillPath()
            }
        }

        // 2. Draw articulated two-part body OR custom PNG sprite
        ctx.saveGState()
        ctx.translateBy(x: bodyPos.x, y: bodyPos.y)
        ctx.rotate(by: CGFloat(spider.heading))

        let localLook = (spider.lookTarget - spider.position).rotated(by: -spider.heading).normalized
        let abdomenLag = CGFloat(Math2D.clamp(Math2D.normalizeAngle(spider.abdomenAngle - spider.heading), min: -0.45, max: 0.45))
        let s = CGFloat(scale)

        if let sprite = spriteImage {
            let maxDraw = (custom?.spriteDrawsProceduralLegs == true ? 30.0 : 48.0) * s * CGFloat(breath)
            let aspect = CGFloat(max(1, sprite.width)) / CGFloat(max(1, sprite.height))
            let drawW = aspect >= 1.0 ? maxDraw : maxDraw * aspect
            let drawH = aspect >= 1.0 ? maxDraw / aspect : maxDraw
            ctx.rotate(by: -.pi * 0.5)
            ctx.interpolationQuality = .high
            ctx.draw(sprite, in: CGRect(x: -drawW * 0.5, y: -drawH * 0.5, width: drawW, height: drawH))
        } else if let custom {
            drawCustomSpiderBody(in: ctx, preset: custom, s: s, breath: CGFloat(breath), look: localLook, abdomenLag: abdomenLag)
        } else {
            switch species {
            case .orbWeaver:
                drawOrbWeaverBody(in: ctx, s: s, breath: CGFloat(breath), look: localLook, abdomenLag: abdomenLag)
            case .jumpingSpider:
                drawJumpingSpiderBody(in: ctx, s: s, breath: CGFloat(breath), look: localLook, headTilt: CGFloat(spider.headTilt), abdomenLag: abdomenLag)
            case .inkMinimal:
                drawInkMinimalBody(in: ctx, s: s, breath: CGFloat(breath), isDarkMode: isDarkMode, abdomenLag: abdomenLag)
            case .radioactiveOrigin:
                drawRadioactiveOriginBody(in: ctx, s: s, breath: CGFloat(breath), look: localLook, bioPulse: CGFloat(spider.bioPulse), abdomenLag: abdomenLag)
            case .suitSpider:
                drawSuitSpiderBody(in: ctx, s: s, breath: CGFloat(breath), squint: CGFloat(spider.eyeSquint), abdomenLag: abdomenLag)
            }
        }

        ctx.restoreGState()
    }

    private static func drawCustomSpiderBody(
        in ctx: CGContext,
        preset: CustomSpiderPreset,
        s: CGFloat,
        breath: CGFloat,
        look: Vec2,
        abdomenLag: CGFloat
    ) {
        let isStocky = preset.legSilhouette == .stocky
        let abdLen = (isStocky ? 12.2 : 14.4) * s * breath
        let abdWid = (isStocky ? 10.6 : 11.2) * s * breath
        let abdX = (isStocky ? -9.5 : -11.2) * s

        // Abdomen with spring lag
        ctx.saveGState()
        ctx.translateBy(x: -4.2 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 4.2 * s, y: 0)

        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)
        ctx.setFillColor(cgColor(preset.abdomenColor, alpha: 0.99))
        ctx.fillEllipse(in: abdRect)
        ctx.setStrokeColor(cgColor(preset.abdomenColor, alpha: 0.95, darken: 0.5))
        ctx.setLineWidth(0.85 * s)
        ctx.strokeEllipse(in: abdRect)

        // Back marking clipped to the abdomen.
        ctx.saveGState()
        ctx.addEllipse(in: abdRect)
        ctx.clip()
        let accent = cgColor(preset.accentColor, alpha: 0.95)
        ctx.setFillColor(accent)
        ctx.setStrokeColor(accent)

        switch preset.marking {
        case .none:
            break
        case .hourglass:
            ctx.beginPath()
            ctx.move(to: CGPoint(x: abdX + abdLen * 0.24, y: -abdWid * 0.24))
            ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.24, y: abdWid * 0.24))
            ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.24, y: -abdWid * 0.24))
            ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.24, y: abdWid * 0.24))
            ctx.closePath()
            ctx.fillPath()
        case .cross:
            ctx.setLineWidth(1.35 * s)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: abdX - abdLen * 0.32, y: 0))
            ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.30, y: 0))
            ctx.move(to: CGPoint(x: abdX + abdLen * 0.08, y: -abdWid * 0.28))
            ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.08, y: abdWid * 0.28))
            ctx.strokePath()
        case .chevrons:
            ctx.setLineWidth(1.2 * s)
            for off in [-0.20, 0.02, 0.22] as [CGFloat] {
                let cx = abdX + abdLen * off
                ctx.beginPath()
                ctx.move(to: CGPoint(x: cx - 2.0 * s, y: -abdWid * 0.32))
                ctx.addLine(to: CGPoint(x: cx + 1.8 * s, y: 0))
                ctx.addLine(to: CGPoint(x: cx - 2.0 * s, y: abdWid * 0.32))
                ctx.strokePath()
            }
        case .suitEmblem:
            ctx.fillEllipse(in: CGRect(x: abdX - 2.6 * s, y: -2.0 * s, width: 5.2 * s, height: 4.0 * s))
            ctx.setLineWidth(0.95 * s)
            for side in [-1.0, 1.0] as [CGFloat] {
                for dy in [-1.4, 0.0, 1.4] as [CGFloat] {
                    ctx.beginPath()
                    ctx.move(to: CGPoint(x: abdX + dy * s, y: side * 1.4 * s))
                    ctx.addLine(to: CGPoint(x: abdX + dy * 1.9 * s, y: side * abdWid * 0.38))
                    ctx.strokePath()
                }
            }
        case .bioSpots:
            for (ox, oy, r) in [(-0.18, -0.18, 1.5), (-0.18, 0.18, 1.5), (0.06, -0.22, 1.3), (0.06, 0.22, 1.3), (0.20, 0.0, 1.6)] as [(CGFloat, CGFloat, CGFloat)] {
                let sx = abdX + abdLen * ox
                let sy = abdWid * oy
                let sr = r * s
                ctx.fillEllipse(in: CGRect(x: sx - sr, y: sy - sr, width: sr * 2, height: sr * 2))
            }
        }
        ctx.restoreGState()
        ctx.restoreGState()

        // Cephalothorax
        let headR = (isStocky ? 7.2 : 6.0) * s
        let headRect = CGRect(x: -headR * 0.72, y: -headR * 0.85, width: headR * 1.65, height: headR * 1.7)
        ctx.setFillColor(cgColor(preset.bodyColor, alpha: 0.99))
        ctx.fillEllipse(in: headRect)

        // Expressive eyes
        let eyeX = headR * 0.68
        let eyeSpacing = (isStocky ? 2.4 : 1.9) * s
        let eyeR = (isStocky ? 1.8 : 1.35) * s
        let pupilOffset = CGPoint(x: CGFloat(look.x) * 0.45 * s, y: CGFloat(look.y) * 0.45 * s)
        ctx.setFillColor(cgColor(preset.eyeColor, alpha: 0.98))
        for side in [-1.0, 1.0] as [CGFloat] {
            let ex = eyeX + pupilOffset.x
            let ey = side * eyeSpacing + pupilOffset.y
            ctx.fillEllipse(in: CGRect(x: ex - eyeR, y: ey - eyeR, width: eyeR * 2, height: eyeR * 2))
        }
    }

    // MARK: - 1A: Orb Weaver (Midnight Cross — Upgraded Gold Cross + Tapered Ribs)

    private static func drawOrbWeaverBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, look: Vec2, abdomenLag: CGFloat) {
        let abdLen = 15.0 * s * breath
        let abdWid = 11.8 * s * breath
        let abdX = -11.5 * s

        ctx.saveGState()
        ctx.translateBy(x: -4.5 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 4.5 * s, y: 0)

        // Teardrop deep espresso-black abdomen
        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)
        ctx.setFillColor(CGColor(srgbRed: 0.11, green: 0.08, blue: 0.06, alpha: 0.99))
        ctx.fillEllipse(in: abdRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.04, green: 0.03, blue: 0.02, alpha: 0.95))
        ctx.setLineWidth(0.9 * s)
        ctx.strokeEllipse(in: abdRect)

        // Upgraded back design: intricate antique-gold cross + fine tapered ribs
        ctx.saveGState()
        ctx.addEllipse(in: abdRect)
        ctx.clip()

        let gold = CGColor(srgbRed: 0.76, green: 0.58, blue: 0.34, alpha: 0.92)
        let dimGold = CGColor(srgbRed: 0.52, green: 0.38, blue: 0.22, alpha: 0.72)

        // Subtle tapered dorsal ribs
        ctx.setStrokeColor(dimGold)
        ctx.setLineWidth(0.85 * s)
        for offset in [-0.26, -0.05, 0.16] {
            let rx = abdX + abdLen * CGFloat(offset)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: rx - 1.5 * s, y: -abdWid * 0.36))
            ctx.addQuadCurve(to: CGPoint(x: rx - 1.5 * s, y: abdWid * 0.36), control: CGPoint(x: rx + 2.2 * s, y: 0))
            ctx.strokePath()
        }

        // Sculpted antique-gold gothic cross along dorsal spine
        ctx.setFillColor(gold)
        // Longitudinal diamond spine
        ctx.beginPath()
        ctx.move(to: CGPoint(x: abdX + abdLen * 0.34, y: 0))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.04, y: 1.55 * s))
        ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.32, y: 0))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.04, y: -1.55 * s))
        ctx.closePath()
        ctx.fillPath()
        // Crossbar diamonds
        ctx.beginPath()
        ctx.move(to: CGPoint(x: abdX + abdLen * 0.10, y: -abdWid * 0.30))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.20, y: 0))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.10, y: abdWid * 0.30))
        ctx.addLine(to: CGPoint(x: abdX, y: 0))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
        ctx.restoreGState()

        // Cephalothorax
        let cephRect = CGRect(x: -5.0 * s, y: -5.4 * s, width: 11.4 * s, height: 10.8 * s)
        ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.06, blue: 0.04, alpha: 0.99))
        ctx.fillEllipse(in: cephRect)
        drawTinyEyes(in: ctx, x: 5.0 * s, spread: 1.9 * s, r: 1.05 * s, look: look,
                     fill: CGColor(srgbRed: 0.02, green: 0.02, blue: 0.02, alpha: 1.0),
                     glint: CGColor(srgbRed: 0.9, green: 0.9, blue: 0.94, alpha: 0.85))
    }

    // MARK: - 2C: Jumping Spider (Nocturne Emerald — Upgraded V-Chevron & Crown Spots)

    private static func drawJumpingSpiderBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, look: Vec2, headTilt: CGFloat, abdomenLag: CGFloat) {
        let abdLen = 10.8 * s * breath
        let abdWid = 9.8 * s * breath
        let abdX = -9.2 * s

        ctx.saveGState()
        ctx.translateBy(x: -4.0 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 4.0 * s, y: 0)

        // Deep onyx compact abdomen
        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)
        ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.08, blue: 0.10, alpha: 0.99))
        ctx.fillEllipse(in: abdRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.03, green: 0.04, blue: 0.05, alpha: 0.95))
        ctx.setLineWidth(0.9 * s)
        ctx.strokeEllipse(in: abdRect)

        // Upgraded back design: iridescent emerald-teal V-chevron & crown spots
        ctx.saveGState()
        ctx.addEllipse(in: abdRect)
        ctx.clip()
        let emerald = CGColor(srgbRed: 0.08, green: 0.72, blue: 0.62, alpha: 0.92)
        let brightTeal = CGColor(srgbRed: 0.24, green: 0.92, blue: 0.78, alpha: 0.90)

        // Dual V-chevrons pointing forward
        ctx.setStrokeColor(emerald)
        ctx.setLineWidth(1.45 * s)
        for xOff in [0.06, -0.18] {
            let cx = abdX + abdLen * CGFloat(xOff)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx - 2.4 * s, y: -abdWid * 0.30))
            ctx.addLine(to: CGPoint(x: cx + 1.8 * s, y: 0))
            ctx.addLine(to: CGPoint(x: cx - 2.4 * s, y: abdWid * 0.30))
            ctx.strokePath()
        }
        // Crown spots
        ctx.setFillColor(brightTeal)
        let cr = 1.1 * s
        ctx.fillEllipse(in: CGRect(x: abdX + abdLen * 0.25 - cr, y: -cr, width: cr * 2, height: cr * 2))
        ctx.fillEllipse(in: CGRect(x: abdX + abdLen * 0.14 - cr * 0.8, y: -2.6 * s - cr * 0.8, width: cr * 1.6, height: cr * 1.6))
        ctx.fillEllipse(in: CGRect(x: abdX + abdLen * 0.14 - cr * 0.8, y: 2.6 * s - cr * 0.8, width: cr * 1.6, height: cr * 1.6))
        ctx.restoreGState()
        ctx.restoreGState()

        // Wide square-ish salticid head (tilts when watching the cursor).
        ctx.saveGState()
        ctx.rotate(by: headTilt)
        let headRect = CGRect(x: -4.2 * s, y: -7.4 * s, width: 12.2 * s, height: 14.8 * s)
        let headPath = CGPath(roundedRect: headRect, cornerWidth: 4.8 * s, cornerHeight: 4.8 * s, transform: nil)
        ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.12, blue: 0.14, alpha: 0.99))
        ctx.addPath(headPath)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(srgbRed: 0.08, green: 0.36, blue: 0.34, alpha: 0.75))
        ctx.setLineWidth(0.85 * s)
        ctx.addPath(headPath)
        ctx.strokePath()

        // Iridescent emerald fangs (chelicerae)
        ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.76, blue: 0.56, alpha: 0.96))
        for side in [-1.0, 1.0] {
            ctx.fillEllipse(in: CGRect(x: 7.2 * s, y: CGFloat(side) * 2.1 * s - 1.5 * s, width: 2.8 * s, height: 3.0 * s))
        }

        // Huge glossy front AME eyes + side ALE eyes with dual catchlights
        let mainR = 2.25 * s
        let sideR = 1.25 * s
        let gx = CGFloat(look.x * 0.45) * s
        let gy = CGFloat(look.y * 0.45) * s
        for side in [-1.0, 1.0] {
            let ex = 6.8 * s
            let ey = CGFloat(side) * 2.55 * s
            ctx.setFillColor(CGColor(srgbRed: 0.01, green: 0.02, blue: 0.03, alpha: 1.0))
            ctx.fillEllipse(in: CGRect(x: ex - mainR, y: ey - mainR, width: mainR * 2, height: mainR * 2))
            ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96))
            let r1 = mainR * 0.38
            ctx.fillEllipse(in: CGRect(x: ex + gx + 0.4 * s - r1, y: ey + gy - 0.5 * s - r1, width: r1 * 2, height: r1 * 2))

            let sx = 4.6 * s
            let sy = CGFloat(side) * 5.6 * s
            ctx.setFillColor(CGColor(srgbRed: 0.01, green: 0.02, blue: 0.03, alpha: 1.0))
            ctx.fillEllipse(in: CGRect(x: sx - sideR, y: sy - sideR, width: sideR * 2, height: sideR * 2))
        }
        ctx.restoreGState()
    }

    // MARK: - 3A: Ink Minimal (Sumi-e Brush)

    private static func drawInkMinimalBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, isDarkMode: Bool, abdomenLag: CGFloat) {
        let ink = isDarkMode
            ? CGColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 0.96)
            : CGColor(srgbRed: 0.07, green: 0.08, blue: 0.10, alpha: 0.96)
        ctx.setFillColor(ink)

        ctx.saveGState()
        ctx.translateBy(x: -5.2 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 5.2 * s, y: 0)

        // Sharp calligraphic teardrop abdomen with deliberate negative-space waist gap
        let len = 14.5 * s * breath
        let wid = 9.2 * s * breath
        let startX = -5.8 * s
        ctx.beginPath()
        ctx.move(to: CGPoint(x: startX, y: 0))
        ctx.addCurve(
            to: CGPoint(x: startX - len, y: 0),
            control1: CGPoint(x: startX - len * 0.22, y: wid * 0.72),
            control2: CGPoint(x: startX - len * 0.78, y: wid * 0.62)
        )
        ctx.addCurve(
            to: CGPoint(x: startX, y: 0),
            control1: CGPoint(x: startX - len * 0.78, y: -wid * 0.62),
            control2: CGPoint(x: startX - len * 0.22, y: -wid * 0.72)
        )
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()

        // Cephalothorax oval separated by negative space.
        ctx.fillEllipse(in: CGRect(x: -3.2 * s, y: -4.4 * s, width: 9.8 * s, height: 8.8 * s))
    }

    // MARK: - 4A: Radioactive Origin (2002 Raimi Lab)

    private static func drawRadioactiveOriginBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, look: Vec2, bioPulse: CGFloat, abdomenLag: CGFloat) {
        let abdLen = 14.2 * s * breath
        let abdWid = 10.6 * s * breath
        let abdX = -11.0 * s
        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)

        ctx.saveGState()
        ctx.translateBy(x: -4.5 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 4.5 * s, y: 0)

        // Deep glossy metallic cobalt-blue abdomen
        ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.15, blue: 0.42, alpha: 0.99))
        ctx.fillEllipse(in: abdRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.03, green: 0.08, blue: 0.24, alpha: 0.95))
        ctx.setLineWidth(0.9 * s)
        ctx.strokeEllipse(in: abdRect)

        // Iconic scarlet hourglass / lab-specimen dorsal marking
        ctx.setFillColor(CGColor(srgbRed: 0.94, green: 0.10, blue: 0.18, alpha: 0.98))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: abdX + abdLen * 0.32, y: 0))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.08, y: 3.2 * s))
        ctx.addLine(to: CGPoint(x: abdX, y: 1.2 * s))
        ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.12, y: 3.4 * s))
        ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.34, y: 0))
        ctx.addLine(to: CGPoint(x: abdX - abdLen * 0.12, y: -3.4 * s))
        ctx.addLine(to: CGPoint(x: abdX, y: -1.2 * s))
        ctx.addLine(to: CGPoint(x: abdX + abdLen * 0.08, y: -3.2 * s))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()

        // Metallic cobalt cephalothorax with crimson trim
        let cephRect = CGRect(x: -4.8 * s, y: -5.4 * s, width: 11.4 * s, height: 10.8 * s)
        ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.19, blue: 0.52, alpha: 0.99))
        ctx.fillEllipse(in: cephRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.92, green: 0.12, blue: 0.18, alpha: 0.9))
        ctx.setLineWidth(0.95 * s)
        ctx.strokeEllipse(in: cephRect)

        // Venom-ready cyan/green eyes
        let eyeFill = bioPulse > 0.2
            ? CGColor(srgbRed: 0.30, green: 1.0, blue: 0.62, alpha: 1.0)
            : CGColor(srgbRed: 0.22, green: 0.82, blue: 1.0, alpha: 1.0)
        drawTinyEyes(in: ctx, x: 5.0 * s, spread: 1.9 * s, r: 1.25 * s, look: look,
                     fill: eyeFill,
                     glint: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95))
    }

    // MARK: - 5A: Suit Spider (Classic Suit + Dynamic Squinting Lenses)

    private static func drawSuitSpiderBody(in ctx: CGContext, s: CGFloat, breath: CGFloat, squint: CGFloat, abdomenLag: CGFloat) {
        let abdLen = 13.6 * s * breath
        let abdWid = 10.8 * s * breath
        let abdX = -10.8 * s
        let abdRect = CGRect(x: abdX - abdLen * 0.5, y: -abdWid * 0.5, width: abdLen, height: abdWid)

        ctx.saveGState()
        ctx.translateBy(x: -4.5 * s, y: 0)
        ctx.rotate(by: abdomenLag)
        ctx.translateBy(x: 4.5 * s, y: 0)

        // Royal cobalt-blue abdomen with vibrant crimson webbed center stripe
        ctx.setFillColor(CGColor(srgbRed: 0.09, green: 0.29, blue: 0.77, alpha: 0.99))
        ctx.fillEllipse(in: abdRect)

        ctx.saveGState()
        ctx.addEllipse(in: abdRect)
        ctx.clip()
        let stripeH = abdWid * 0.46
        ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.10, blue: 0.16, alpha: 0.99))
        ctx.fill(CGRect(x: abdRect.minX, y: -stripeH * 0.5, width: abdRect.width, height: stripeH))

        ctx.setStrokeColor(CGColor(srgbRed: 0.06, green: 0.06, blue: 0.08, alpha: 0.92))
        ctx.setLineWidth(0.75 * s)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: abdRect.minX, y: -stripeH * 0.5))
        ctx.addLine(to: CGPoint(x: abdRect.maxX, y: -stripeH * 0.5))
        ctx.move(to: CGPoint(x: abdRect.minX, y: stripeH * 0.5))
        ctx.addLine(to: CGPoint(x: abdRect.maxX, y: stripeH * 0.5))
        for frac in [0.25, 0.5, 0.75] {
            let rx = abdRect.minX + abdRect.width * CGFloat(frac)
            ctx.move(to: CGPoint(x: rx, y: -stripeH * 0.5))
            ctx.addLine(to: CGPoint(x: rx, y: stripeH * 0.5))
        }
        ctx.strokePath()
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(srgbRed: 0.06, green: 0.06, blue: 0.08, alpha: 0.92))
        ctx.setLineWidth(0.95 * s)
        ctx.strokeEllipse(in: abdRect)
        ctx.restoreGState()

        // Crimson cephalothorax with subtle black web lines
        let cephRect = CGRect(x: -5.2 * s, y: -6.2 * s, width: 12.6 * s, height: 12.4 * s)
        ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.10, blue: 0.16, alpha: 0.99))
        ctx.fillEllipse(in: cephRect)
        ctx.setStrokeColor(CGColor(srgbRed: 0.06, green: 0.06, blue: 0.08, alpha: 0.92))
        ctx.strokeEllipse(in: cephRect)

        // Dynamic Spider-Man white eye lenses (squint when stalking or hunting, widen when startled).
        let lensSpread = (1.0 - squint * 0.35)
        for side in [-1.0, 1.0] {
            let sd = CGFloat(side)
            let p1 = CGPoint(x: 6.4 * s, y: sd * 0.9 * s)
            let p2 = CGPoint(x: 2.2 * s, y: sd * (4.6 * lensSpread) * s)
            let ctrlOut = CGPoint(x: 6.6 * s, y: sd * (4.2 * lensSpread) * s)
            let ctrlIn = CGPoint(x: 3.4 * s, y: sd * 1.4 * s)

            ctx.beginPath()
            ctx.move(to: p1)
            ctx.addQuadCurve(to: p2, control: ctrlOut)
            ctx.addQuadCurve(to: p1, control: ctrlIn)
            ctx.closePath()
            ctx.setFillColor(CGColor(srgbRed: 0.99, green: 0.99, blue: 1.0, alpha: 1.0))
            ctx.setStrokeColor(CGColor(srgbRed: 0.05, green: 0.05, blue: 0.07, alpha: 0.98))
            ctx.setLineWidth(1.05 * s)
            ctx.drawPath(using: .fillStroke)
        }
    }

    private static func drawTinyEyes(
        in ctx: CGContext,
        x: CGFloat,
        spread: CGFloat,
        r: CGFloat,
        look: Vec2,
        fill: CGColor,
        glint: CGColor
    ) {
        let gx = CGFloat(look.x) * r * 0.35
        let gy = CGFloat(look.y) * r * 0.35
        for side in [-1.0, 1.0] {
            let ey = CGFloat(side) * spread
            ctx.setFillColor(fill)
            ctx.fillEllipse(in: CGRect(x: x - r, y: ey - r, width: r * 2, height: r * 2))
            let gr = r * 0.42
            ctx.setFillColor(glint)
            ctx.fillEllipse(in: CGRect(x: x + gx - gr, y: ey + gy - gr, width: gr * 2, height: gr * 2))
        }
    }
}
