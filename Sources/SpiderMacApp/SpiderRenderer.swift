import AppKit
import CoreGraphics
import SpiderCore

enum SpiderRenderer {
    static let sRGBSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    static let gnatBodyColor = CGColor(srgbRed: 0.14, green: 0.14, blue: 0.16, alpha: 0.92)
    static let silkHaloColor = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1.0)
    @MainActor static let fireflyGradient: CGGradient = {
        let colors = [
            CGColor(srgbRed: 1.0, green: 0.88, blue: 0.30, alpha: 0.90),
            CGColor(srgbRed: 1.0, green: 0.88, blue: 0.30, alpha: 0.0)
        ] as CFArray
        return CGGradient(colorsSpace: sRGBSpace, colors: colors, locations: [0.0, 1.0])!
    }()

    static let orbWeaverFemur = CGColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 0.98)
    static let orbWeaverTibia = CGColor(srgbRed: 0.03, green: 0.03, blue: 0.04, alpha: 0.98)
    static let orbWeaverTarsus = CGColor(srgbRed: 0.02, green: 0.02, blue: 0.025, alpha: 0.95)
    static let jumpingFemur = CGColor(srgbRed: 0.11, green: 0.11, blue: 0.13, alpha: 0.99)
    static let jumpingTibia = CGColor(srgbRed: 0.16, green: 0.16, blue: 0.18, alpha: 0.99)
    static let jumpingTarsus = CGColor(srgbRed: 0.08, green: 0.08, blue: 0.10, alpha: 0.98)
    static let radioactiveFemur = CGColor(srgbRed: 0.06, green: 0.16, blue: 0.22, alpha: 0.98)
    static let radioactiveTibia = CGColor(srgbRed: 0.10, green: 0.24, blue: 0.32, alpha: 0.98)
    static let radioactiveTarsus = CGColor(srgbRed: 0.04, green: 0.10, blue: 0.15, alpha: 0.96)

    /// Dark in the middle and gone at the edge, for the ground under a spider.
    @MainActor static let groundShadow = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        colors: [CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1), CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.72), CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0)] as CFArray,
        locations: [0, 0.45, 1]
    )!

    @MainActor static func renderWeb(
        simulation sim: WorldSimulation,
        in ctx: CGContext,
        isDarkMode: Bool
    ) {
        ctx.saveGState()
        if sim.settings.lowResMode {
            drawLowResWeb(sim: sim, in: ctx, isDarkMode: isDarkMode)
        } else {
            ctx.setAllowsAntialiasing(true)
            ctx.setShouldAntialias(true)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            drawWeb(sim: sim, in: ctx, isDarkMode: isDarkMode)
        }
        ctx.restoreGState()
    }

    @MainActor static func renderLive(
        simulation sim: WorldSimulation,
        in ctx: CGContext,
        isDarkMode: Bool
    ) {
        ctx.saveGState()
        let isLowRes = sim.settings.lowResMode
        ctx.setAllowsAntialiasing(!isLowRes)
        ctx.setShouldAntialias(!isLowRes)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // Moving silk is drawn over the cached web.
        if isLowRes {
            drawLowResLiveWeb(sim: sim, in: ctx, isDarkMode: isDarkMode)
        } else {
            drawLiveWeb(sim: sim, in: ctx, isDarkMode: isDarkMode)
        }

        if sim.hasSpiders {
            if let anchor = sim.spider.draglineAnchor {
                if isLowRes {
                    drawLowResSilkLine(from: anchor, to: sim.spider.position, sim: sim, isDarkMode: isDarkMode, in: ctx)
                } else {
                    drawSilkLine(from: anchor, to: sim.spider.position, sim: sim, isDarkMode: isDarkMode, in: ctx)
                }
            }
            if let zipEnd = sim.spider.webZipLineEnd {
                if isLowRes {
                    drawLowResSilkLine(from: sim.spider.position, to: zipEnd, sim: sim, isDarkMode: isDarkMode, in: ctx)
                } else if sim.settings.species == .suitSpider && sim.spider.suitVariant == .symbiote {
                    drawSymbioteTendril(from: sim.spider.position, to: zipEnd, time: sim.elapsedTime, in: ctx)
                } else {
                    drawSilkLine(from: sim.spider.position, to: zipEnd, sim: sim, isDarkMode: isDarkMode, in: ctx)
                }
            }
        }
        for comp in sim.companions {
            if let anchor = comp.agent.draglineAnchor {
                if isLowRes {
                    drawLowResSilkLine(from: anchor, to: comp.agent.position, sim: sim, isDarkMode: isDarkMode, in: ctx)
                } else {
                    drawSilkLine(from: anchor, to: comp.agent.position, sim: sim, isDarkMode: isDarkMode, in: ctx)
                }
            }
            if let zipEnd = comp.agent.webZipLineEnd {
                if isLowRes {
                    drawLowResSilkLine(from: comp.agent.position, to: zipEnd, sim: sim, isDarkMode: isDarkMode, in: ctx)
                } else if comp.species == .suitSpider && comp.agent.suitVariant == .symbiote {
                    drawSymbioteTendril(from: comp.agent.position, to: zipEnd, time: sim.elapsedTime, in: ctx)
                } else {
                    drawSilkLine(from: comp.agent.position, to: zipEnd, sim: sim, isDarkMode: isDarkMode, in: ctx)
                }
            }
        }

        if isLowRes {
            drawLowResBugs(sim: sim, in: ctx)
        } else {
            drawBugs(sim: sim, in: ctx)
        }

        let primaryCustom = sim.primaryCustomId.flatMap { CustomSpiderPreset.resolve(id: $0, in: sim.settings.customSpiders) }

        let resolvedCompanions = sim.companions.map { comp in
            (comp, comp.customId.flatMap { CustomSpiderPreset.resolve(id: $0, in: sim.settings.customSpiders) })
        }
        if sim.hasSpiders {
            if isLowRes {
                drawLowResVenom(agent: sim.spider, scale: sim.settings.sizeScale, in: ctx)
                drawLowResHairPuffs(agent: sim.spider, in: ctx)
                drawLowResEnderParticles(agent: sim.spider, in: ctx)
                drawLowResIsotopeMotes(agent: sim.spider, custom: primaryCustom, in: ctx)
            } else {
                drawVenom(agent: sim.spider, scale: sim.settings.sizeScale, in: ctx)
                drawHairPuffs(agent: sim.spider, in: ctx)
                drawEnderParticles(agent: sim.spider, in: ctx)
                drawIsotopeMotes(agent: sim.spider, custom: primaryCustom, in: ctx)
            }
        }
        for (comp, compCustom) in resolvedCompanions {
            if isLowRes {
                drawLowResVenom(agent: comp.agent, scale: sim.settings.sizeScale * comp.agent.scaleMultiplier, in: ctx)
                drawLowResHairPuffs(agent: comp.agent, in: ctx)
                drawLowResEnderParticles(agent: comp.agent, in: ctx)
                drawLowResIsotopeMotes(agent: comp.agent, custom: compCustom, in: ctx)
            } else {
                drawVenom(agent: comp.agent, scale: sim.settings.sizeScale * comp.agent.scaleMultiplier, in: ctx)
                drawHairPuffs(agent: comp.agent, in: ctx)
                drawEnderParticles(agent: comp.agent, in: ctx)
                drawIsotopeMotes(agent: comp.agent, custom: compCustom, in: ctx)
            }
        }
        drawCursorRadiation(sim: sim, in: ctx)
        if sim.isLureActive && sim.bounds.contains(sim.cursorPosition) {
            drawFireflyLure(at: sim.cursorPosition, time: sim.elapsedTime, in: ctx)
        }

        for (companion, customPreset) in resolvedCompanions {
            if isLowRes {
                drawLowResSpider(
                    agent: companion.agent,
                    species: companion.species,
                    custom: customPreset,
                    scale: sim.settings.sizeScale * companion.agent.scaleMultiplier,
                    elapsedTime: sim.elapsedTime,
                    in: ctx,
                    isDarkMode: isDarkMode
                )
            } else {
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
        }
        if sim.hasSpiders {
            if isLowRes {
                drawLowResSpider(
                    agent: sim.spider,
                    species: sim.settings.species,
                    custom: primaryCustom,
                    scale: sim.settings.sizeScale,
                    elapsedTime: sim.elapsedTime,
                    in: ctx,
                    isDarkMode: isDarkMode
                )
            } else {
                drawSpider(
                    agent: sim.spider,
                    species: sim.settings.species,
                    custom: primaryCustom,
                    scale: sim.settings.sizeScale,
                    elapsedTime: sim.elapsedTime,
                    in: ctx,
                    isDarkMode: isDarkMode
                )
            }
        }

        ctx.restoreGState()
    }

    struct WebSnapshot {
        private var nodePositions: [Vec2] = []
        private var staticStrands: [Bool] = []
        private var tetherPoints: [Vec2] = []
        private var cocoonPositions: [Vec2] = []
        private var nodeCount = -1
        private var strandCount = -1
        private var cocoonCount = -1
        private var tetherCount = -1
        private var webOpacity = -1.0
        private var sizeScale = -1.0
        private var silkTint: SilkTint?
        private var species: SpiderSpecies?
        private var homeCorner: HomeCorner?
        private var lowResMode = false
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
            redraw = redraw || cocoonCount != web.cachedCocoons.count || tetherCount != web.windowTethers.count
            redraw = redraw || webOpacity != sim.settings.webOpacity || sizeScale != sim.settings.sizeScale || silkTint != sim.settings.silkTint
            redraw = redraw || species != sim.settings.species || homeCorner != sim.settings.homeCorner
            redraw = redraw || lowResMode != sim.settings.lowResMode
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
            if !redraw && web.cachedCocoons.contains(where: { $0.life < 30.0 }) && now - lastRasterTime >= 0.5 {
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
            nodeCount = web.nodes.count
            strandCount = web.strands.count
            cocoonCount = web.cachedCocoons.count
            tetherCount = web.windowTethers.count
            webOpacity = sim.settings.webOpacity
            sizeScale = sim.settings.sizeScale
            silkTint = sim.settings.silkTint
            species = sim.settings.species
            homeCorner = sim.settings.homeCorner
            lowResMode = sim.settings.lowResMode
            darkMode = isDarkMode
            self.size = size
            self.scale = scale
            lastRasterTime = now
            return true
        }
    }

    @MainActor static var cachedMorningCheckTime: CFAbsoluteTime = 0
    @MainActor static var cachedIsMorning: Bool = false
}
