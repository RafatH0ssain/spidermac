import AppKit
import CoreGraphics
import SpiderCore

enum SpiderRenderer {
    static func render(
        simulation sim: WorldSimulation,
        in ctx: CGContext,
        viewBounds: CGRect,
        isDarkMode: Bool
    ) {
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // 1. Render Verlet silk web
        drawWeb(sim: sim, in: ctx, isDarkMode: isDarkMode)

        // 2. Render live silk dragline (when weaving, fleeing, or dangling)
        if let anchor = sim.spider.draglineAnchor {
            drawDragline(from: anchor, to: sim.spider.position, sim: sim, in: ctx, isDarkMode: isDarkMode)
        }

        // 3. Render ambient / trapped / wrapped bugs
        drawBugs(sim: sim, in: ctx)

        // 4. Render spider (shadow, 8 procedural IK legs, species body & eyes)
        drawSpider(sim: sim, in: ctx, isDarkMode: isDarkMode)

        ctx.restoreGState()
    }

    // MARK: - Web Rendering

    private static func drawWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        guard opacity > 0.01 else { return }

        let baseColor: (r: CGFloat, g: CGFloat, b: CGFloat)
        switch sim.settings.species {
        case .inkMinimal:
            baseColor = isDarkMode ? (0.85, 0.87, 0.90) : (0.18, 0.20, 0.24)
        case .radioactiveOrigin:
            baseColor = isDarkMode ? (0.76, 0.90, 1.0) : (0.38, 0.50, 0.65)
        case .suitSpider:
            baseColor = isDarkMode ? (0.94, 0.96, 1.0) : (0.28, 0.30, 0.36)
        case .orbWeaver, .jumpingSpider:
            baseColor = isDarkMode ? (0.90, 0.93, 0.97) : (0.42, 0.45, 0.50)
        }

        for strand in web.strands where strand.isActive {
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let glowBoost = strand.glow * 0.45 + strand.tension * 0.2
            let alpha = CGFloat(Math2D.clamp(
                opacity * (strand.kind == .spiral ? 0.52 : 0.72) + glowBoost,
                min: 0.08,
                max: 0.96
            ))

            ctx.setStrokeColor(CGColor(
                srgbRed: baseColor.r,
                green: baseColor.g,
                blue: baseColor.b,
                alpha: alpha
            ))
            ctx.setLineWidth(strand.kind == .anchor ? 1.15 : (strand.kind == .spoke ? 0.95 : 0.72))

            ctx.beginPath()
            ctx.move(to: CGPoint(x: a.x, y: a.y))
            ctx.addLine(to: CGPoint(x: b.x, y: b.y))
            ctx.strokePath()
        }

