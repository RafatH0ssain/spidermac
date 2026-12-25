import AppKit
import CoreGraphics
import ImageIO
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

    static func legStyle(for species: SpiderSpecies, scale: Double) -> LegStyle {
        let s = CGFloat(scale)
        switch species {
        case .orbWeaver:
            return LegStyle(
                femurColor: orbWeaverFemur,
                tibiaColor: orbWeaverTibia,
                tarsusColor: orbWeaverTarsus,
                jointColor: nil,
                femurW: 2.3 * s, tibiaW: 1.55 * s, tarsusW: 0.85 * s, shadow: true
            )
        case .jumpingSpider:
            return LegStyle(
                femurColor: jumpingFemur,
                tibiaColor: jumpingTibia,
                tarsusColor: jumpingTarsus,
                jointColor: nil,
                femurW: 3.4 * s, tibiaW: 2.4 * s, tarsusW: 1.4 * s, shadow: true
            )
        case .radioactiveOrigin:
            return LegStyle(
                femurColor: radioactiveFemur,
                tibiaColor: radioactiveTibia,
                tarsusColor: radioactiveTarsus,
                jointColor: nil,
                femurW: 2.35 * s, tibiaW: 1.65 * s, tarsusW: 0.85 * s, shadow: true
            )
        default:
            return LegStyle(
                femurColor: orbWeaverFemur,
                tibiaColor: orbWeaverTibia,
                tarsusColor: orbWeaverTarsus,
                jointColor: nil,
                femurW: 2.2 * s, tibiaW: 1.5 * s, tarsusW: 0.85 * s, shadow: true
            )
        }
    }

    struct SpriteFingerprint: Equatable {
        let count: Int
        let hash: Int
    }

    @MainActor static var spriteCache: [UUID: (fingerprint: SpriteFingerprint, image: CGImage)] = [:]
    @MainActor static var failedSpriteDecodes: [UUID: SpriteFingerprint] = [:]
    struct WebBackdropKey: Hashable {
        let width: Int
        let height: Int
        let dark: Bool
    }
    @MainActor static var webBackdropCache: [WebBackdropKey: CGImage] = [:]

    private static func fingerprint(of data: Data) -> SpriteFingerprint {
        var h = 1469598103934665603 as UInt64
        let step = max(1, data.count / 64)
        var i = 0
        while i < data.count {
            h = (h ^ UInt64(data[i])) &* 1099511628211
            i += step
        }
        return SpriteFingerprint(count: data.count, hash: Int(bitPattern: UInt(truncatingIfNeeded: h)))
    }

    @MainActor static func cachedSpriteImage(for preset: CustomSpiderPreset) -> CGImage? {
        guard let data = preset.spritePNGData, !data.isEmpty else { return nil }
        let fp = fingerprint(of: data)
        if let entry = spriteCache[preset.id], entry.fingerprint == fp {
            return entry.image
        }
        if failedSpriteDecodes[preset.id] == fp {
            return nil
        }
        guard data.count <= 512_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let pw = props[kCGImagePropertyPixelWidth] as? Int,
              let ph = props[kCGImagePropertyPixelHeight] as? Int,
              pw > 0, ph > 0, pw <= 8192, ph <= 8192, pw * ph <= 64_000_000,
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 160,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else {
            if failedSpriteDecodes.count >= 16 {
                failedSpriteDecodes.removeAll(keepingCapacity: true)
            }
            failedSpriteDecodes[preset.id] = fp
            return nil
        }
        if spriteCache.count >= 16 {
            spriteCache.removeAll(keepingCapacity: true)
        }
        failedSpriteDecodes[preset.id] = nil
        spriteCache[preset.id] = (fingerprint: fp, image: cg)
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
            case .slender: return (1.75 * s, 1.15 * s, 0.60 * s, true)
            case .stocky: return (3.70 * s, 2.65 * s, 1.55 * s, true)
            case .calligraphic: return (2.90 * s, 1.35 * s, 0.42 * s, false)
            }
        }()
        return LegStyle(
            femurColor: cgColor(preset.legColor, alpha: 0.99),
            tibiaColor: cgColor(preset.legColor, alpha: 0.98, darken: preset.legSilhouette == .calligraphic ? 0.96 : 0.84),
            tarsusColor: cgColor(preset.legColor, alpha: 0.96, darken: preset.legSilhouette == .calligraphic ? 0.92 : 0.70),
            jointColor: preset.legSilhouette == .calligraphic ? nil : cgColor(preset.accentColor, alpha: 0.92),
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
            isDarkMode: isDarkMode,
            forceCustomRendering: true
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
        guard let imageContext = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: 0, space: sRGBSpace,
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
        isDarkMode: Bool,
        forceCustomRendering: Bool = false
    ) {
        if spider.isVanished { return }
        var effectiveAlpha = spider.cloakAlpha
        if let w = spider.warpState, w.progress < 0 {
            let charge = Math2D.smoothstep(Math2D.clamp(1.0 + w.progress * 3.0, min: 0, max: 1))
            effectiveAlpha *= (1.0 - charge * 0.26)
        } else if spider.warpArrivePulse > 0.02 {
            effectiveAlpha *= (1.0 - spider.warpArrivePulse * 0.42)
        }
        let isCloaked = effectiveAlpha < 0.99
        if effectiveAlpha < 0.6, species != .tarantula {
            // A cloaked spider leaves a faint glassy outline.
            drawEdgeLight(spider.ik.legs, hop: spider.hopOffset, scale: scale, width: 2.4, gray: isDarkMode ? 0.95 : 0.25, alpha: 0.26 * (1 - effectiveAlpha), in: ctx)
        }
        if isCloaked {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(effectiveAlpha))
        }
        let profile = species.profile
        let curatedVariant = forceCustomRendering ? nil : CustomSpiderPreset.curatedVariantIndex(for: custom)
        let ls = custom.map { customLegStyle(for: $0, scale: scale) } ?? legStyle(for: species, scale: scale)
        let spriteImage = custom.flatMap { cachedSpriteImage(for: $0) }
        let drawLegs = spriteImage == nil || (custom?.spriteDrawsProceduralLegs ?? true)

        let renderPosition = spider.position
        let renderHeading = spider.heading
        let renderHop = spider.hopOffset
        let renderLegs = spider.ik.legs
        let bodyPos = Vec2(x: renderPosition.x, y: renderPosition.y + renderHop)
        let breath = 1.0 + sin(spider.breathPhase) * 0.03 + spider.pump * 0.035 + spider.fullness * 0.07

        // Soft grounded contact shadow beneath body
        let shadowAlpha = CGFloat(Math2D.clamp(0.24 - renderHop * 0.004, min: 0.05, max: 0.24))
        let sr = CGFloat((profile.bodyRadius + 8.0) * scale)
        ctx.saveGState()
        ctx.setAlpha(shadowAlpha * 1.5)
        ctx.translateBy(x: renderPosition.x + 1.8, y: renderPosition.y - 3.2)
        ctx.scaleBy(x: 1.0, y: 0.86)
        ctx.drawRadialGradient(groundShadow, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: sr, options: [])
        ctx.restoreGState()

        if species == .radioactiveOrigin {
            let rgb = radioactiveGlowRGB(custom: custom)
            let pulse = 0.20 + 0.07 * sin(elapsedTime * 3.8 + spider.personalitySeed) + spider.bioPulse * 0.24
            let haloR = CGFloat((20.0 + spider.bioPulse * 10.0) * scale)
            let center = CGPoint(x: bodyPos.x, y: bodyPos.y)
            let colors = [
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: CGFloat(pulse * 0.72)),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: CGFloat(pulse * 0.22)),
                CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 0.0)
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: sRGBSpace, colors: colors, locations: [0.0, 0.45, 1.0]) {
                ctx.saveGState()
                ctx.drawRadialGradient(
                    gradient,
                    startCenter: center,
                    startRadius: 0,
                    endCenter: center,
                    endRadius: haloR,
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                )
                ctx.restoreGState()
            }
        }

        if isDarkMode, let variant = curatedVariant, needsEdgeLight(species, variant: variant) {
            drawEdgeLight(renderLegs, hop: renderHop, scale: scale, width: species == .tarantula ? 5.0 : 2.3, in: ctx)
        }

        // Tapered realistic sculpted legs for all 18 curated spiders, or custom leg style for Studio spiders
        if drawLegs {
            if let variant = curatedVariant {
                drawRealisticLegs(
                    renderLegs,
                    species: species,
                    variant: variant,
                    hop: renderHop,
                    scale: scale,
                    isLeaping: spider.isLeaping,
                    isDarkMode: isDarkMode,
                    in: ctx
                )
            } else {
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
                    ctx.setFillColor(jc)
                    ctx.addPath(jointPath)
                    ctx.fillPath()
                }
            }
        }

        if spider.isCombingSilk {
            drawCombedSilk(agent: spider, scale: scale, in: ctx, isDarkMode: isDarkMode)
        }

        ctx.saveGState()
        ctx.translateBy(x: bodyPos.x, y: bodyPos.y)
        ctx.rotate(by: CGFloat(renderHeading))

        let localLook = (spider.lookTarget - renderPosition).rotated(by: -renderHeading).normalized
        let abdomenLag = CGFloat(Math2D.clamp(Math2D.normalizeAngle(spider.abdomenAngle - renderHeading), min: -0.45, max: 0.45))
        let s = CGFloat(scale)

        if spriteImage == nil && species != .tarantula && species != .suitSpider && species != .mossback {
            drawMouthparts(agent: spider, species: species, style: ls, look: species == .jumpingSpider ? curatedVariant.map(jumpingLook) : nil, s: s, in: ctx)
        }
        if let sprite = spriteImage {
            let maxDraw = (custom?.spriteDrawsProceduralLegs == true ? 30.0 : 48.0) * s * CGFloat(breath)
            let aspect = CGFloat(max(1, sprite.width)) / CGFloat(max(1, sprite.height))
            let drawW = aspect >= 1.0 ? maxDraw : maxDraw * aspect
            let drawH = aspect >= 1.0 ? maxDraw / aspect : maxDraw
            ctx.rotate(by: -.pi * 0.5)
            ctx.interpolationQuality = .high
            ctx.draw(sprite, in: CGRect(x: -drawW * 0.5, y: -drawH * 0.5, width: drawW, height: drawH))
        } else if let variant = curatedVariant {
            switch species {
            case .orbWeaver:
                drawOrbWeaverBody(in: ctx, s: s, breath: CGFloat(breath), look: localLook, abdomenLag: abdomenLag, variant: variant)
            case .jumpingSpider:
                drawJumpingSpiderBody(in: ctx, s: s, breath: CGFloat(breath), look: localLook, headTilt: CGFloat(spider.headTilt), abdomenLag: abdomenLag, variant: variant)
            case .tarantula:
                drawTarantulaBody(in: ctx, s: s, breath: CGFloat(breath), abdomenLag: abdomenLag, variant: variant)
            case .radioactiveOrigin:
                drawBioluminescentBody(in: ctx, s: s, breath: CGFloat(breath), look: localLook, bioPulse: CGFloat(spider.bioPulse), abdomenLag: abdomenLag, variant: variant)
            case .suitSpider:
                drawOrigamiBody(in: ctx, s: s, breath: CGFloat(breath), abdomenLag: abdomenLag, variant: variant)
            case .mossback:
                drawCyberBotBody(in: ctx, s: s, breath: CGFloat(breath), abdomenLag: abdomenLag, variant: variant)
            }
        } else if let custom {
            drawCustomSpiderBody(in: ctx, preset: custom, s: s, breath: CGFloat(breath), look: localLook, abdomenLag: abdomenLag)
        }

        ctx.restoreGState()

        if isCloaked {
            ctx.restoreGState()
        }

        if species == .suitSpider && spider.suitVariant == .stealth && spider.venomStrikePulse > 0.05 {
            drawVenomStrikeArcs(agent: spider, bodyPos: bodyPos, scale: scale, in: ctx)
        }
        if species == .suitSpider && spider.suitVariant == .symbiote && spider.symbioteSurge > 0.05 {
            drawSymbioteSurge(agent: spider, bodyPos: bodyPos, scale: scale, elapsedTime: elapsedTime, in: ctx)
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
        scale: Double,
        in ctx: CGContext
    ) {
        let intensity = CGFloat(agent.venomStrikePulse)
        let s = CGFloat(scale)
        ctx.saveGState()
        ctx.translateBy(x: bodyPos.x, y: bodyPos.y)
        ctx.rotate(by: CGFloat(agent.heading))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        // Subtle golden folded paper-glide air-wake chevrons trailing behind Crane
        for k in 0..<3 {
            let back = -(8.0 + CGFloat(k) * 7.5 + (1.0 - intensity) * 10.0) * s
            let span = (8.0 + CGFloat(k) * 4.5) * s
            let a = intensity * (0.58 - CGFloat(k) * 0.14)
            ctx.setStrokeColor(CGColor(srgbRed: 0.96, green: 0.84, blue: 0.50, alpha: max(0, a)))
            ctx.setLineWidth(0.95 * s)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: back - 5.0 * s, y: -span))
            ctx.addLine(to: CGPoint(x: back, y: 0))
            ctx.addLine(to: CGPoint(x: back - 5.0 * s, y: span))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    static func radioactiveGlowRGB(custom: CustomSpiderPreset?) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        if let custom {
            return (CGFloat(custom.accentColor.r), CGFloat(custom.accentColor.g), CGFloat(custom.accentColor.b))
        }
        return (0.14, 0.90, 1.0)
    }

    /// Sculpted tapered limb segment (quadrilateral + optional directional rim highlight).
    /// Dark spiders would sink into a dark wallpaper.
    private static func needsEdgeLight(_ species: SpiderSpecies, variant: Int) -> Bool {
        switch species {
        case .orbWeaver, .tarantula: return true
        case .jumpingSpider: return variant == 0
        case .suitSpider: return variant == 1
        case .mossback: return variant == 0
        case .radioactiveOrigin: return variant == 2
        }
    }

    private static func drawEdgeLight(_ legs: [SpiderLeg], hop: Double, scale: Double, width: Double, gray: CGFloat = 0.85, alpha: CGFloat = 0.17, in ctx: CGContext) {
        let path = CGMutablePath()
        for leg in legs {
            let lift = leg.liftAmount * 4.2 * scale
            path.move(to: CGPoint(x: leg.worldHip.x, y: leg.worldHip.y + hop))
            path.addLine(to: CGPoint(x: leg.worldKnee.x, y: leg.worldKnee.y + hop + lift))
            path.addLine(to: CGPoint(x: leg.worldAnkle.x, y: leg.worldAnkle.y + hop + lift * 0.6))
            path.addLine(to: CGPoint(x: leg.worldFoot.x, y: leg.worldFoot.y + hop * 0.55 + lift * 0.25))
        }
        ctx.setStrokeColor(CGColor(gray: gray, alpha: alpha))
        ctx.setLineWidth(width * scale)
        ctx.addPath(path)
        ctx.strokePath()
    }

    static func drawTaperedLimb(
        in ctx: CGContext,
        from a: CGPoint,
        to b: CGPoint,
        w0: CGFloat,
        w1: CGFloat,
        fill: CGColor,
        rim: CGColor? = nil
    ) {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let len = hypot(dx, dy)
        guard len > 0.05 else { return }
        let nx = -dy / len
        let ny = dx / len

        let p = CGMutablePath()
        p.move(to: CGPoint(x: a.x + nx * w0 * 0.5, y: a.y + ny * w0 * 0.5))
        p.addLine(to: CGPoint(x: b.x + nx * w1 * 0.5, y: b.y + ny * w1 * 0.5))
        p.addLine(to: CGPoint(x: b.x - nx * w1 * 0.5, y: b.y - ny * w1 * 0.5))
        p.addLine(to: CGPoint(x: a.x - nx * w0 * 0.5, y: a.y - ny * w0 * 0.5))
        p.closeSubpath()

        ctx.setFillColor(fill)
        ctx.addPath(p)
        ctx.fillPath()

        if let rim {
            ctx.setStrokeColor(rim)
            ctx.setLineWidth(max(0.4, min(w0, w1) * 0.30))
            ctx.beginPath()
            ctx.move(to: CGPoint(x: a.x + nx * w0 * 0.18, y: a.y + ny * w0 * 0.18))
            ctx.addLine(to: CGPoint(x: b.x + nx * w1 * 0.18, y: b.y + ny * w1 * 0.18))
            ctx.strokePath()
        }
    }

    /// Realistic breed- and variant-differentiated articulated spider legs.
    static func drawRealisticLegs(
        _ legs: [SpiderLeg],
        species: SpiderSpecies,
        variant: Int,
        hop: Double,
        scale: Double,
        isLeaping: Bool,
        isDarkMode: Bool,
        in ctx: CGContext
    ) {
        if species == .tarantula {
            return drawTarantulaLegs(legs, variant: variant, hop: hop, scale: scale, isLeaping: isLeaping, in: ctx)
        }
        let s = CGFloat(scale)
        let footHop = isLeaping ? 1.0 : 0.55

        let shadowPath = CGMutablePath()
        for leg in legs {
            let hip = CGPoint(x: leg.worldHip.x + 1.6, y: leg.worldHip.y + hop - 3.0)
            let lift = leg.liftAmount * 4.0 * scale
            let knee = CGPoint(x: leg.worldKnee.x + 2.0, y: leg.worldKnee.y + hop + lift - 3.8)
            let ankle = CGPoint(x: leg.worldAnkle.x + 1.4, y: leg.worldAnkle.y + hop + lift * 0.6 - 2.6)
            let foot = CGPoint(x: leg.worldFoot.x + 0.6, y: leg.worldFoot.y + hop * footHop + lift * 0.25 - 1.2)
            shadowPath.move(to: hip)
            shadowPath.addLine(to: knee)
            shadowPath.addLine(to: ankle)
            shadowPath.addLine(to: foot)
        }
        for (width, alpha) in [(3.0 * s, 0.05), (1.5 * s, isDarkMode ? 0.18 : 0.10)] as [(CGFloat, CGFloat)] {
            ctx.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: alpha))
            ctx.setLineWidth(width)
            ctx.addPath(shadowPath)
            ctx.strokePath()
        }

        for leg in legs {
            let lift = leg.liftAmount * 4.2 * scale
            let hip = CGPoint(x: leg.worldHip.x, y: leg.worldHip.y + hop)
            let knee = CGPoint(x: leg.worldKnee.x, y: leg.worldKnee.y + hop + lift)
            let ankle = CGPoint(x: leg.worldAnkle.x, y: leg.worldAnkle.y + hop + lift * 0.6)
            let foot = CGPoint(x: leg.worldFoot.x, y: leg.worldFoot.y + hop * footHop + lift * 0.25)

            let isFrontOrBack = (leg.pair == 0 || leg.pair == 3)
            let isLeft = leg.side < 0

            switch species {
            case .orbWeaver:
                // Black Widow Trio: clean tapered 3D lacquer chitin legs with subtle specular rim (zero banding/bristles)
                let w: CGFloat = (isFrontOrBack ? 1.85 : 1.50) * s
                let chitin: BodyRGB, darkTip: BodyRGB, rim: BodyRGB
                switch variant {
                case 1: // R5b Sapphire
                    chitin = BodyRGB(r: 0.05, g: 0.08, b: 0.16); darkTip = BodyRGB(r: 0.02, g: 0.03, b: 0.07); rim = BodyRGB(r: 0.30, g: 0.52, b: 0.88)
                case 2: // W3b+P18 Tiger
                    chitin = BodyRGB(r: 0.17, g: 0.10, b: 0.06); darkTip = BodyRGB(r: 0.07, g: 0.04, b: 0.02); rim = BodyRGB(r: 0.68, g: 0.50, b: 0.24)
                default: // R1 Ruby
                    chitin = BodyRGB(r: 0.05, g: 0.05, b: 0.06); darkTip = BodyRGB(r: 0.02, g: 0.02, b: 0.025); rim = BodyRGB(r: 0.42, g: 0.44, b: 0.50)
                }
                drawTaperedLimb(in: ctx, from: hip, to: knee, w0: w, w1: w * 0.66, fill: chitin.cg(), rim: rim.cg(0.36))
                drawTaperedLimb(in: ctx, from: knee, to: ankle, w0: w * 0.64, w1: w * 0.38, fill: chitin.scaled(0.85).cg(), rim: rim.cg(0.30))
                drawTaperedLimb(in: ctx, from: ankle, to: foot, w0: w * 0.36, w1: 0.32 * s, fill: darkTip.cg())

            case .jumpingSpider:
                // Sturdy banded legs with a little fuzz. The front pair is the heaviest.
                let look = jumpingLook(variant), w: CGFloat = (leg.pair == 0 ? 3.15 : 2.45) * s
                let seed = leg.pair * 17 + (isLeft ? 5 : 0), hairs = CGMutablePath()
                addHairs(to: hairs, from: hip, to: knee, w0: w, w1: w * 0.80, length: 0.9 * s, count: 10, seed: seed)
                addHairs(to: hairs, from: knee, to: ankle, w0: w * 0.78, w1: w * 0.52, length: 0.9 * s, count: 10, seed: seed + 1)
                addHairs(to: hairs, from: ankle, to: foot, w0: w * 0.50, w1: w * 0.3, length: 0.7 * s, count: 4, seed: seed + 2)
                ctx.setStrokeColor(look.fuzz.cg(0.75))
                ctx.setLineWidth(0.18 * s)
                ctx.addPath(hairs)
                ctx.strokePath()
                drawTaperedLimb(in: ctx, from: ankle, to: foot, w0: w * 0.50, w1: 0.62 * s, fill: look.toe.cg())
                drawTaperedLimb(in: ctx, from: knee, to: ankle, w0: w * 0.80, w1: w * 0.52, fill: look.shin.cg(), rim: look.rim.cg(0.26))
                drawTaperedLimb(in: ctx, from: hip, to: knee, w0: w, w1: w * 0.80, fill: look.thigh.cg(), rim: look.rim.cg(0.34))
                let bandStart = CGPoint(x: knee.x + (ankle.x - knee.x) * 0.10, y: knee.y + (ankle.y - knee.y) * 0.10)
                let bandEnd = CGPoint(x: knee.x + (ankle.x - knee.x) * 0.40, y: knee.y + (ankle.y - knee.y) * 0.40)
                drawTaperedLimb(in: ctx, from: bandStart, to: bandEnd, w0: w * 0.78, w1: w * 0.70, fill: look.band.cg(0.85))

            case .tarantula:
                break

            case .radioactiveOrigin:
                let w: CGFloat = (isFrontOrBack ? 1.95 : 1.60) * s
                if variant == 0 {
                    // B-A Lagoon (electric glacier-cyan sea-glass legs)
                    let shell = BodyRGB(r: 0.08, g: 0.20, b: 0.28)
                    let deep = BodyRGB(r: 0.02, g: 0.05, b: 0.09)
                    let glow = BodyRGB(r: 0.14, g: 0.90, b: 1.0)
                    let alpha: CGFloat = isDarkMode ? 0.62 : 0.76
                    drawTaperedLimb(in: ctx, from: hip, to: knee, w0: w, w1: w * 0.70, fill: shell.cg(alpha), rim: glow.cg(0.45))
                    drawTaperedLimb(in: ctx, from: knee, to: ankle, w0: w * 0.68, w1: w * 0.42, fill: deep.mix(shell, 0.5).cg(alpha), rim: glow.cg(0.36))
                    drawTaperedLimb(in: ctx, from: ankle, to: foot, w0: w * 0.40, w1: 0.34 * s, fill: deep.cg(0.80))
                } else if variant == 1 {
                    // B-C Jelly (deep ocean-plum legs + abyssal rose-pink rim)
                    let shell = BodyRGB(r: 0.20, g: 0.07, b: 0.14)
                    let deep = BodyRGB(r: 0.06, g: 0.02, b: 0.05)
                    let glow = BodyRGB(r: 1.0, g: 0.30, b: 0.64)
                    drawTaperedLimb(in: ctx, from: hip, to: knee, w0: w, w1: w * 0.70, fill: shell.cg(0.88), rim: glow.cg(0.46))
                    drawTaperedLimb(in: ctx, from: knee, to: ankle, w0: w * 0.68, w1: w * 0.42, fill: deep.mix(shell, 0.5).cg(0.88), rim: glow.cg(0.36))
                    drawTaperedLimb(in: ctx, from: ankle, to: foot, w0: w * 0.40, w1: 0.34 * s, fill: deep.cg(0.88))
                } else {
                    // B-F Ember (twilight-indigo legs + warm coral-orange glowing tip dots)
                    let shell = BodyRGB(r: 0.14, g: 0.14, b: 0.20)
                    let deep = BodyRGB(r: 0.04, g: 0.04, b: 0.08)
                    let glow = BodyRGB(r: 1.0, g: 0.44, b: 0.22)
                    drawTaperedLimb(in: ctx, from: hip, to: knee, w0: w, w1: w * 0.70, fill: shell.cg(0.88), rim: glow.cg(0.42))
                    drawTaperedLimb(in: ctx, from: knee, to: ankle, w0: w * 0.68, w1: w * 0.42, fill: deep.mix(shell, 0.5).cg(0.88), rim: glow.cg(0.34))
                    drawTaperedLimb(in: ctx, from: ankle, to: foot, w0: w * 0.40, w1: 0.34 * s, fill: deep.cg(0.88))
                    ctx.setFillColor(glow.cg(0.88))
                    ctx.fillEllipse(in: CGRect(x: foot.x - 0.65 * s, y: foot.y - 0.65 * s, width: 1.3 * s, height: 1.3 * s))
                }

            case .suitSpider:
                let lit: BodyRGB, mid: BodyRGB, shd: BodyRGB, edge: BodyRGB
                switch variant {
                case 1:
                    lit = BodyRGB(r: 0.30, g: 0.33, b: 0.40); mid = BodyRGB(r: 0.19, g: 0.21, b: 0.26); shd = BodyRGB(r: 0.10, g: 0.11, b: 0.15); edge = BodyRGB(r: 0.84, g: 0.88, b: 0.95)
                case 2:
                    lit = BodyRGB(r: 0.94, g: 0.80, b: 0.42); mid = BodyRGB(r: 0.76, g: 0.58, b: 0.20); shd = BodyRGB(r: 0.50, g: 0.35, b: 0.10); edge = BodyRGB(r: 1.0, g: 0.96, b: 0.78)
                default:
                    lit = BodyRGB(r: 0.88, g: 0.30, b: 0.24); mid = BodyRGB(r: 0.72, g: 0.20, b: 0.17); shd = BodyRGB(r: 0.48, g: 0.11, b: 0.11); edge = BodyRGB(r: 0.98, g: 0.92, b: 0.82)
                }
                let w: CGFloat = (isFrontOrBack ? 2.4 : 2.0) * s
                drawTaperedLimb(in: ctx, from: hip, to: knee, w0: w, w1: w * 0.74, fill: (isLeft ? mid : shd).cg(), rim: edge.cg(0.50))
                drawTaperedLimb(in: ctx, from: knee, to: ankle, w0: w * 0.72, w1: w * 0.46, fill: (isLeft ? lit : mid).cg(), rim: edge.cg(0.50))
                drawTaperedLimb(in: ctx, from: ankle, to: foot, w0: w * 0.46, w1: 0.40 * s, fill: (variant == 0 ? edge.mix(mid, 0.35) : (isLeft ? mid : shd)).cg(), rim: edge.cg(0.45))

            case .mossback:
                // Robot Spider V2: anodized alloy struts, parallel machined steel/brass piston rod, steel servo drum & ankle pin
                let chassis: BodyRGB, plate: BodyRGB, bevel: BodyRGB, metalPin: BodyRGB
                switch variant {
                case 1: // V2 Bio-Hazard Bile: dark gunmetal armor struts + radioactive acid-lime servo rings & tips
                    chassis = BodyRGB(r: 0.21, g: 0.23, b: 0.25); plate = BodyRGB(r: 0.36, g: 0.40, b: 0.43); bevel = BodyRGB(r: 0.74, g: 0.78, b: 0.80); metalPin = BodyRGB(r: 0.62, g: 0.96, b: 0.06)
                case 2:
                    chassis = BodyRGB(r: 0.23, g: 0.14, b: 0.41); plate = BodyRGB(r: 0.36, g: 0.22, b: 0.63); bevel = BodyRGB(r: 0.72, g: 0.60, b: 0.95); metalPin = BodyRGB(r: 0.89, g: 0.84, b: 1.0)
                default:
                    chassis = BodyRGB(r: 0.12, g: 0.13, b: 0.15); plate = BodyRGB(r: 0.21, g: 0.22, b: 0.26); bevel = BodyRGB(r: 0.56, g: 0.58, b: 0.62); metalPin = BodyRGB(r: 0.72, g: 0.74, b: 0.78)
                }
                let w: CGFloat = (isFrontOrBack ? 2.5 : 2.1) * s
                drawTaperedLimb(in: ctx, from: hip, to: knee, w0: w, w1: w * 0.82, fill: plate.cg(), rim: bevel.cg(0.48))
                // Exposed parallel machined piston rod along femur
                let dx = knee.x - hip.x, dy = knee.y - hip.y, len = max(1, hypot(dx, dy))
                let nx = -dy / len * 1.25 * s, ny = dx / len * 1.25 * s
                ctx.setStrokeColor(metalPin.cg(0.82))
                ctx.setLineWidth(0.50 * s)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: hip.x + nx, y: hip.y + ny))
                ctx.addLine(to: CGPoint(x: knee.x + nx * 0.55, y: knee.y + ny * 0.55))
                ctx.strokePath()

                drawTaperedLimb(in: ctx, from: knee, to: ankle, w0: w * 0.72, w1: w * 0.46, fill: chassis.cg(), rim: bevel.cg(0.45))
                drawTaperedLimb(in: ctx, from: ankle, to: foot, w0: w * 0.44, w1: 0.62 * s, fill: plate.scaled(0.85).cg(), rim: bevel.cg(0.40))

                // Machined steel/brass servo drum + dark center hex pin at knee, plus ankle rivet
                ctx.setFillColor(metalPin.cg(0.92))
                ctx.fillEllipse(in: CGRect(x: knee.x - 1.3 * s, y: knee.y - 1.3 * s, width: 2.6 * s, height: 2.6 * s))
                ctx.setFillColor(chassis.scaled(0.5).cg())
                ctx.fillEllipse(in: CGRect(x: knee.x - 0.7 * s, y: knee.y - 0.7 * s, width: 1.4 * s, height: 1.4 * s))
                ctx.setFillColor(metalPin.cg(0.80))
                ctx.fillEllipse(in: CGRect(x: ankle.x - 0.75 * s, y: ankle.y - 0.75 * s, width: 1.5 * s, height: 1.5 * s))
            }
        }
    }

    /// Pedipalps and fangs, drawn under the head. Two strokes in all.
    static func drawMouthparts(agent: SpiderAgent, species: SpiderSpecies, style: LegStyle, look: JumpingLook? = nil, s: CGFloat, in ctx: CGContext) {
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
        if let look {
            // Shiny fangs between two fluffy feelers with pale tips.
            for side in [-1.0, 1.0] as [CGFloat] {
                ctx.setFillColor(look.fang.cg())
                ctx.fillEllipse(in: CGRect(x: front + 0.6 * s, y: side * (1.25 + spread * 0.8) * s - 1.05 * s, width: 3.3 * s, height: 2.1 * s))
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.42))
                ctx.fillEllipse(in: CGRect(x: front + 1.9 * s, y: side * (1.25 + spread * 0.8) * s - 0.1 * s, width: 1.1 * s, height: 0.6 * s))
            }
            ctx.setStrokeColor(look.shin.cg())
            ctx.setLineWidth(1.7 * s)
            ctx.addPath(palps)
            ctx.strokePath()
            for side in [-1.0, 1.0] as [CGFloat] {
                let work = CGFloat(sin(agent.palpPhase + (side > 0 ? 0 : .pi)) * agent.palpActivity)
                let tip = CGPoint(x: front + (4.3 + work * 1.1) * s, y: side * (2.9 - work * 0.6) * s), hairs = CGMutablePath()
                for i in 0..<18 {
                    let a = CGFloat(i) / 18 * 2 * .pi, reach = (1.2 + hairNoise(i * 5) * 0.35) * s
                    hairs.move(to: tip)
                    hairs.addLine(to: CGPoint(x: tip.x + cos(a) * reach, y: tip.y + sin(a) * reach))
                }
                ctx.setStrokeColor(look.band.cg(0.8))
                ctx.setLineWidth(0.24 * s)
                ctx.addPath(hairs)
                ctx.strokePath()
                ctx.setFillColor(look.band.cg())
                ctx.fillEllipse(in: CGRect(x: tip.x - 1.05 * s, y: tip.y - 1.05 * s, width: 2.1 * s, height: 2.1 * s))
            }
            return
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
        case .sunburst:
            // P02: Radial golden sunburst rays around a central disc
            ctx.fillEllipse(in: CGRect(x: abdX - 1.5 * s, y: -1.5 * s, width: 3.0 * s, height: 3.0 * s))
            ctx.setLineWidth(0.95 * s)
            ctx.setLineCap(.round)
            for i in 0..<8 {
                let ang = CGFloat(i) * (.pi / 4.0)
                let r1: CGFloat = 2.0 * s
                let r2: CGFloat = (i % 2 == 0 ? 4.4 : 3.4) * s
                ctx.beginPath()
                ctx.move(to: CGPoint(x: abdX + cos(ang) * r1, y: sin(ang) * r1))
                ctx.addLine(to: CGPoint(x: abdX + cos(ang) * r2, y: sin(ang) * r2))
                ctx.strokePath()
            }
        case .fleur:
            // P08: Heraldic fleur-de-lis crest along dorsal axis
            let centerPetal = CGMutablePath()
            centerPetal.move(to: CGPoint(x: abdX + 3.8 * s, y: 0))
            centerPetal.addQuadCurve(to: CGPoint(x: abdX - 2.6 * s, y: 0), control: CGPoint(x: abdX + 0.6 * s, y: -1.8 * s))
            centerPetal.addQuadCurve(to: CGPoint(x: abdX + 3.8 * s, y: 0), control: CGPoint(x: abdX + 0.6 * s, y: 1.8 * s))
            ctx.addPath(centerPetal)
            ctx.fillPath()
            ctx.setLineWidth(1.0 * s)
            ctx.setLineCap(.round)
            for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
                ctx.beginPath()
                ctx.move(to: CGPoint(x: abdX - 0.6 * s, y: 0))
                ctx.addQuadCurve(to: CGPoint(x: abdX + 1.4 * s, y: side * 3.1 * s), control: CGPoint(x: abdX + 1.8 * s, y: side * 1.1 * s))
                ctx.strokePath()
            }
            ctx.beginPath()
            ctx.move(to: CGPoint(x: abdX - 1.3 * s, y: -1.8 * s))
            ctx.addLine(to: CGPoint(x: abdX - 1.3 * s, y: 1.8 * s))
            ctx.strokePath()
        case .koiScales:
            // P10: Layered scalloped koi-scale arcs across the abdomen
            ctx.setLineWidth(0.85 * s)
            for (rowIdx, ox) in ([0.22, 0.0, -0.22] as [CGFloat]).enumerated() {
                let cx = abdX + abdLen * ox
                let offsets: [CGFloat] = rowIdx == 1 ? [-2.2, 0.0, 2.2] : [-1.2, 1.2]
                for oy in offsets {
                    ctx.beginPath()
                    ctx.addArc(center: CGPoint(x: cx, y: oy * s), radius: 1.45 * s, startAngle: -.pi * 0.55, endAngle: .pi * 0.55, clockwise: false)
                    ctx.strokePath()
                }
            }
        case .tigerBrindle:
            // P18: Tapered lateral tiger stripes sweeping inward from the flanks
            for ox in [0.24, 0.04, -0.16, -0.34] as [CGFloat] {
                let sx = abdX + abdLen * ox
                for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
                    let stripe = CGMutablePath()
                    stripe.move(to: CGPoint(x: sx + 0.5 * s, y: side * abdWid * 0.48))
                    stripe.addQuadCurve(to: CGPoint(x: sx - 0.7 * s, y: side * 1.1 * s), control: CGPoint(x: sx, y: side * abdWid * 0.28))
                    stripe.addQuadCurve(to: CGPoint(x: sx - 0.5 * s, y: side * abdWid * 0.48), control: CGPoint(x: sx - 0.6 * s, y: side * abdWid * 0.28))
                    stripe.closeSubpath()
                    ctx.addPath(stripe)
                    ctx.fillPath()
                }
            }
        case .keyhole:
            // P19: Vintage gothic keyhole emblem
            ctx.fillEllipse(in: CGRect(x: abdX + 0.2 * s, y: -1.7 * s, width: 3.4 * s, height: 3.4 * s))
            let slot = CGMutablePath()
            slot.move(to: CGPoint(x: abdX + 0.6 * s, y: -0.75 * s))
            slot.addLine(to: CGPoint(x: abdX + 0.6 * s, y: 0.75 * s))
            slot.addLine(to: CGPoint(x: abdX - 3.4 * s, y: 1.55 * s))
            slot.addLine(to: CGPoint(x: abdX - 3.4 * s, y: -1.55 * s))
            slot.closeSubpath()
            ctx.addPath(slot)
            ctx.fillPath()
        case .lotus:
            // P22: Symmetrical 5-petal lotus bloom
            for (angle, len, wid) in [(0.0, 3.8, 1.4), (-0.52, 3.2, 1.1), (0.52, 3.2, 1.1), (-1.05, 2.5, 0.9), (1.05, 2.5, 0.9)] as [(CGFloat, CGFloat, CGFloat)] {
                ctx.saveGState()
                ctx.translateBy(x: abdX - 1.6 * s, y: 0)
                ctx.rotate(by: angle)
                ctx.fillEllipse(in: CGRect(x: 0, y: -wid * 0.5 * s, width: len * s, height: wid * s))
                ctx.restoreGState()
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
