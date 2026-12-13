import AppKit
import CoreGraphics
import SpiderCore

extension SpiderRenderer {
    struct LegStyle {
        let femurColor: CGColor
        let tibiaColor: CGColor
        let tarsusColor: CGColor
        let jointColor: CGColor?
        let femurW: CGFloat
        let tibiaW: CGFloat
        let tarsusW: CGFloat
        let shadow: Bool
    }

    static func legStyle(for species: SpiderSpecies, scale: Double, isDarkMode: Bool) -> LegStyle {
        let s = CGFloat(scale)
        switch species {
        case .orbWeaver:
            return LegStyle(
                femurColor: orbWeaverFemur,
                tibiaColor: orbWeaverTibia,
                tarsusColor: orbWeaverTarsus,
                jointColor: orbWeaverJoint,
                femurW: 2.3 * s, tibiaW: 1.55 * s, tarsusW: 0.85 * s, shadow: true
            )
        case .jumpingSpider:
            return LegStyle(
                femurColor: jumpingFemur,
                tibiaColor: jumpingTibia,
                tarsusColor: jumpingTarsus,
                jointColor: jumpingJoint,
                femurW: 3.4 * s, tibiaW: 2.4 * s, tarsusW: 1.4 * s, shadow: true
            )
        case .inkMinimal:
            let ink = isDarkMode ? legInkDark : legInkLight
            return LegStyle(
                femurColor: ink, tibiaColor: ink, tarsusColor: ink,
                jointColor: nil, femurW: 2.5 * s, tibiaW: 1.45 * s, tarsusW: 0.6 * s, shadow: false
            )
        case .radioactiveOrigin:
            return LegStyle(
                femurColor: radioactiveFemur,
                tibiaColor: radioactiveTibia,
                tarsusColor: radioactiveTarsus,
                jointColor: radioactiveJoint,
                femurW: 2.35 * s, tibiaW: 1.65 * s, tarsusW: 0.85 * s, shadow: true
            )
        case .suitSpider:
            return LegStyle(
                femurColor: suitFemur,
                tibiaColor: suitTibia,
                tarsusColor: suitTarsus,
                jointColor: suitJoint,
                femurW: 2.55 * s, tibiaW: 1.8 * s, tarsusW: 1.0 * s, shadow: true
            )
        case .mossback:
            return LegStyle(
                femurColor: CGColor(srgbRed: 0.55, green: 0.55, blue: 0.51, alpha: 1),
                tibiaColor: CGColor(srgbRed: 0.43, green: 0.42, blue: 0.40, alpha: 1),
                tarsusColor: CGColor(srgbRed: 0.37, green: 0.51, blue: 0.25, alpha: 1),
                jointColor: nil,
                femurW: 2.2 * s, tibiaW: 2.2 * s, tarsusW: 2.2 * s, shadow: true
            )
        }
    }

    @MainActor static var spriteCache: [UUID: (data: Data, image: CGImage)] = [:]
    @MainActor static var failedSpriteDecodes: [UUID: Int] = [:]
    struct WebBackdropKey: Hashable {
        let width: Int
        let height: Int
        let dark: Bool
    }
    @MainActor static var webBackdropCache: [WebBackdropKey: CGImage] = [:]