        // Subtle dewdrop glints at select interior junctions
        if opacity > 0.35 && sim.settings.species != .inkMinimal {
            let dewAlpha = CGFloat(opacity * 0.32)
            ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.97, blue: 1.0, alpha: dewAlpha))
            for node in web.nodes where !node.isPinned && !node.isHub && (node.id % 5 == 0) {
                // Only draw dewdrop if at least one adjacent strand is built
                let hasBuilt = web.strands.contains { $0.isActive && ($0.a == node.id || $0.b == node.id) }
                guard hasBuilt else { continue }
                let r: CGFloat = 1.4
                ctx.fillEllipse(in: CGRect(x: node.position.x - r, y: node.position.y - r, width: r * 2, height: r * 2))
            }
        }

        // Dangling torn threads
        for thread in web.danglingThreads {
            guard thread.anchorNode < web.nodes.count else { continue }
            let anchor = web.nodes[thread.anchorNode].position
            let fade = Math2D.clamp(thread.life / 8.0, min: 0, max: 1)
            ctx.setStrokeColor(CGColor(
                srgbRed: baseColor.r,
                green: baseColor.g,
                blue: baseColor.b,
                alpha: CGFloat(opacity * 0.55 * fade)
            ))
            ctx.setLineWidth(0.75)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: anchor.x, y: anchor.y))
            ctx.addLine(to: CGPoint(x: thread.tip.x, y: thread.tip.y))
            ctx.strokePath()
        }
    }

    private static func drawDragline(
        from anchor: Vec2,
        to spiderPos: Vec2,
        sim: WorldSimulation,
        in ctx: CGContext,
        isDarkMode: Bool
    ) {
        let alpha = CGFloat(max(0.35, sim.settings.webOpacity * 0.85))
        let color: CGColor = isDarkMode
            ? CGColor(srgbRed: 0.92, green: 0.96, blue: 1.0, alpha: alpha)
            : CGColor(srgbRed: 0.35, green: 0.38, blue: 0.44, alpha: alpha)
        ctx.setStrokeColor(color)
        ctx.setLineWidth(0.85)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: anchor.x, y: anchor.y))
        ctx.addLine(to: CGPoint(x: spiderPos.x, y: spiderPos.y))
        ctx.strokePath()
    }

    // MARK: - Bugs Rendering

    private static func drawBugs(sim: WorldSimulation, in ctx: CGContext) {
        for bug in sim.bugs.bugs {
            ctx.saveGState()
            ctx.translateBy(x: bug.position.x, y: bug.position.y)

            let wingFlap = sin(bug.wingPhase) * 0.55
            switch bug.kind {
            case .gnat:
                ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.16, blue: 0.18, alpha: 0.9))
                ctx.fillEllipse(in: CGRect(x: -2.0, y: -1.6, width: 4.0, height: 3.2))
                ctx.setFillColor(CGColor(srgbRed: 0.88, green: 0.92, blue: 0.98, alpha: 0.55))
                ctx.fillEllipse(in: CGRect(x: -3.8, y: 0.6 + wingFlap * 1.4, width: 3.4, height: 1.9))
                ctx.fillEllipse(in: CGRect(x: 0.4, y: 0.6 - wingFlap * 1.4, width: 3.4, height: 1.9))

            case .moth:
                ctx.setFillColor(CGColor(srgbRed: 0.86, green: 0.82, blue: 0.72, alpha: 0.88))
                ctx.fillEllipse(in: CGRect(x: -6.0, y: -1.5 + wingFlap * 2.5, width: 5.8, height: 3.8))
                ctx.fillEllipse(in: CGRect(x: 0.2, y: -1.5 - wingFlap * 2.5, width: 5.8, height: 3.8))
                ctx.setFillColor(CGColor(srgbRed: 0.36, green: 0.30, blue: 0.24, alpha: 0.95))
                ctx.fillEllipse(in: CGRect(x: -1.6, y: -3.2, width: 3.2, height: 6.4))

            case .firefly:
                let pulse = 0.55 + 0.45 * sin(sim.elapsedTime * 5.0 + Double(bug.id))
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.88, blue: 0.32, alpha: CGFloat(0.28 * pulse)))
                ctx.fillEllipse(in: CGRect(x: -7.5, y: -7.5, width: 15.0, height: 15.0))
                ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.94, blue: 0.45, alpha: CGFloat(0.92 * pulse)))
                ctx.fillEllipse(in: CGRect(x: -2.4, y: -2.4, width: 4.8, height: 4.8))
            }

            if case .wrapped(let progress) = bug.state {
                let r = CGFloat(3.5 + progress * 2.8)
                ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.97, blue: 1.0, alpha: CGFloat(0.35 + progress * 0.55)))
                ctx.fillEllipse(in: CGRect(x: -r, y: -r * 0.85, width: r * 2, height: r * 1.7))
            }

            ctx.restoreGState()
        }
    }

    // MARK: - Spider Rendering (5 Species)

    private struct SpiderPalette {
        let legPrimary: CGColor
        let legSecondary: CGColor
        let legJoint: CGColor
        let cephFill: CGColor
        let abdomenFill: CGColor
        let accentFill: CGColor
        let outline: CGColor
        let eyeFill: CGColor
        let eyeGlint: CGColor
        let glowColor: CGColor?
    }

    private static func palette(for species: SpiderSpecies, isDarkMode: Bool, time: Double) -> SpiderPalette {
        switch species {
        case .orbWeaver:
            return SpiderPalette(
                legPrimary: CGColor(srgbRed: 0.20, green: 0.14, blue: 0.11, alpha: 0.96),
                legSecondary: CGColor(srgbRed: 0.34, green: 0.22, blue: 0.14, alpha: 0.96),
                legJoint: CGColor(srgbRed: 0.56, green: 0.36, blue: 0.20, alpha: 0.95),
                cephFill: CGColor(srgbRed: 0.23, green: 0.16, blue: 0.12, alpha: 0.98),
                abdomenFill: CGColor(srgbRed: 0.31, green: 0.20, blue: 0.13, alpha: 0.98),
                accentFill: CGColor(srgbRed: 0.85, green: 0.64, blue: 0.34, alpha: 0.85),
                outline: CGColor(srgbRed: 0.10, green: 0.07, blue: 0.05, alpha: 0.85),
                eyeFill: CGColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 1.0),
                eyeGlint: CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.85),
                glowColor: nil
            )

        case .jumpingSpider:
            return SpiderPalette(
                legPrimary: CGColor(srgbRed: 0.18, green: 0.16, blue: 0.15, alpha: 0.98),
                legSecondary: CGColor(srgbRed: 0.32, green: 0.28, blue: 0.25, alpha: 0.98),
                legJoint: CGColor(srgbRed: 0.78, green: 0.72, blue: 0.64, alpha: 0.90),
                cephFill: CGColor(srgbRed: 0.16, green: 0.15, blue: 0.15, alpha: 0.99),
                abdomenFill: CGColor(srgbRed: 0.20, green: 0.18, blue: 0.17, alpha: 0.99),
                accentFill: CGColor(srgbRed: 0.92, green: 0.86, blue: 0.76, alpha: 0.92),
                outline: CGColor(srgbRed: 0.08, green: 0.08, blue: 0.08, alpha: 0.90),
                eyeFill: CGColor(srgbRed: 0.02, green: 0.03, blue: 0.04, alpha: 1.0),
                eyeGlint: CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.95),
                glowColor: nil
            )

        case .inkMinimal:
            if isDarkMode {
                return SpiderPalette(
                    legPrimary: CGColor(srgbRed: 0.92, green: 0.93, blue: 0.95, alpha: 0.94),
                    legSecondary: CGColor(srgbRed: 0.84, green: 0.86, blue: 0.90, alpha: 0.94),
                    legJoint: CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.95),
                    cephFill: CGColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 0.96),
                    abdomenFill: CGColor(srgbRed: 0.90, green: 0.91, blue: 0.94, alpha: 0.96),
                    accentFill: CGColor(srgbRed: 0.15, green: 0.16, blue: 0.18, alpha: 0.75),
                    outline: CGColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 0.55),
                    eyeFill: CGColor(srgbRed: 0.10, green: 0.11, blue: 0.13, alpha: 1.0),
                    eyeGlint: CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.9),
                    glowColor: nil
                )
            } else {
                return SpiderPalette(
                    legPrimary: CGColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 0.94),
                    legSecondary: CGColor(srgbRed: 0.16, green: 0.17, blue: 0.21, alpha: 0.94),
                    legJoint: CGColor(srgbRed: 0.28, green: 0.30, blue: 0.35, alpha: 0.9),
                    cephFill: CGColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 0.96),
                    abdomenFill: CGColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 0.96),
                    accentFill: CGColor(srgbRed: 0.94, green: 0.95, blue: 0.98, alpha: 0.8),
                    outline: CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.35),
                    eyeFill: CGColor(srgbRed: 0.95, green: 0.96, blue: 0.98, alpha: 0.95),
                    eyeGlint: CGColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 0.9),
                    glowColor: nil
                )
            }

        case .radioactiveOrigin:
            // Inspired by the iconic genetically engineered blue-and-red Oscorp/comic spider
            let pulse = 0.22 + 0.12 * sin(time * 4.2)
            return SpiderPalette(
                legPrimary: CGColor(srgbRed: 0.08, green: 0.26, blue: 0.68, alpha: 0.98),
                legSecondary: CGColor(srgbRed: 0.78, green: 0.10, blue: 0.18, alpha: 0.98),
                legJoint: CGColor(srgbRed: 0.26, green: 0.85, blue: 1.0, alpha: 0.92),
                cephFill: CGColor(srgbRed: 0.09, green: 0.22, blue: 0.56, alpha: 0.99),
                abdomenFill: CGColor(srgbRed: 0.07, green: 0.16, blue: 0.44, alpha: 0.99),
                accentFill: CGColor(srgbRed: 0.92, green: 0.14, blue: 0.20, alpha: 0.98),
                outline: CGColor(srgbRed: 0.04, green: 0.08, blue: 0.22, alpha: 0.90),
                eyeFill: CGColor(srgbRed: 0.05, green: 0.92, blue: 1.0, alpha: 0.96),
                eyeGlint: CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.95),
                glowColor: CGColor(srgbRed: 0.20, green: 0.82, blue: 1.0, alpha: CGFloat(pulse))
            )

        case .suitSpider:
            // Classic Spider-Man red & cobalt blue suit colors with black web lines & white eye lenses
            return SpiderPalette(
                legPrimary: CGColor(srgbRed: 0.86, green: 0.11, blue: 0.16, alpha: 0.99),
                legSecondary: CGColor(srgbRed: 0.09, green: 0.30, blue: 0.76, alpha: 0.99),
                legJoint: CGColor(srgbRed: 0.08, green: 0.08, blue: 0.10, alpha: 0.95),
                cephFill: CGColor(srgbRed: 0.88, green: 0.11, blue: 0.16, alpha: 0.99),
                abdomenFill: CGColor(srgbRed: 0.10, green: 0.32, blue: 0.78, alpha: 0.99),
                accentFill: CGColor(srgbRed: 0.88, green: 0.11, blue: 0.16, alpha: 0.99),
                outline: CGColor(srgbRed: 0.07, green: 0.07, blue: 0.09, alpha: 0.92),
                eyeFill: CGColor(srgbRed: 0.98, green: 0.99, blue: 1.0, alpha: 1.0),
                eyeGlint: CGColor(srgbRed: 0.06, green: 0.06, blue: 0.08, alpha: 1.0),
                glowColor: nil
            )
        }
    }

    private static func drawSpider(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let spider = sim.spider
        let species = sim.settings.species
        let profile = species.profile
        let scale = sim.settings.sizeScale
        let pal = palette(for: species, isDarkMode: isDarkMode, time: sim.elapsedTime)

        let bodyPos = Vec2(x: spider.position.x, y: spider.position.y + spider.hopOffset)
        let breath = 1.0 + sin(spider.breathPhase) * 0.035

        // Soft ground shadow (shifts slightly down-right and softens during hop)
        let shadowAlpha: CGFloat = CGFloat(Math2D.clamp(0.24 - spider.hopOffset * 0.004, min: 0.06, max: 0.24))
        ctx.saveGState()
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: shadowAlpha))
        let shadowR = CGFloat((profile.bodyRadius + 5.0) * scale)
        ctx.fillEllipse(in: CGRect(
            x: spider.position.x - shadowR * 0.9 + 2.5,
            y: spider.position.y - shadowR * 0.7 - 3.5,
            width: shadowR * 1.8,
            height: shadowR * 1.4
        ))
        ctx.restoreGState()

        // Optional subtle radioactive halo for Radioactive Origin
        if let glow = pal.glowColor {
            let haloR = CGFloat(19.0 * scale)
            ctx.setFillColor(glow)
            ctx.fillEllipse(in: CGRect(
                x: bodyPos.x - haloR,
                y: bodyPos.y - haloR,
                width: haloR * 2,
                height: haloR * 2
            ))
        }

        // 1. Draw 8 procedural IK legs
        let femurWidth = CGFloat((species == .jumpingSpider ? 2.5 : 1.9) * scale)
        let tibiaWidth = CGFloat((species == .jumpingSpider ? 1.8 : 1.25) * scale)

        for leg in spider.ik.legs {
            let hip = Vec2(x: leg.worldHip.x, y: leg.worldHip.y + spider.hopOffset)
            let lift = leg.liftAmount * 4.0 * scale
            let knee = Vec2(x: leg.worldKnee.x, y: leg.worldKnee.y + spider.hopOffset + lift)
            let foot = Vec2(x: leg.worldFoot.x, y: leg.worldFoot.y + spider.hopOffset * 0.65 + lift * 0.4)

            // Femur (hip -> knee)
            ctx.setStrokeColor(pal.legPrimary)
            ctx.setLineWidth(femurWidth)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: hip.x, y: hip.y))
            ctx.addLine(to: CGPoint(x: knee.x, y: knee.y))
            ctx.strokePath()

            // Tibia/tarsus (knee -> foot)
            ctx.setStrokeColor(pal.legSecondary)
            ctx.setLineWidth(tibiaWidth)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: knee.x, y: knee.y))
            ctx.addLine(to: CGPoint(x: foot.x, y: foot.y))
            ctx.strokePath()

            // Tiny joint accent
            let jr = CGFloat(1.1 * scale)
            ctx.setFillColor(pal.legJoint)
            ctx.fillEllipse(in: CGRect(x: knee.x - jr, y: knee.y - jr, width: jr * 2, height: jr * 2))
        }

        // 2. Draw body in spider-local coordinates (+X forward)
        ctx.saveGState()
        ctx.translateBy(x: bodyPos.x, y: bodyPos.y)
        ctx.rotate(by: CGFloat(spider.heading))

        let cephR = CGFloat(profile.bodyRadius * scale)
        let abdLen = CGFloat(profile.abdomenLength * scale * breath)
        let abdWid = CGFloat(profile.abdomenWidth * scale * breath)
        let abdCenterX = -cephR * 0.72 - abdLen * 0.52

        // Pedipalps in front of cephalothorax
        ctx.setStrokeColor(pal.legPrimary)
        ctx.setLineWidth(CGFloat(1.5 * scale))
        for side in [-1.0, 1.0] {
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cephR * 0.65, y: CGFloat(side) * cephR * 0.35))
            ctx.addQuadCurve(
                to: CGPoint(x: cephR * 1.28, y: CGFloat(side) * cephR * 0.18),
                control: CGPoint(x: cephR * 1.12, y: CGFloat(side) * cephR * 0.52)
            )
            ctx.strokePath()
        }

        // Abdomen
        let abdRect = CGRect(
            x: abdCenterX - abdLen * 0.5,
            y: -abdWid * 0.5,
            width: abdLen,
            height: abdWid
        )
        ctx.setFillColor(pal.abdomenFill)
        ctx.fillEllipse(in: abdRect)
        ctx.setStrokeColor(pal.outline)
        ctx.setLineWidth(CGFloat(0.9 * scale))
        ctx.strokeEllipse(in: abdRect)

        // Species-specific abdomen markings
        drawAbdomenMarkings(
            species: species,
            abdRect: abdRect,
            pal: pal,
            scale: scale,
            in: ctx
        )

        // Cephalothorax
        let cephRect = CGRect(
            x: -cephR * 0.85,
            y: -cephR * 0.82,
            width: cephR * 1.85,
            height: cephR * 1.64
        )
        ctx.setFillColor(pal.cephFill)
        ctx.fillEllipse(in: cephRect)
        ctx.setStrokeColor(pal.outline)
        ctx.setLineWidth(CGFloat(0.9 * scale))
        ctx.strokeEllipse(in: cephRect)

        // Suit Spider: crisp black web lines over the red cephalothorax
        if species == .suitSpider {
            ctx.saveGState()
            ctx.addEllipse(in: cephRect)
            ctx.clip()
            ctx.setStrokeColor(pal.outline)
            ctx.setLineWidth(CGFloat(0.65 * scale))
            for angle in stride(from: -Double.pi, to: Double.pi, by: Double.pi / 4.0) {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: cephRect.midX, y: cephRect.midY))
                ctx.addLine(to: CGPoint(
                    x: cephRect.midX + cos(angle) * cephR * 1.2,
                    y: cephRect.midY + sin(angle) * cephR * 1.2
                ))
                ctx.strokePath()
            }
            ctx.strokeEllipse(in: cephRect.insetBy(dx: cephR * 0.35, dy: cephR * 0.35))
            ctx.restoreGState()
        }

        // Eyes (with cursor-tracking pupil shift)
        let localLook = (spider.lookTarget - spider.position).rotated(by: -spider.heading)
        let lookDir = localLook.normalized
        drawEyes(
            species: species,
            cephR: cephR,
            lookDir: lookDir,
            pal: pal,
            scale: scale,
            in: ctx
        )

        ctx.restoreGState()
    }

    private static func drawAbdomenMarkings(
        species: SpiderSpecies,
        abdRect: CGRect,
        pal: SpiderPalette,
        scale: Double,
        in ctx: CGContext
    ) {
        ctx.saveGState()
        ctx.addEllipse(in: abdRect)
        ctx.clip()

        let cx = abdRect.midX
        let cy = abdRect.midY
        let w = abdRect.width
        let h = abdRect.height

        switch species {
        case .orbWeaver:
            // Golden chevron markings
            ctx.setStrokeColor(pal.accentFill)
            ctx.setLineWidth(CGFloat(1.25 * scale))
            for offset in [-0.18, 0.04, 0.24] {
                let x = cx + w * offset
                ctx.beginPath()
                ctx.move(to: CGPoint(x: x - w * 0.10, y: cy - h * 0.24))
                ctx.addLine(to: CGPoint(x: x + w * 0.06, y: cy))
                ctx.addLine(to: CGPoint(x: x - w * 0.10, y: cy + h * 0.24))
                ctx.strokePath()
            }

        case .jumpingSpider:
            // Classic salticid pale dorsal spots
            ctx.setFillColor(pal.accentFill)
            let spotR = w * 0.12
            ctx.fillEllipse(in: CGRect(x: cx - spotR * 0.8, y: cy - spotR * 0.8, width: spotR * 1.6, height: spotR * 1.6))
            ctx.fillEllipse(in: CGRect(x: cx - w * 0.26, y: cy - h * 0.24, width: spotR * 1.1, height: spotR * 1.1))
            ctx.fillEllipse(in: CGRect(x: cx - w * 0.26, y: cy + h * 0.24 - spotR * 1.1, width: spotR * 1.1, height: spotR * 1.1))

        case .inkMinimal:
            // Single clean minimalist dot
            ctx.setFillColor(pal.accentFill)
            let r = w * 0.11
            ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))

        case .radioactiveOrigin:
            // Iconic crimson dorsal hourglass / diamond + iridescent cyan sheen
            ctx.setFillColor(pal.accentFill)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx + w * 0.28, y: cy))
            ctx.addLine(to: CGPoint(x: cx, y: cy - h * 0.26))
            ctx.addLine(to: CGPoint(x: cx - w * 0.30, y: cy))
            ctx.addLine(to: CGPoint(x: cx, y: cy + h * 0.26))
            ctx.closePath()
            ctx.fillPath()

            // Iridescent metallic highlight
            ctx.setStrokeColor(pal.legJoint)
            ctx.setLineWidth(CGFloat(0.9 * scale))
            ctx.strokeEllipse(in: abdRect.insetBy(dx: w * 0.18, dy: h * 0.22))

        case .suitSpider:
            // Bold red center stripe with black web lines over cobalt blue abdomen
            let stripeRect = CGRect(x: abdRect.minX, y: cy - h * 0.25, width: w, height: h * 0.50)
            ctx.setFillColor(pal.accentFill)
            ctx.fill(stripeRect)

            ctx.setStrokeColor(pal.outline)
            ctx.setLineWidth(CGFloat(0.8 * scale))
            ctx.beginPath()
            ctx.move(to: CGPoint(x: abdRect.minX, y: cy - h * 0.25))
            ctx.addLine(to: CGPoint(x: abdRect.maxX, y: cy - h * 0.25))
            ctx.move(to: CGPoint(x: abdRect.minX, y: cy + h * 0.25))
            ctx.addLine(to: CGPoint(x: abdRect.maxX, y: cy + h * 0.25))
            // Cross web ribs
            for frac in [0.25, 0.5, 0.75] {
                let rx = abdRect.minX + w * frac
                ctx.move(to: CGPoint(x: rx, y: cy - h * 0.25))
                ctx.addLine(to: CGPoint(x: rx, y: cy + h * 0.25))
            }
            ctx.strokePath()
        }

        ctx.restoreGState()
    }

    private static func drawEyes(
        species: SpiderSpecies,
        cephR: CGFloat,
        lookDir: Vec2,
        pal: SpiderPalette,
        scale: Double,
        in ctx: CGContext
    ) {
        let glintShiftX = CGFloat(lookDir.x * 0.55 * scale)
        let glintShiftY = CGFloat(lookDir.y * 0.55 * scale)

        switch species {
        case .jumpingSpider:
            // Big expressive front eyes + smaller side eyes
            let mainR = CGFloat(2.05 * scale)
            let sideR = CGFloat(1.15 * scale)
            for side in [-1.0, 1.0] {
                let ex = cephR * 0.72
                let ey = CGFloat(side) * cephR * 0.28
                ctx.setFillColor(pal.eyeFill)
                ctx.fillEllipse(in: CGRect(x: ex - mainR, y: ey - mainR, width: mainR * 2, height: mainR * 2))
                ctx.setFillColor(pal.eyeGlint)
                let gr = mainR * 0.42
                ctx.fillEllipse(in: CGRect(
                    x: ex + glintShiftX - gr * 0.5,
                    y: ey + glintShiftY - gr * 0.5,
                    width: gr,
                    height: gr
                ))

                let sx = cephR * 0.52
                let sy = CGFloat(side) * cephR * 0.62
                ctx.setFillColor(pal.eyeFill)
                ctx.fillEllipse(in: CGRect(x: sx - sideR, y: sy - sideR, width: sideR * 2, height: sideR * 2))
            }

        case .suitSpider:
            // Classic angled white Spider-Man eye lenses with black rims
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: cephR * 0.90, y: s * cephR * 0.14))
                ctx.addQuadCurve(
                    to: CGPoint(x: cephR * 0.46, y: s * cephR * 0.58),
                    control: CGPoint(x: cephR * 0.92, y: s * cephR * 0.52)
                )
                ctx.addQuadCurve(
                    to: CGPoint(x: cephR * 0.90, y: s * cephR * 0.14),
                    control: CGPoint(x: cephR * 0.55, y: s * cephR * 0.22)
                )
                ctx.closePath()
                ctx.setFillColor(pal.eyeFill)
                ctx.fillPath()
                ctx.setStrokeColor(pal.eyeGlint)
                ctx.setLineWidth(CGFloat(0.95 * scale))
                ctx.beginPath()
                ctx.move(to: CGPoint(x: cephR * 0.90, y: s * cephR * 0.14))
                ctx.addQuadCurve(
                    to: CGPoint(x: cephR * 0.46, y: s * cephR * 0.58),
                    control: CGPoint(x: cephR * 0.92, y: s * cephR * 0.52)
                )
                ctx.addQuadCurve(
                    to: CGPoint(x: cephR * 0.90, y: s * cephR * 0.14),
                    control: CGPoint(x: cephR * 0.55, y: s * cephR * 0.22)
                )
                ctx.closePath()
                ctx.strokePath()
            }

        case .orbWeaver, .inkMinimal, .radioactiveOrigin:
            let r = CGFloat(1.25 * scale)
            for side in [-1.0, 1.0] {
                let ex = cephR * 0.72
                let ey = CGFloat(side) * cephR * 0.24
                ctx.setFillColor(pal.eyeFill)
                ctx.fillEllipse(in: CGRect(x: ex - r, y: ey - r, width: r * 2, height: r * 2))
                ctx.setFillColor(pal.eyeGlint)
                let gr = r * 0.45
                ctx.fillEllipse(in: CGRect(
                    x: ex + glintShiftX * 0.6 - gr * 0.5,
                    y: ey + glintShiftY * 0.6 - gr * 0.5,
                    width: gr,
                    height: gr
                ))
            }
        }
    }
}