    @MainActor static func cachedSpriteImage(for preset: CustomSpiderPreset) -> CGImage? {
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

    static func cgColor(_ c: SpiderCore.RGBColor, alpha: CGFloat = 1.0, darken: CGFloat = 1.0) -> CGColor {
        CGColor(
            srgbRed: CGFloat(c.r) * darken,
            green: CGFloat(c.g) * darken,
            blue: CGFloat(c.b) * darken,
            alpha: alpha
        )
    }

    static func customLegStyle(for preset: CustomSpiderPreset, scale: Double) -> LegStyle {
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

    /// The animated preview in Spider Studio.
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

    @MainActor static func cachedWebBackdrop(size: CGSize, isDarkMode: Bool, ctx: CGContext) -> CGImage? {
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
        // Straight lines between spokes, like a real orb web.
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

    @MainActor static func drawSpider(
        agent spider: SpiderAgent,
        species: SpiderSpecies,
        custom: CustomSpiderPreset? = nil,
        scale: Double,
        elapsedTime: Double,
        in ctx: CGContext,
        isDarkMode: Bool
    ) {
        if spider.isVanished { return }
        let isCloaked = spider.cloakAlpha < 0.99
        if isCloaked {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(spider.cloakAlpha))
        }
        let profile = species.profile
        let ls = custom.map { customLegStyle(for: $0, scale: scale) } ?? legStyle(for: species, scale: scale, isDarkMode: isDarkMode)
        let spriteImage = custom.flatMap { cachedSpriteImage(for: $0) }
        let drawLegs = spriteImage == nil || (custom?.spriteDrawsProceduralLegs ?? true)

        let drawsBlocks = species == .mossback && custom?.spritePNGData == nil
        let mossPalette = custom.map { MossbackPalette($0) } ?? MossbackPalette()
        let pose = species == .mossback ? spider.displayPose : nil
        let renderPosition = pose?.position ?? spider.position
        let renderHeading = pose?.heading ?? spider.heading
        let renderHop = pose?.hopOffset ?? spider.hopOffset
        let renderLegs = pose?.legs ?? spider.ik.legs
        let bodyPos = Vec2(x: renderPosition.x, y: renderPosition.y + renderHop)
        let breath = drawsBlocks
            ? 1.0
            : 1.0 + sin(spider.breathPhase) * 0.03 + spider.pump * 0.035 + spider.fullness * 0.07

        if ls.shadow {
            let shadowAlpha = CGFloat(Math2D.clamp(0.24 - renderHop * 0.004, min: 0.06, max: 0.24))
            ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: shadowAlpha))
            if drawsBlocks {
                drawMossbackShadow(at: renderPosition, heading: renderHeading, scale: scale, in: ctx)
            } else {
                let sr = CGFloat((profile.bodyRadius + 5.5) * scale)
                ctx.fillEllipse(in: CGRect(
                    x: renderPosition.x - sr * 0.9 + 2.0,
                    y: renderPosition.y - sr * 0.75 - 3.5,
                    width: sr * 1.8,
                    height: sr * 1.5
                ))
            }
        }

        if species == .radioactiveOrigin {
            let rgb = radioactiveGlowRGB(custom: custom)
            let pulse = 0.24 + 0.08 * sin(elapsedTime * 3.8 + spider.personalitySeed) + spider.bioPulse * 0.28
            let haloR = CGFloat((22.0 + spider.bioPulse * 11.0) * scale)
            let center = CGPoint(x: bodyPos.x, y: bodyPos.y)
            let colors = [
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: CGFloat(pulse * 0.82)),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: CGFloat(pulse * 0.28)),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 0.0)
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors, locations: [0.0, 0.45, 1.0]) {
                ctx.saveGState()
                ctx.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: haloR,
                    options: [.drawsAfterEndLocation]
                )
                ctx.restoreGState()
            }
        }

        // All eight legs in five strokes.
        if drawLegs && drawsBlocks {
            drawMossbackLegs(renderLegs, bodyPosition: renderPosition, heading: renderHeading, hop: renderHop, scale: scale, isLeaping: spider.isLeaping, palette: mossPalette, in: ctx)
        } else if drawLegs {
            let shadowPath = CGMutablePath()
            let femurPath = CGMutablePath()
            let tibiaPath = CGMutablePath()
            let tarsusPath = CGMutablePath()
            let jointPath = CGMutablePath()
            let jr = ls.tibiaW * 0.575
            let footHop = spider.isLeaping ? 1.0 : 0.55

            for leg in renderLegs {
                let hip = Vec2(x: leg.worldHip.x, y: leg.worldHip.y + renderHop)
                let lift = leg.liftAmount * 4.2 * scale
                let knee = Vec2(x: leg.worldKnee.x, y: leg.worldKnee.y + renderHop + lift)
                let ankle = Vec2(x: leg.worldAnkle.x, y: leg.worldAnkle.y + renderHop + lift * 0.6)
                let foot = Vec2(x: leg.worldFoot.x, y: leg.worldFoot.y + renderHop * footHop + lift * 0.25)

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
                // Grays have two components, RGB has four.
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

        if spider.isCombingSilk && !(drawsBlocks) {
            drawCombedSilk(agent: spider, scale: scale, in: ctx, isDarkMode: isDarkMode)
        }

        ctx.saveGState()
        ctx.translateBy(x: bodyPos.x, y: bodyPos.y)
        ctx.rotate(by: CGFloat(renderHeading))
        if drawsBlocks {
            if case .wallClimbing(_, _, _, .landing(_)) = spider.activity {
                ctx.scaleBy(x: 1.12, y: 0.82)
            } else if renderHop > 0 {
                let apexScale = 1.0 + min(0.08, renderHop * 0.0015)
                ctx.scaleBy(x: apexScale, y: apexScale)
            }
        }

        let renderLookTarget = pose?.lookTarget ?? spider.lookTarget
        let renderAbdomenAngle = pose?.abdomenAngle ?? spider.abdomenAngle
        let localLook = (renderLookTarget - renderPosition).rotated(by: -renderHeading).normalized
        let abdomenLag = CGFloat(Math2D.clamp(Math2D.normalizeAngle(renderAbdomenAngle - renderHeading), min: -0.45, max: 0.45))
        let s = CGFloat(scale)

        if spriteImage == nil && !(drawsBlocks) {
            drawMouthparts(agent: spider, species: species, style: ls, s: s, in: ctx)
        }
        if let sprite = spriteImage {
            let maxDraw = (custom?.spriteDrawsProceduralLegs == true ? 30.0 : 48.0) * s * CGFloat(breath)
            let aspect = CGFloat(max(1, sprite.width)) / CGFloat(max(1, sprite.height))
            let drawW = aspect >= 1.0 ? maxDraw : maxDraw * aspect
            let drawH = aspect >= 1.0 ? maxDraw / aspect : maxDraw
            ctx.rotate(by: -.pi * 0.5)
            ctx.interpolationQuality = .high
            ctx.draw(sprite, in: CGRect(x: -drawW * 0.5, y: -drawH * 0.5, width: drawW, height: drawH))
        } else if let custom, !drawsBlocks {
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
            case .mossback:
                drawMossbackBody(
                    in: ctx,
                    s: s,
                    breath: 1,
                    look: localLook,
                    squint: CGFloat(pose?.eyeSquint ?? spider.eyeSquint),
                    headTurn: CGFloat(pose?.headTilt ?? spider.headTilt),
                    fangs: CGFloat(pose?.fangSpread ?? spider.fangSpread),
                    abdomenLag: 0,
                    palette: mossPalette
                )
            }
        }

        ctx.restoreGState()

        if isCloaked {
            ctx.restoreGState()
        }

        if species == .suitSpider && spider.suitVariant == .stealth && spider.venomStrikePulse > 0.05 {
            drawVenomStrikeArcs(agent: spider, bodyPos: bodyPos, legs: renderLegs, hop: renderHop, scale: scale, elapsedTime: elapsedTime, in: ctx)
        }
        if species == .suitSpider && spider.suitVariant == .symbiote && spider.symbioteSurge > 0.05 {
            drawSymbioteSurge(agent: spider, bodyPos: bodyPos, scale: scale, elapsedTime: elapsedTime, in: ctx)
        }

        if species == .radioactiveOrigin {
            drawRadioactiveArcs(
                agent: spider,
                bodyPos: bodyPos,
                legs: renderLegs,
                hop: renderHop,
                scale: scale,
                custom: custom,
                elapsedTime: elapsedTime,
                in: ctx
            )
        }
    }

    static func drawSymbioteTendril(from start: Vec2, to end: Vec2, time: Double, in ctx: CGContext) {
        let delta = end - start
        let len = delta.length
        guard len > 1.0 else { return }
        let perp = Vec2(x: -delta.y / len, y: delta.x / len)
        let segments = 10
        let path = CGMutablePath()
        path.move(to: CGPoint(x: start.x, y: start.y))
        for i in 1...segments {
            let t = Double(i) / Double(segments)
            let env = sin(t * .pi)
            let wave = sin(t * 14.0 - time * 18.0) * 3.8 * env
            let pt = Vec2.lerp(start, end, t: t) + perp * wave
            path.addLine(to: CGPoint(x: pt.x, y: pt.y))
        }
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(CGColor(srgbRed: 0.14, green: 0.08, blue: 0.20, alpha: 0.42))
        ctx.setLineWidth(4.4)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.setStrokeColor(CGColor(srgbRed: 0.04, green: 0.04, blue: 0.06, alpha: 0.96))
        ctx.setLineWidth(2.1)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func drawSymbioteSurge(agent: SpiderAgent, bodyPos: Vec2, scale: Double, elapsedTime: Double, in ctx: CGContext) {
        let surge = CGFloat(agent.symbioteSurge)
        ctx.saveGState()
        ctx.setLineCap(.round)
        for i in 0..<5 {
            let angle = agent.heading + Double(i - 2) * 0.65 + sin(elapsedTime * 12.0 + Double(i)) * 0.2
            let tip = bodyPos + Vec2.fromAngle(angle, length: (14.0 + Double(surge) * 14.0) * scale)
            let mid = Vec2.lerp(bodyPos, tip, t: 0.5) + Vec2.fromAngle(angle + .pi * 0.5, length: sin(elapsedTime * 16.0 + Double(i) * 2.1) * 4.0 * scale)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: bodyPos.x, y: bodyPos.y))
            p.addQuadCurve(to: CGPoint(x: tip.x, y: tip.y), control: CGPoint(x: mid.x, y: mid.y))
            ctx.setStrokeColor(CGColor(srgbRed: 0.05, green: 0.04, blue: 0.07, alpha: surge * 0.9))
            ctx.setLineWidth(CGFloat(2.0 * scale) * surge)
            ctx.addPath(p)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    static func drawVenomStrikeArcs(
        agent: SpiderAgent,
        bodyPos: Vec2,
        legs: [SpiderLeg],
        hop: Double,
        scale: Double,
        elapsedTime: Double,
        in ctx: CGContext
    ) {
        guard !legs.isEmpty else { return }
        let intensity = CGFloat(agent.venomStrikePulse)
        let tick = floor(elapsedTime * 18.0)
        let rgb: (r: CGFloat, g: CGFloat, b: CGFloat) = (1.0, 0.36, 0.14)
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for k in 0..<2 {
            let leg = legs[(k + Int(tick)) % min(4, legs.count)]
            let start = bodyPos + Vec2.fromAngle(agent.heading, length: 4.5 * scale)
            let end = Vec2(x: leg.worldFoot.x, y: leg.worldFoot.y + hop)
            drawJaggedArc(
                from: start,
                to: end,
                segments: 4,
                jitter: 4.2 * scale,
                seed: tick * 5.3 + Double(k) * 11.7,
                rgb: rgb,
                alpha: intensity,
                coreWidth: CGFloat(1.1 * scale),
                in: ctx
            )
        }
        ctx.restoreGState()
    }

    static func radioactiveGlowRGB(custom: CustomSpiderPreset?) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        if let custom {
            return (CGFloat(custom.accentColor.r), CGFloat(custom.accentColor.g), CGFloat(custom.accentColor.b))
        }
        return (0.16, 0.88, 1.0)
    }

    /// Intermittent jagged Cherenkov micro-arcs crackling between body and leg joints.
    static func drawRadioactiveArcs(
        agent: SpiderAgent,
        bodyPos: Vec2,
        legs: [SpiderLeg],
        hop: Double,
        scale: Double,
        custom: CustomSpiderPreset?,
        elapsedTime: Double,
        in ctx: CGContext
    ) {
        guard !legs.isEmpty else { return }
        let tick = floor(elapsedTime * 11.0)
        let seed = sin(tick * 12.9898 + agent.personalitySeed * 78.233) * 43758.5453
        let frac = seed - floor(seed)
        let threshold = agent.bioPulse > 0.2 ? 0.25 : 0.62
        guard frac > threshold else { return }

        let rgb = radioactiveGlowRGB(custom: custom)
        let arcCount = agent.bioPulse > 0.35 ? 2 : 1
        let intensity = CGFloat(min(1.0, 0.55 + agent.bioPulse * 0.45))

        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for k in 0..<arcCount {
            let legIndex = (Int(tick) + k * 3 + agent.agentIndex * 2) % legs.count
            let leg = legs[legIndex]
            let start = bodyPos + Vec2.fromAngle(agent.heading + .pi, length: 3.5 * scale)
            let end = Vec2(x: leg.worldKnee.x, y: leg.worldKnee.y + hop)
            drawJaggedArc(
                from: start,
                to: end,
                segments: 3,
                jitter: 3.6 * scale,
                seed: tick * 3.7 + Double(k) * 19.3 + agent.personalitySeed,
                rgb: rgb,
                alpha: intensity,
                coreWidth: CGFloat(0.9 * scale),
                in: ctx
            )
        }
        ctx.restoreGState()
    }

    static func drawJaggedArc(
        from start: Vec2,
        to end: Vec2,
        segments: Int,
        jitter: Double,
        seed: Double,
        rgb: (r: CGFloat, g: CGFloat, b: CGFloat),
        alpha: CGFloat,
        coreWidth: CGFloat,
        in ctx: CGContext
    ) {
        let delta = end - start
        let len = delta.length
        guard len > 1.0 else { return }
        let perp = Vec2(x: -delta.y / len, y: delta.x / len)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: start.x, y: start.y))
        for i in 1..<segments {
            let t = Double(i) / Double(segments)
            let wave = sin(seed * 7.3 + Double(i) * 13.1)
            let pt = Vec2.lerp(start, end, t: t) + perp * (wave * jitter)
            path.addLine(to: CGPoint(x: pt.x, y: pt.y))
        }
        path.addLine(to: CGPoint(x: end.x, y: end.y))

        ctx.setStrokeColor(CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: alpha * 0.34))
        ctx.setLineWidth(coreWidth * 3.0)
        ctx.addPath(path)
        ctx.strokePath()

        ctx.setStrokeColor(CGColor(
            srgbRed: min(1.0, rgb.r + (1.0 - rgb.r) * 0.65),
            green: min(1.0, rgb.g + (1.0 - rgb.g) * 0.65),
            blue: min(1.0, rgb.b + (1.0 - rgb.b) * 0.65),
            alpha: alpha * 0.92
        ))
        ctx.setLineWidth(coreWidth)
        ctx.addPath(path)
        ctx.strokePath()
    }

    static func drawMossbackShadow(at position: Vec2, heading: Double, scale: Double, in ctx: CGContext) {
        let cell = 1.28 * CGFloat(scale)
        let path = CGMutablePath()
        path.addRect(CGRect(x: -12.6 * cell, y: -5.6 * cell, width: 10.2 * cell, height: 11.2 * cell))
        path.addRect(CGRect(x: 0.4 * cell, y: -4.6 * cell, width: 7.2 * cell, height: 9.2 * cell))
        ctx.saveGState()
        ctx.translateBy(x: position.x + 2, y: position.y - 3)
        ctx.rotate(by: CGFloat(heading))
        ctx.setShouldAntialias(false)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// Chunky 2-segment bent blocky legs with bevel highlight and square knee joint.
    static func drawMossbackLegs(
        _ legs: [SpiderLeg],
        bodyPosition: Vec2,
        heading: Double,
        hop: Double,
        scale: Double,
        isLeaping: Bool,
        palette: MossbackPalette,
        in ctx: CGContext
    ) {
        let bodyDrawPosition = Vec2(x: bodyPosition.x, y: bodyPosition.y + hop)
        let colors = [cgColor(palette.legs), cgColor(palette.legs, darken: 0.72), cgColor(palette.legs, darken: 0.86)]
        let bevelColor = CGColor(
            srgbRed: min(1.0, CGFloat(palette.legs.r) + (1.0 - CGFloat(palette.legs.r)) * 0.16),
            green: min(1.0, CGFloat(palette.legs.g) + (1.0 - CGFloat(palette.legs.g)) * 0.16),
            blue: min(1.0, CGFloat(palette.legs.b) + (1.0 - CGFloat(palette.legs.b)) * 0.16),
            alpha: 0.42
        )
        let jointColor = cgColor(palette.legs, darken: 0.78)
        let footAccent = cgColor(palette.accent, darken: 0.82)
        let rim = cgColor(palette.legs, darken: 0.32)
        let width = 3.5 * CGFloat(scale)
        let rimWidth = 0.72 * CGFloat(scale)

        func drawSegment(from a: Vec2, to b: Vec2, legIndex: Int, isOuter: Bool) {
            let delta = b - a
            let length = CGFloat(delta.length)
            guard length > 0.01 else { return }

            ctx.saveGState()
            ctx.translateBy(x: a.x, y: a.y)
            ctx.rotate(by: CGFloat(delta.angle))
            ctx.setFillColor(rim)
            ctx.fill(CGRect(x: -rimWidth, y: -width * 0.5 - rimWidth, width: length + rimWidth * 2, height: width + rimWidth * 2))

            let footLength = isOuter ? min(width * 0.9, length) : 0
            let stoneLength = length - footLength
            var x: CGFloat = 0
            var block = isOuter ? 3 : 0
            while x < stoneLength - 0.001 {
                let end = min(x + width, stoneLength)
                ctx.setFillColor(colors[(block + legIndex) % colors.count])
                ctx.fill(CGRect(x: x, y: -width * 0.5, width: end - x, height: width))
                ctx.setFillColor(bevelColor)
                ctx.fill(CGRect(x: x, y: width * 0.5 - width * 0.26, width: end - x, height: width * 0.26))
                x = end
                block += 1
            }
            if isOuter && footLength > 0 {
                ctx.setFillColor(footAccent)
                ctx.fill(CGRect(x: stoneLength, y: -width * 0.5, width: footLength, height: width))
            }
            ctx.restoreGState()
        }

        ctx.saveGState()
        ctx.translateBy(x: bodyDrawPosition.x, y: bodyDrawPosition.y)
        ctx.rotate(by: CGFloat(heading))
        ctx.setShouldAntialias(false)

        for leg in legs {
            let footHop = isLeaping ? 1.0 : 0.55
            let lift = leg.liftAmount * 4.2 * scale
            let hipWorld = Vec2(x: leg.worldHip.x, y: leg.worldHip.y + hop)
            let footWorld = Vec2(x: leg.worldFoot.x, y: leg.worldFoot.y + hop * footHop + lift * 0.25)
            let rawHip = (hipWorld - bodyDrawPosition).rotated(by: -heading)
            // Anchor hips tightly to the compact thorax cube.
            let hip = Vec2(
                x: Math2D.clamp(rawHip.x * 0.55 - 0.6 * scale, min: -3.2 * scale, max: 2.2 * scale),
                y: rawHip.y * 0.85
            )
            let foot = (footWorld - bodyDrawPosition).rotated(by: -heading)
            let mid = Vec2(x: (hip.x + foot.x) * 0.5, y: (hip.y + foot.y) * 0.5)
            let sideSign = foot.y >= 0 ? 1.0 : -1.0
            let knee = Vec2(
                x: mid.x,
                y: mid.y + sideSign * (2.4 * scale + lift * 0.35)
            )

            drawSegment(from: hip, to: knee, legIndex: leg.index, isOuter: false)
            drawSegment(from: knee, to: foot, legIndex: leg.index, isOuter: true)

            let jw = width * 0.96
            ctx.setFillColor(rim)
            ctx.fill(CGRect(
                x: CGFloat(knee.x) - jw * 0.5 - rimWidth * 0.6,
                y: CGFloat(knee.y) - jw * 0.5 - rimWidth * 0.6,
                width: jw + rimWidth * 1.2,
                height: jw + rimWidth * 1.2
            ))
            ctx.setFillColor(jointColor)
            ctx.fill(CGRect(x: CGFloat(knee.x) - jw * 0.5, y: CGFloat(knee.y) - jw * 0.5, width: jw, height: jw))
        }
        ctx.restoreGState()
    }

    /// Pedipalps and fangs, drawn under the head. Two strokes in all.
    static func drawMouthparts(agent: SpiderAgent, species: SpiderSpecies, style: LegStyle, s: CGFloat, in ctx: CGContext) {
        let front: CGFloat = (species == .jumpingSpider ? 7.4 : 5.4) * s
        let spread = CGFloat(agent.fangSpread)
        let palps = CGMutablePath()
        let fangs = CGMutablePath()
        for side in [-1.0, 1.0] as [CGFloat] {
            let work = CGFloat(sin(agent.palpPhase + (side > 0 ? 0 : .pi)) * agent.palpActivity)
            palps.move(to: CGPoint(x: front - 2.2 * s, y: side * 3.0 * s))
            palps.addLine(to: CGPoint(x: front + (1.9 + work * 0.5) * s, y: side * 4.3 * s))
            palps.addLine(to: CGPoint(x: front + (4.6 + work * 1.1) * s, y: side * (2.7 - work * 0.6) * s))

            fangs.move(to: CGPoint(x: front - 0.4 * s, y: side * 1.3 * s))
            fangs.addLine(to: CGPoint(x: front + 2.5 * s, y: side * (0.8 + spread * 1.3) * s))
        }
        ctx.setStrokeColor(style.tibiaColor)
        ctx.setLineWidth(max(0.9 * s, style.tarsusW * 1.1))
        ctx.addPath(palps)
        ctx.strokePath()
        ctx.setStrokeColor(style.femurColor)
        ctx.setLineWidth(1.7 * s)
        ctx.addPath(fangs)
        ctx.strokePath()
    }

    /// Silk running from the spinnerets to the hind feet that are laying it.
    static func drawCombedSilk(agent: SpiderAgent, scale: Double, in ctx: CGContext, isDarkMode: Bool) {
        let hop = agent.hopOffset
        let spinnerets = agent.position + Vec2.fromAngle(agent.abdomenAngle + .pi, length: 18.0 * scale)
        ctx.beginPath()
        for leg in agent.ik.legs where leg.pair == 3 {
            ctx.move(to: CGPoint(x: spinnerets.x, y: spinnerets.y + hop))
            ctx.addLine(to: CGPoint(x: leg.worldFoot.x, y: leg.worldFoot.y + hop))
        }
        ctx.setStrokeColor(isDarkMode
            ? CGColor(srgbRed: 0.94, green: 0.96, blue: 1.0, alpha: 0.75)
            : CGColor(srgbRed: 0.62, green: 0.66, blue: 0.72, alpha: 0.85))
        ctx.setLineWidth(0.8)
        ctx.strokePath()
    }

    static func drawCustomSpiderBody(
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

        let headR = (isStocky ? 7.2 : 6.0) * s
        let headRect = CGRect(x: -headR * 0.72, y: -headR * 0.85, width: headR * 1.65, height: headR * 1.7)
        ctx.setFillColor(cgColor(preset.bodyColor, alpha: 0.99))
        ctx.fillEllipse(in: headRect)

        let eyeX = headR * 0.68
        let eyeSpacing = (isStocky ? 2.4 : 1.9) * s
        let eyeR = (isStocky ? 2.1 : 1.35) * s
        let pupilOffset = CGPoint(x: CGFloat(look.x) * 0.45 * s, y: CGFloat(look.y) * 0.45 * s)
        ctx.setFillColor(cgColor(preset.eyeColor, alpha: 0.98))
        for side in [-1.0, 1.0] as [CGFloat] {
            let ex = eyeX + pupilOffset.x
            let ey = side * eyeSpacing + pupilOffset.y
            ctx.fillEllipse(in: CGRect(x: ex - eyeR, y: ey - eyeR, width: eyeR * 2, height: eyeR * 2))
            if preset.behaviorSpecies == .jumpingSpider {
                // Glossy white catchlight + small side eye for jumping spider presets.
                ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95))
                let cr = eyeR * 0.36
                ctx.fillEllipse(in: CGRect(x: ex + 0.35 * s - cr, y: ey - 0.4 * s - cr, width: cr * 2, height: cr * 2))
                ctx.setFillColor(cgColor(preset.eyeColor, alpha: 0.98))
                let sideR = 1.1 * s
                ctx.fillEllipse(in: CGRect(x: headR * 0.42 - sideR, y: side * 4.9 * s - sideR, width: sideR * 2, height: sideR * 2))
            }
        }
    }
}
