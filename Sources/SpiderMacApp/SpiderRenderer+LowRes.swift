import AppKit
import CoreGraphics
import SpiderCore

extension SpiderRenderer {
    // MARK: - Low-Res V2 Pixel Grid Primitive

    private struct LowResCell: Hashable {
        let x: Int
        let y: Int
    }

    private struct LowResPixelPath {
        let cellSize: CGFloat
        let centered: Bool
        private(set) var cgPath = CGMutablePath()
        private var cells: Set<LowResCell> = []

        init(cellSize: CGFloat = 2.0, centered: Bool = true) {
            self.cellSize = max(1.5, cellSize)
            self.centered = centered
        }

        var isEmpty: Bool { cells.isEmpty }

        private func gridCoord(_ value: Double) -> Int {
            Int((value / Double(cellSize)).rounded())
        }

        mutating func addCell(x: Int, y: Int) {
            guard cells.insert(LowResCell(x: x, y: y)).inserted else { return }
            let offset: CGFloat = centered ? cellSize * 0.5 : 0
            let ox = CGFloat(x) * cellSize - offset
            let oy = CGFloat(y) * cellSize - offset
            cgPath.addRect(CGRect(x: ox, y: oy, width: cellSize, height: cellSize))
        }

        mutating func addCell(at point: Vec2) {
            addCell(x: gridCoord(point.x), y: gridCoord(point.y))
        }

        mutating func addLine(from a: Vec2, to b: Vec2) {
            var x0 = gridCoord(a.x)
            var y0 = gridCoord(a.y)
            let x1 = gridCoord(b.x)
            let y1 = gridCoord(b.y)
            let dx = abs(x1 - x0)
            let sx = x0 < x1 ? 1 : -1
            let dy = -abs(y1 - y0)
            let sy = y0 < y1 ? 1 : -1
            var err = dx + dy

            while true {
                addCell(x: x0, y: y0)
                if x0 == x1 && y0 == y1 { break }
                let e2 = err * 2
                if e2 >= dy { err += dy; x0 += sx }
                if e2 <= dx { err += dx; y0 += sy }
            }
        }

        mutating func addCurve(from a: Vec2, control: Vec2, to b: Vec2) {
            let len = a.distance(to: b) + a.distance(to: control) + control.distance(to: b)
            let steps = max(1, Int(ceil(len / Double(cellSize))))
            var prev = a
            for s in 1...steps {
                let t = Double(s) / Double(steps)
                let omt = 1.0 - t
                let pt = a * (omt * omt) + control * (2.0 * omt * t) + b * (t * t)
                addLine(from: prev, to: pt)
                prev = pt
            }
        }
    }

    private static func pxFill(
        _ x: Int, _ y: Int, _ w: Int = 1, _ h: Int = 1,
        p: CGFloat, color: CGColor, in ctx: CGContext
    ) {
        ctx.setFillColor(color)
        ctx.fill(CGRect(x: CGFloat(x) * p, y: CGFloat(y) * p, width: CGFloat(w) * p, height: CGFloat(h) * p))
    }

    // MARK: - Voxel Spider Palette Resolution

    private struct VoxelPalette {
        let outline: CGColor
        let dark: CGColor
        let mid: CGColor
        let light: CGColor
        let abdDark: CGColor
        let abdMid: CGColor
        let abdLight: CGColor
        let legDark: CGColor
        let legMid: CGColor
        let tip: CGColor
        let eye: CGColor
        let eyeGlint: CGColor
        let accent: CGColor
        let markingKind: Int // 0=classic/orb, 1=bio/cave, 2=warp/robot, 3=jumping, 4=tarantula, 5=origami
        let customMarking: CustomMarking?
        let legSilhouette: CustomLegSilhouette
    }

    private static func darken(_ c: SpiderCore.RGBColor, by f: Double) -> CGColor {
        CGColor(srgbRed: CGFloat(max(0, c.r * f)), green: CGFloat(max(0, c.g * f)), blue: CGFloat(max(0, c.b * f)), alpha: 1.0)
    }

    private static func lighten(_ c: SpiderCore.RGBColor, by f: Double) -> CGColor {
        CGColor(
            srgbRed: CGFloat(min(1, c.r + (1 - c.r) * f)),
            green: CGFloat(min(1, c.g + (1 - c.g) * f)),
            blue: CGFloat(min(1, c.b + (1 - c.b) * f)),
            alpha: 1.0
        )
    }

    private static func voxelPalette(species: SpiderSpecies, custom: CustomSpiderPreset?, forceCustomRendering: Bool = false) -> VoxelPalette {
        let markingKind: Int = {
            switch species {
            case .orbWeaver: return 0
            case .radioactiveOrigin: return 1
            case .mossback: return 2
            case .jumpingSpider: return 3
            case .tarantula: return 4
            case .suitSpider: return 5
            }
        }()

        if let c = custom {
            let body = c.bodyColor
            let abd = c.abdomenColor
            let leg = c.legColor
            let acc = c.accentColor
            let eye = c.eyeColor
            let isCurated = forceCustomRendering ? false : (CustomSpiderPreset.curatedVariantIndex(for: c) != nil)
            return VoxelPalette(
                outline: darken(body, by: 0.30),
                dark: darken(body, by: 0.72),
                mid: CGColor(srgbRed: CGFloat(body.r), green: CGFloat(body.g), blue: CGFloat(body.b), alpha: 1.0),
                light: lighten(body, by: 0.28),
                abdDark: darken(abd, by: 0.72),
                abdMid: CGColor(srgbRed: CGFloat(abd.r), green: CGFloat(abd.g), blue: CGFloat(abd.b), alpha: 1.0),
                abdLight: lighten(abd, by: 0.28),
                legDark: darken(leg, by: 0.72),
                legMid: CGColor(srgbRed: CGFloat(leg.r), green: CGFloat(leg.g), blue: CGFloat(leg.b), alpha: 1.0),
                tip: CGColor(srgbRed: CGFloat(acc.r), green: CGFloat(acc.g), blue: CGFloat(acc.b), alpha: 1.0),
                eye: CGColor(srgbRed: CGFloat(eye.r), green: CGFloat(eye.g), blue: CGFloat(eye.b), alpha: 1.0),
                eyeGlint: lighten(eye, by: 0.65),
                accent: CGColor(srgbRed: CGFloat(acc.r), green: CGFloat(acc.g), blue: CGFloat(acc.b), alpha: 1.0),
                markingKind: markingKind,
                customMarking: isCurated ? nil : c.marking,
                legSilhouette: c.legSilhouette
            )
        }

        switch species {
        case .orbWeaver: // Black Widow piano-black + ruby hourglass
            let d = CGColor(srgbRed: 0.04, green: 0.04, blue: 0.05, alpha: 1)
            let m = CGColor(srgbRed: 0.08, green: 0.08, blue: 0.10, alpha: 1)
            let l = CGColor(srgbRed: 0.22, green: 0.23, blue: 0.28, alpha: 1)
            return VoxelPalette(
                outline: CGColor(srgbRed: 0.01, green: 0.01, blue: 0.02, alpha: 1),
                dark: d, mid: m, light: l, abdDark: d, abdMid: m, abdLight: l,
                legDark: CGColor(srgbRed: 0.04, green: 0.04, blue: 0.05, alpha: 1),
                legMid: CGColor(srgbRed: 0.09, green: 0.09, blue: 0.11, alpha: 1),
                tip: CGColor(srgbRed: 0.30, green: 0.32, blue: 0.38, alpha: 1),
                eye: CGColor(srgbRed: 0.94, green: 0.12, blue: 0.16, alpha: 1),
                eyeGlint: CGColor(srgbRed: 1.0, green: 0.72, blue: 0.72, alpha: 1),
                accent: CGColor(srgbRed: 0.92, green: 0.12, blue: 0.16, alpha: 1),
                markingKind: 0, customMarking: nil, legSilhouette: .slender
            )
        case .radioactiveOrigin:
            let d = CGColor(srgbRed: 0.08, green: 0.20, blue: 0.27, alpha: 1)
            let m = CGColor(srgbRed: 0.12, green: 0.32, blue: 0.42, alpha: 1)
            let l = CGColor(srgbRed: 0.20, green: 0.48, blue: 0.60, alpha: 1)
            return VoxelPalette(
                outline: CGColor(srgbRed: 0.04, green: 0.08, blue: 0.11, alpha: 1),
                dark: d, mid: m, light: l, abdDark: d, abdMid: m, abdLight: l,
                legDark: CGColor(srgbRed: 0.08, green: 0.22, blue: 0.28, alpha: 1),
                legMid: CGColor(srgbRed: 0.14, green: 0.34, blue: 0.42, alpha: 1),
                tip: CGColor(srgbRed: 0.22, green: 0.96, blue: 1.0, alpha: 1),
                eye: CGColor(srgbRed: 0.22, green: 0.96, blue: 1.0, alpha: 1),
                eyeGlint: CGColor(srgbRed: 0.90, green: 1.0, blue: 1.0, alpha: 1),
                accent: CGColor(srgbRed: 0.20, green: 0.92, blue: 1.0, alpha: 1),
                markingKind: 1, customMarking: nil, legSilhouette: .slender
            )
        case .mossback: // Robot Spider Stealth (cool carbon-graphite + crimson optics)
            let d = CGColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 1)
            let m = CGColor(srgbRed: 0.21, green: 0.22, blue: 0.26, alpha: 1)
            let l = CGColor(srgbRed: 0.42, green: 0.44, blue: 0.50, alpha: 1)
            return VoxelPalette(
                outline: CGColor(srgbRed: 0.05, green: 0.05, blue: 0.07, alpha: 1),
                dark: d, mid: m, light: l, abdDark: d, abdMid: m, abdLight: l,
                legDark: CGColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 1),
                legMid: CGColor(srgbRed: 0.24, green: 0.25, blue: 0.30, alpha: 1),
                tip: CGColor(srgbRed: 0.92, green: 0.18, blue: 0.22, alpha: 1),
                eye: CGColor(srgbRed: 0.96, green: 0.14, blue: 0.18, alpha: 1),
                eyeGlint: CGColor(srgbRed: 1.0, green: 0.72, blue: 0.72, alpha: 1),
                accent: CGColor(srgbRed: 0.92, green: 0.18, blue: 0.22, alpha: 1),
                markingKind: 2, customMarking: nil, legSilhouette: .stocky
            )
        case .jumpingSpider:
            let d = CGColor(srgbRed: 0.18, green: 0.18, blue: 0.20, alpha: 1)
            let m = CGColor(srgbRed: 0.28, green: 0.28, blue: 0.32, alpha: 1)
            let l = CGColor(srgbRed: 0.44, green: 0.44, blue: 0.48, alpha: 1)
            return VoxelPalette(
                outline: CGColor(srgbRed: 0.06, green: 0.06, blue: 0.08, alpha: 1),
                dark: d, mid: m, light: l, abdDark: d, abdMid: m, abdLight: l,
                legDark: CGColor(srgbRed: 0.18, green: 0.18, blue: 0.20, alpha: 1),
                legMid: CGColor(srgbRed: 0.30, green: 0.30, blue: 0.34, alpha: 1),
                tip: CGColor(srgbRed: 0.94, green: 0.90, blue: 0.82, alpha: 1),
                eye: CGColor(srgbRed: 0.20, green: 0.96, blue: 0.66, alpha: 1),
                eyeGlint: CGColor(srgbRed: 0.88, green: 1.0, blue: 0.94, alpha: 1),
                accent: CGColor(srgbRed: 0.94, green: 0.92, blue: 0.88, alpha: 1),
                markingKind: 3, customMarking: nil, legSilhouette: .stocky
            )
        case .tarantula:
            let d = CGColor(srgbRed: 0.13, green: 0.10, blue: 0.09, alpha: 1)
            let m = CGColor(srgbRed: 0.23, green: 0.17, blue: 0.14, alpha: 1)
            let l = CGColor(srgbRed: 0.44, green: 0.32, blue: 0.24, alpha: 1)
            return VoxelPalette(
                outline: CGColor(srgbRed: 0.06, green: 0.05, blue: 0.05, alpha: 1),
                dark: d, mid: m, light: l, abdDark: d, abdMid: m, abdLight: l,
                legDark: CGColor(srgbRed: 0.16, green: 0.13, blue: 0.12, alpha: 1),
                legMid: CGColor(srgbRed: 0.24, green: 0.19, blue: 0.17, alpha: 1),
                tip: CGColor(srgbRed: 0.44, green: 0.32, blue: 0.24, alpha: 1),
                eye: CGColor(srgbRed: 0.02, green: 0.02, blue: 0.03, alpha: 1),
                eyeGlint: CGColor(srgbRed: 0.92, green: 0.90, blue: 0.86, alpha: 1),
                accent: CGColor(srgbRed: 0.93, green: 0.42, blue: 0.12, alpha: 1),
                markingKind: 4, customMarking: nil, legSilhouette: .stocky
            )
        case .suitSpider:
            let d = CGColor(srgbRed: 0.68, green: 0.12, blue: 0.12, alpha: 1)
            let m = CGColor(srgbRed: 0.88, green: 0.20, blue: 0.18, alpha: 1)
            let l = CGColor(srgbRed: 0.98, green: 0.44, blue: 0.34, alpha: 1)
            return VoxelPalette(
                outline: CGColor(srgbRed: 0.28, green: 0.05, blue: 0.06, alpha: 1),
                dark: d, mid: m, light: l, abdDark: d, abdMid: m, abdLight: l,
                legDark: CGColor(srgbRed: 0.66, green: 0.12, blue: 0.12, alpha: 1),
                legMid: CGColor(srgbRed: 0.86, green: 0.22, blue: 0.18, alpha: 1),
                tip: CGColor(srgbRed: 0.98, green: 0.82, blue: 0.40, alpha: 1),
                eye: CGColor(srgbRed: 1.0, green: 0.92, blue: 0.62, alpha: 1),
                eyeGlint: CGColor(srgbRed: 1.0, green: 1.0, blue: 0.92, alpha: 1),
                accent: CGColor(srgbRed: 0.98, green: 0.82, blue: 0.40, alpha: 1),
                markingKind: 5, customMarking: nil, legSilhouette: .slender
            )
        }
    }

    // MARK: - 1. Voxel Spider V2 Renderer

    /// Shrinks an image until each of its pixels is one cell.
    private static func pixelated(_ image: CGImage, longest: Int) -> CGImage? {
        let scale = Double(longest) / Double(max(image.width, image.height))
        let width = max(1, Int((Double(image.width) * scale).rounded())), height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        // Pixels are there or not. Half-clear ones along the edge look blurred.
        if let data = ctx.data {
            for y in 0..<height {
                let row = data.advanced(by: y * ctx.bytesPerRow).bindMemory(to: UInt8.self, capacity: width * 4)
                for x in 0..<width {
                    let pixel = row + x * 4, alpha = Int(pixel[3])
                    for c in 0..<3 { pixel[c] = alpha < 128 ? 0 : UInt8(min(255, Int(pixel[c]) * 255 / alpha)) }
                    pixel[3] = alpha < 128 ? 0 : 255
                }
            }
        }
        return ctx.makeImage()
    }

    @MainActor static func drawLowResSpider(
        agent: SpiderAgent,
        species: SpiderSpecies,
        custom: CustomSpiderPreset?,
        scale: Double,
        elapsedTime: Double,
        in ctx: CGContext,
        isDarkMode: Bool,
        forceCustomRendering: Bool = false
    ) {
        if agent.isVanished { return }

        let pal = voxelPalette(species: species, custom: custom, forceCustomRendering: forceCustomRendering)
        let s = max(0.5, scale)
        let p = CGFloat(max(1.5, (1.65 * s).rounded()))
        let snapPos = Vec2(
            x: (agent.position.x / Double(p)).rounded() * Double(p),
            y: (agent.position.y / Double(p)).rounded() * Double(p)
        )
        // Quantize heading into 24 crisp retro steps (15° increments) for authentic pixel-art feel
        let stepAngle = Double.pi / 12.0
        let heading = (agent.heading / stepAngle).rounded() * stepAngle

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)

        var renderAlpha = agent.cloakAlpha
        if let w = agent.warpState, w.progress < 0 {
            let charge = Math2D.smoothstep(Math2D.clamp(1.0 + w.progress * 3.0, min: 0, max: 1))
            renderAlpha *= (1.0 - charge * 0.28)
        } else if agent.warpArrivePulse > 0.02 {
            renderAlpha *= (1.0 - agent.warpArrivePulse * 0.42)
        }
        if renderAlpha < 0.98 {
            ctx.setAlpha(CGFloat(max(0.18, renderAlpha)))
        }

        let sprite = custom.flatMap { cachedSpriteImage(for: $0) }

        // Subtle pixel drop shadow
        ctx.saveGState()
        ctx.translateBy(x: CGFloat(snapPos.x) + p * 1.5, y: CGFloat(snapPos.y) - p * 1.5)
        ctx.rotate(by: CGFloat(heading - .pi * 0.5))
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: isDarkMode ? 0.34 : 0.20))
        if sprite == nil { ctx.fill(CGRect(x: -5 * p, y: -11 * p, width: 11 * p, height: 19 * p)) }
        ctx.restoreGState()

        // World-space stepped IK legs (first pass dark outline, second pass shaded leg + knee + tip)
        let cosH = cos(heading - .pi * 0.5)
        let sinH = sin(heading - .pi * 0.5)
        func toPixelGrid(_ w: Vec2) -> (Int, Int) {
            let dx = w.x - snapPos.x
            let dy = w.y - snapPos.y
            let lx = dx * cosH + dy * sinH
            let ly = -dx * sinH + dy * cosH
            return (Int((lx / Double(p)).rounded()), Int((ly / Double(p)).rounded()))
        }

        ctx.translateBy(x: CGFloat(snapPos.x), y: CGFloat(snapPos.y))
        ctx.rotate(by: CGFloat(heading - .pi * 0.5))

        // Compute leg grid points from live IK legs (clamped cleanly so legs stay chunky & readable)
        var legSegs: [(Int, Int, Int, Int, Int, Int)] = []
        for leg in agent.ik.legs where sprite == nil || custom?.spriteDrawsProceduralLegs == true {
            let h = toPixelGrid(leg.worldHip)
            let k = toPixelGrid(leg.worldKnee)
            let f = toPixelGrid(leg.worldFoot)
            legSegs.append((h.0, h.1, k.0, k.1, f.0, f.1))
        }

        // Pass 1: batched pixel legs (1 fillPath per color instead of per-pixel draw calls)
        func addGridLine(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, to path: inout LowResPixelPath) {
            var x = x0, y = y0
            let dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1
            let dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1
            var err = dx + dy
            while true {
                path.addCell(x: x, y: y)
                if x == x1 && y == y1 { break }
                let e2 = 2 * err
                if e2 >= dy { err += dy; x += sx }
                if e2 <= dx { err += dx; y += sy }
            }
        }
        var outlineBatch = LowResPixelPath(cellSize: p, centered: false)
        var midBatch = LowResPixelPath(cellSize: p, centered: false)
        var darkBatch = LowResPixelPath(cellSize: p, centered: false)
        var jointBatch = LowResPixelPath(cellSize: p, centered: false)
        var tipBatch = LowResPixelPath(cellSize: p, centered: false)

        switch pal.legSilhouette {
        case .slender:
            for (hx, hy, kx, ky, fx, fy) in legSegs {
                for (ox, oy) in [(0, 1), (0, -1)] {
                    addGridLine(hx + ox, hy + oy, kx + ox, ky + oy, to: &outlineBatch)
                    addGridLine(kx + ox, ky + oy, fx + ox, fy + oy, to: &outlineBatch)
                }
                addGridLine(hx, hy, kx, ky, to: &midBatch)
                addGridLine(kx, ky, fx, fy, to: &darkBatch)
                jointBatch.addCell(x: kx, y: ky)
                tipBatch.addCell(x: fx, y: fy)
            }
            if !outlineBatch.isEmpty { ctx.setFillColor(pal.outline); ctx.addPath(outlineBatch.cgPath); ctx.fillPath() }
            if !midBatch.isEmpty { ctx.setFillColor(pal.legMid); ctx.addPath(midBatch.cgPath); ctx.fillPath() }
            if !darkBatch.isEmpty { ctx.setFillColor(pal.legDark); ctx.addPath(darkBatch.cgPath); ctx.fillPath() }
            if !jointBatch.isEmpty { ctx.setFillColor(pal.light); ctx.addPath(jointBatch.cgPath); ctx.fillPath() }
            if !tipBatch.isEmpty { ctx.setFillColor(pal.tip); ctx.addPath(tipBatch.cgPath); ctx.fillPath() }
        case .stocky:
            for (hx, hy, kx, ky, fx, fy) in legSegs {
                for (ox, oy) in [(-1,-1),(0,-1),(1,-1),(-1,0),(1,0),(-1,1),(0,1),(1,1)] {
                    addGridLine(hx + ox, hy + oy, kx + ox, ky + oy, to: &outlineBatch)
                    addGridLine(kx + ox, ky + oy, fx + ox, fy + oy, to: &outlineBatch)
                }
                for (ox, oy) in [(0,0),(1,0),(0,1)] {
                    addGridLine(hx + ox, hy + oy, kx + ox, ky + oy, to: &midBatch)
                }
                addGridLine(kx, ky, fx, fy, to: &darkBatch)
                for (ox, oy) in [(0,0),(1,0),(0,1),(1,1)] { jointBatch.addCell(x: kx + ox, y: ky + oy) }
                tipBatch.addCell(x: fx, y: fy)
            }
            if !outlineBatch.isEmpty { ctx.setFillColor(pal.outline); ctx.addPath(outlineBatch.cgPath); ctx.fillPath() }
            if !midBatch.isEmpty { ctx.setFillColor(pal.legMid); ctx.addPath(midBatch.cgPath); ctx.fillPath() }
            if !darkBatch.isEmpty { ctx.setFillColor(pal.legDark); ctx.addPath(darkBatch.cgPath); ctx.fillPath() }
            if !jointBatch.isEmpty { ctx.setFillColor(pal.accent); ctx.addPath(jointBatch.cgPath); ctx.fillPath() }
            if !tipBatch.isEmpty { ctx.setFillColor(pal.tip); ctx.addPath(tipBatch.cgPath); ctx.fillPath() }
        case .calligraphic:
            for (hx, hy, kx, ky, fx, fy) in legSegs {
                addGridLine(hx, hy + 1, kx, ky + 1, to: &darkBatch)
                addGridLine(hx, hy, kx, ky, to: &midBatch)
                addGridLine(kx, ky, fx, fy, to: &midBatch)
                tipBatch.addCell(x: fx, y: fy)
            }
            if !darkBatch.isEmpty { ctx.setFillColor(pal.legDark); ctx.addPath(darkBatch.cgPath); ctx.fillPath() }
            if !midBatch.isEmpty { ctx.setFillColor(pal.legMid); ctx.addPath(midBatch.cgPath); ctx.fillPath() }
            if !tipBatch.isEmpty { ctx.setFillColor(pal.tip); ctx.addPath(tipBatch.cgPath); ctx.fillPath() }
        }

        if let sprite {
            let longest = custom?.spriteDrawsProceduralLegs == true ? 18 : 29
            if let small = pixelated(sprite, longest: longest) {
                let size = CGSize(width: CGFloat(small.width) * p, height: CGFloat(small.height) * p)
                ctx.interpolationQuality = .none
                ctx.draw(small, in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
            }
            ctx.restoreGState()
            return
        }

        // Chunky Voxel Abdomen (uses abdDark/abdMid/abdLight so Spider Studio abdomenColor works!)
        pxFill(-5, -12, 11, 10, p: p, color: pal.outline, in: ctx)
        pxFill(-4, -11, 9, 8, p: p, color: pal.abdDark, in: ctx)
        pxFill(-4, -10, 8, 7, p: p, color: pal.abdMid, in: ctx)
        pxFill(-4, -4, 8, 1, p: p, color: pal.abdLight, in: ctx)
        pxFill(-4, -10, 1, 6, p: p, color: pal.abdLight, in: ctx)

        // Custom Spider Studio marking (if customized) OR species default pixel marking
        if let customMark = pal.customMarking {
            switch customMark {
            case .none:
                break
            case .hourglass:
                pxFill(-2, -10, 5, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-1, -9, 3, 1, p: p, color: pal.accent, in: ctx)
                pxFill(0, -8, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-1, -7, 3, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-2, -6, 5, 1, p: p, color: pal.accent, in: ctx)
            case .cross:
                pxFill(0, -10, 1, 6, p: p, color: pal.accent, in: ctx)
                pxFill(-2, -7, 5, 1, p: p, color: pal.accent, in: ctx)
            case .chevrons:
                for row in [-10, -8, -6] {
                    pxFill(-2, row, 1, 1, p: p, color: pal.accent, in: ctx)
                    pxFill(-1, row + 1, 3, 1, p: p, color: pal.accent, in: ctx)
                    pxFill(2, row, 1, 1, p: p, color: pal.accent, in: ctx)
                }
            case .suitEmblem:
                pxFill(-1, -9, 3, 3, p: p, color: pal.accent, in: ctx)
                pxFill(-3, -9, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(3, -9, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-3, -7, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(3, -7, 1, 1, p: p, color: pal.accent, in: ctx)
            case .bioSpots:
                pxFill(-3, -9, 2, 2, p: p, color: pal.accent, in: ctx)
                pxFill(2, -9, 2, 2, p: p, color: pal.accent, in: ctx)
                pxFill(0, -6, 1, 2, p: p, color: pal.eyeGlint, in: ctx)
                pxFill(-2, -6, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(2, -6, 1, 1, p: p, color: pal.accent, in: ctx)
            case .sunburst:
                pxFill(-1, -9, 3, 3, p: p, color: pal.accent, in: ctx)
                pxFill(0, -8, 1, 1, p: p, color: pal.eyeGlint, in: ctx)
                pxFill(0, -10, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(0, -5, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-3, -8, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(3, -8, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-2, -10, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(2, -10, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-2, -6, 1, 1, p: p, color: pal.accent, in: ctx)
                pxFill(2, -6, 1, 1, p: p, color: pal.accent, in: ctx)
            case .fleur:
                pxFill(0, -10, 1, 6, p: p, color: pal.accent, in: ctx)
                pxFill(-2, -9, 1, 2, p: p, color: pal.accent, in: ctx)
                pxFill(2, -9, 1, 2, p: p, color: pal.accent, in: ctx)
                pxFill(-1, -8, 3, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-2, -6, 5, 1, p: p, color: pal.accent, in: ctx)
            case .koiScales:
                for (rx, ry) in [(-3, -10), (0, -10), (2, -10), (-2, -8), (1, -8), (-3, -6), (0, -6), (2, -6)] {
                    pxFill(rx, ry, 2, 1, p: p, color: pal.accent, in: ctx)
                }
            case .tigerBrindle:
                for row in [-10, -8, -6] {
                    pxFill(-4, row, 3, 1, p: p, color: pal.accent, in: ctx)
                    pxFill(2, row, 3, 1, p: p, color: pal.accent, in: ctx)
                }
            case .keyhole:
                pxFill(-1, -7, 3, 3, p: p, color: pal.accent, in: ctx)
                pxFill(0, -10, 1, 3, p: p, color: pal.accent, in: ctx)
                pxFill(-1, -10, 3, 1, p: p, color: pal.accent, in: ctx)
            case .lotus:
                pxFill(0, -10, 1, 5, p: p, color: pal.accent, in: ctx)
                pxFill(-2, -9, 1, 3, p: p, color: pal.accent, in: ctx)
                pxFill(2, -9, 1, 3, p: p, color: pal.accent, in: ctx)
                pxFill(-3, -8, 1, 2, p: p, color: pal.accent, in: ctx)
                pxFill(3, -8, 1, 2, p: p, color: pal.accent, in: ctx)
                pxFill(-1, -6, 3, 1, p: p, color: pal.eyeGlint, in: ctx)
            }
        } else {
            switch pal.markingKind {
            case 0: // Classic / Orb Weaver crimson hourglass + voxel shade blocks
                pxFill(-3, -9, 2, 2, p: p, color: pal.abdDark, in: ctx)
                pxFill(1, -6, 2, 2, p: p, color: pal.abdDark, in: ctx)
                pxFill(-1, -9, 3, 1, p: p, color: pal.accent, in: ctx)
                pxFill(0, -8, 1, 2, p: p, color: pal.accent, in: ctx)
                pxFill(-1, -6, 3, 1, p: p, color: pal.accent, in: ctx)
            case 1: // Bioluminescent glowing twin pixel vents
                pxFill(-3, -9, 2, 4, p: p, color: pal.accent, in: ctx)
                pxFill(2, -9, 2, 4, p: p, color: pal.accent, in: ctx)
                pxFill(-2, -8, 1, 2, p: p, color: pal.eyeGlint, in: ctx)
                pxFill(2, -8, 1, 2, p: p, color: pal.eyeGlint, in: ctx)
            case 2: // Robot / Warp obsidian runes or glowing core
                pxFill(-2, -9, 2, 2, p: p, color: pal.accent, in: ctx)
                pxFill(1, -7, 2, 2, p: p, color: pal.accent, in: ctx)
                pxFill(-1, -6, 1, 1, p: p, color: pal.eyeGlint, in: ctx)
                pxFill(1, -10, 1, 1, p: p, color: pal.eyeGlint, in: ctx)
            case 3: // Jumping velvet bands
                pxFill(-3, -9, 7, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-2, -7, 5, 1, p: p, color: pal.accent, in: ctx)
                pxFill(-1, -5, 3, 1, p: p, color: pal.accent, in: ctx)
            case 4: // Tarantula fur, on the abdomen and sticking out around it
                for (x, y) in [(-3, -10), (1, -10), (-1, -9), (3, -8), (-2, -7), (1, -6), (-3, -5), (2, -4)] {
                    pxFill(x, y, 1, 1, p: p, color: pal.abdLight, in: ctx)
                }
                for (x, y) in [(-6, -11), (-6, -8), (-6, -5), (6, -11), (6, -8), (6, -5), (-4, -13), (-1, -13), (2, -13), (4, -13)] {
                    pxFill(x, y, 1, 1, p: p, color: pal.abdLight, in: ctx)
                }
            default: // Origami diagonal fold
                for k in 0..<5 {
                    pxFill(-3 + k, -10 + k, 2, 1, p: p, color: pal.accent, in: ctx)
                }
                pxFill(1, -9, 2, 2, p: p, color: pal.eyeGlint, in: ctx)
            }
        }

        // Chunky Thorax / Waist (7x4)
        pxFill(-3, -2, 7, 4, p: p, color: pal.outline, in: ctx)
        pxFill(-2, -1, 5, 2, p: p, color: pal.mid, in: ctx)
        pxFill(-2, 0, 4, 1, p: p, color: pal.light, in: ctx)

        // Chunky Square Head (9x7)
        pxFill(-4, 2, 9, 7, p: p, color: pal.outline, in: ctx)
        pxFill(-3, 3, 7, 5, p: p, color: pal.dark, in: ctx)
        pxFill(-3, 4, 6, 4, p: p, color: pal.mid, in: ctx)
        pxFill(-3, 7, 6, 1, p: p, color: pal.light, in: ctx)

        // Glowing Pixel Eyes + specular glint
        if pal.markingKind == 3 {
            pxFill(-3, 5, 2, 2, p: p, color: pal.eye, in: ctx)
            pxFill(2, 5, 2, 2, p: p, color: pal.eye, in: ctx)
            pxFill(-3, 6, 1, 1, p: p, color: pal.eyeGlint, in: ctx)
            pxFill(2, 6, 1, 1, p: p, color: pal.eyeGlint, in: ctx)
        } else {
            pxFill(-3, 6, 2, 1, p: p, color: pal.eye, in: ctx)
            pxFill(2, 6, 2, 1, p: p, color: pal.eye, in: ctx)
            pxFill(-2, 7, 1, 1, p: p, color: pal.eyeGlint, in: ctx)
            pxFill(2, 7, 1, 1, p: p, color: pal.eyeGlint, in: ctx)
            pxFill(-1, 5, 1, 1, p: p, color: pal.eye, in: ctx)
            pxFill(1, 5, 1, 1, p: p, color: pal.eye, in: ctx)
        }

        // Mandibles
        pxFill(-2, 9, 1, 1, p: p, color: pal.outline, in: ctx)
        pxFill(2, 9, 1, 1, p: p, color: pal.outline, in: ctx)

        ctx.restoreGState()
    }

    // MARK: - 2. Dual-Tone Pixel Web Renderer

    static func drawLowResWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        guard opacity > 0.01 else { return }

        let cell = CGFloat(max(2.0, (2.0 * sim.settings.sizeScale).rounded()))
        let base = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let silkType = sim.settings.silkTint

        var anchorPath = LowResPixelPath(cellSize: cell)
        var spokePath = LowResPixelPath(cellSize: cell)
        var spiralPath = LowResPixelPath(cellSize: cell)
        var dewPath = LowResPixelPath(cellSize: cell)

        for (i, strand) in web.strands.enumerated() {
            guard strand.isActive else { continue }
            if strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25 { continue }
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let ctrl = web.controlPoint(for: strand)
            switch strand.kind {
            case .anchor: anchorPath.addCurve(from: a, control: ctrl, to: b)
            case .spoke, .bridge: spokePath.addCurve(from: a, control: ctrl, to: b)
            case .spiral:
                spiralPath.addCurve(from: a, control: ctrl, to: b)
                if silkType == .dewdrop && i % 2 == 0 {
                    let mid = a * 0.25 + ctrl * 0.5 + b * 0.25
                    dewPath.addCell(at: mid)
                }
            }
        }

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)

        func fillDualTone(_ path: LowResPixelPath, alpha: CGFloat) {
            guard !path.isEmpty else { return }
            // Dark shadow pixel shifted 1 cell down for high legibility on both light & dark wallpapers
            ctx.saveGState()
            ctx.translateBy(x: 0, y: -cell)
            ctx.setFillColor(CGColor(srgbRed: 0.02, green: 0.02, blue: 0.04, alpha: alpha * 0.34))
            ctx.addPath(path.cgPath)
            ctx.fillPath()
            ctx.restoreGState()

            ctx.setFillColor(CGColor(srgbRed: base.r, green: base.g, blue: base.b, alpha: alpha))
            ctx.addPath(path.cgPath)
            ctx.fillPath()
        }

        fillDualTone(spiralPath, alpha: CGFloat(Math2D.clamp(opacity * 0.56, min: 0.14, max: 0.88)))
        fillDualTone(spokePath, alpha: CGFloat(Math2D.clamp(opacity * 0.74, min: 0.18, max: 0.94)))
        fillDualTone(anchorPath, alpha: CGFloat(Math2D.clamp(opacity * 0.84, min: 0.22, max: 0.96)))

        if !dewPath.isEmpty {
            ctx.setFillColor(CGColor(srgbRed: 0.82, green: 0.96, blue: 1.0, alpha: CGFloat(min(0.95, opacity * 0.92))))
            ctx.addPath(dewPath.cgPath)
            ctx.fillPath()
        }

        // Pixel Cocoons
        for cocoon in web.cachedCocoons {
            let fade = Math2D.clamp(cocoon.life / 30.0, min: 0.2, max: 1.0)
            let cx = (cocoon.position.x / Double(cell)).rounded() * Double(cell)
            let cy = (cocoon.position.y / Double(cell)).rounded() * Double(cell)
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(cx), y: CGFloat(cy))
            pxFill(-3, -2, 7, 5, p: cell, color: CGColor(srgbRed: 0.08, green: 0.09, blue: 0.12, alpha: CGFloat(0.6 * fade * opacity)), in: ctx)
            pxFill(-2, -1, 5, 3, p: cell, color: CGColor(srgbRed: 0.92, green: 0.95, blue: 0.98, alpha: CGFloat(0.92 * fade * opacity)), in: ctx)
            pxFill(-2, 0, 5, 1, p: cell, color: CGColor(srgbRed: 0.65, green: 0.70, blue: 0.76, alpha: CGFloat(0.85 * fade * opacity)), in: ctx)
            ctx.restoreGState()
        }

        // Pixel Window Tethers
        if !web.windowTethers.isEmpty {
            var tetherPath = LowResPixelPath(cellSize: cell)
            for t in web.windowTethers where t.webNodeIndex < web.nodes.count {
                tetherPath.addLine(from: web.nodes[t.webNodeIndex].position, to: t.windowPoint)
            }
            fillDualTone(tetherPath, alpha: CGFloat(opacity * 0.62))
        }

        ctx.restoreGState()
    }

    static func drawLowResLiveWeb(sim: WorldSimulation, in ctx: CGContext, isDarkMode: Bool) {
        let web = sim.web
        let opacity = sim.settings.webOpacity
        guard opacity > 0.01 else { return }

        let cell = CGFloat(max(2.0, (2.0 * sim.settings.sizeScale).rounded()))
        let base = silkBaseColor(for: sim, isDarkMode: isDarkMode)

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)

        for strand in web.strands where strand.isActive && (strand.glow > 0.05 || abs(strand.vibrationAmp) > 0.25) {
            let a = web.nodes[strand.a].position
            let b = web.nodes[strand.b].position
            let ctrl = web.controlPoint(for: strand)
            let boost = min(0.42, abs(strand.vibrationAmp) * 0.16) + strand.glow * 0.42
            let alpha = CGFloat(Math2D.clamp(opacity * 0.65 + boost, min: 0.14, max: 0.96))
            var path = LowResPixelPath(cellSize: cell)
            path.addCurve(from: a, control: ctrl, to: b)
            ctx.setFillColor(CGColor(srgbRed: base.r, green: base.g, blue: base.b, alpha: alpha))
            ctx.addPath(path.cgPath)
            ctx.fillPath()
        }

        for thread in web.danglingThreads {
            guard thread.anchorNode < web.nodes.count else { continue }
            let anchor = web.nodes[thread.anchorNode].position
            let fade = Math2D.clamp(thread.life / 7.0, min: 0, max: 1)
            var path = LowResPixelPath(cellSize: cell)
            path.addLine(from: anchor, to: thread.tip)
            ctx.setFillColor(CGColor(srgbRed: base.r, green: base.g, blue: base.b, alpha: CGFloat(opacity * 0.62 * fade)))
            ctx.addPath(path.cgPath)
            ctx.fillPath()
        }

        ctx.restoreGState()
    }

    static func drawLowResSilkLine(from a: Vec2, to b: Vec2, sim: WorldSimulation, isDarkMode: Bool, in ctx: CGContext) {
        let cell = CGFloat(max(2.0, (2.0 * sim.settings.sizeScale).rounded()))
        let base = silkBaseColor(for: sim, isDarkMode: isDarkMode)
        let alpha = CGFloat(Math2D.clamp(sim.settings.webOpacity * 0.72, min: 0.22, max: 0.92))
        var path = LowResPixelPath(cellSize: cell)
        path.addLine(from: a, to: b)

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)
        ctx.setFillColor(CGColor(srgbRed: base.r, green: base.g, blue: base.b, alpha: alpha))
        ctx.addPath(path.cgPath)
        ctx.fillPath()
        ctx.restoreGState()
    }

    // MARK: - 3. Outlined 16-Bit Pixel Bugs & Voxel Debris

    static func drawLowResBugs(sim: WorldSimulation, in ctx: CGContext) {
        let s = max(0.5, sim.settings.sizeScale)
        let p = CGFloat(max(1.5, (1.8 * s).rounded()))
        let bk = CGColor(srgbRed: 0.04, green: 0.04, blue: 0.06, alpha: 1.0)

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)

        for bug in sim.bugs.bugs {
            let bx = (bug.position.x / Double(p)).rounded() * Double(p)
            let by = (bug.position.y / Double(p)).rounded() * Double(p)
            let flapUp = sin(bug.wingPhase) >= 0

            ctx.saveGState()
            ctx.translateBy(x: CGFloat(bx), y: CGFloat(by))
            let qHeading = (bug.heading / (.pi / 8.0)).rounded() * (.pi / 8.0)
            ctx.rotate(by: CGFloat(qHeading - .pi * 0.5))

            let wingY = flapUp ? 0 : -1
            switch bug.kind {
            case .bumblebee:
                let yellow = CGColor(srgbRed: 0.98, green: 0.78, blue: 0.14, alpha: 1)
                pxFill(-5, wingY, 4, 2, p: p, color: CGColor(srgbRed: 0.82, green: 0.94, blue: 1.0, alpha: 0.76), in: ctx)
                pxFill(2, wingY, 4, 2, p: p, color: CGColor(srgbRed: 0.82, green: 0.94, blue: 1.0, alpha: 0.76), in: ctx)
                pxFill(-2, -3, 5, 7, p: p, color: bk, in: ctx)
                pxFill(-1, -2, 3, 5, p: p, color: yellow, in: ctx)
                pxFill(-1, -1, 3, 1, p: p, color: bk, in: ctx)
                pxFill(-1, 1, 3, 1, p: p, color: bk, in: ctx)
            case .ladybug:
                pxFill(-3, -3, 7, 7, p: p, color: bk, in: ctx)
                pxFill(-2, -2, 5, 5, p: p, color: CGColor(srgbRed: 0.92, green: 0.14, blue: 0.16, alpha: 1), in: ctx)
                pxFill(0, -2, 1, 5, p: p, color: bk, in: ctx)
                pxFill(-2, 0, 1, 1, p: p, color: bk, in: ctx)
                pxFill(2, 0, 1, 1, p: p, color: bk, in: ctx)
                pxFill(-1, -1, 1, 1, p: p, color: bk, in: ctx)
                pxFill(1, -1, 1, 1, p: p, color: bk, in: ctx)
            case .moth, .butterfly:
                let wy = flapUp ? -1 : -2
                let wingCol = bug.kind == .butterfly
                    ? CGColor(srgbRed: 0.96, green: 0.56, blue: 0.18, alpha: 1)
                    : CGColor(srgbRed: 0.92, green: 0.86, blue: 0.72, alpha: 1)
                let spotCol = bug.kind == .butterfly
                    ? CGColor(srgbRed: 0.14, green: 0.12, blue: 0.14, alpha: 1)
                    : CGColor(srgbRed: 0.68, green: 0.48, blue: 0.26, alpha: 1)
                pxFill(-5, wy - 1, 11, 5, p: p, color: bk, in: ctx)
                pxFill(-4, wy, 3, 3, p: p, color: wingCol, in: ctx)
                pxFill(2, wy, 3, 3, p: p, color: wingCol, in: ctx)
                pxFill(-3, wy + 1, 1, 1, p: p, color: spotCol, in: ctx)
                pxFill(3, wy + 1, 1, 1, p: p, color: spotCol, in: ctx)
                pxFill(-1, -2, 3, 5, p: p, color: CGColor(srgbRed: 0.46, green: 0.36, blue: 0.28, alpha: 1), in: ctx)
            case .dragonfly:
                pxFill(-6, wingY + 1, 5, 1, p: p, color: CGColor(srgbRed: 0.74, green: 0.94, blue: 1.0, alpha: 0.78), in: ctx)
                pxFill(2, wingY + 1, 5, 1, p: p, color: CGColor(srgbRed: 0.74, green: 0.94, blue: 1.0, alpha: 0.78), in: ctx)
                pxFill(-4, wingY - 1, 3, 1, p: p, color: CGColor(srgbRed: 0.74, green: 0.94, blue: 1.0, alpha: 0.56), in: ctx)
                pxFill(2, wingY - 1, 3, 1, p: p, color: CGColor(srgbRed: 0.74, green: 0.94, blue: 1.0, alpha: 0.56), in: ctx)
                pxFill(-1, -4, 3, 8, p: p, color: bk, in: ctx)
                pxFill(0, -3, 1, 6, p: p, color: CGColor(srgbRed: 0.14, green: 0.78, blue: 0.98, alpha: 1), in: ctx)
            case .firefly:
                let glowA = CGFloat(0.20 + 0.35 * bug.fireflyGlow)
                pxFill(-3, -4, 7, 4, p: p, color: CGColor(srgbRed: 1.0, green: 0.92, blue: 0.26, alpha: glowA), in: ctx)
                pxFill(-2, -3, 5, 6, p: p, color: bk, in: ctx)
                pxFill(-1, -2, 3, 2, p: p, color: CGColor(srgbRed: 1.0, green: 0.96, blue: 0.40, alpha: 1), in: ctx)
                pxFill(-1, 0, 3, 2, p: p, color: CGColor(srgbRed: 0.24, green: 0.22, blue: 0.20, alpha: 1), in: ctx)
            case .goldenBeetle:
                pxFill(-3, -3, 7, 7, p: p, color: bk, in: ctx)
                pxFill(-2, -2, 5, 5, p: p, color: CGColor(srgbRed: 0.86, green: 0.64, blue: 0.14, alpha: 1), in: ctx)
                pxFill(-2, 0, 2, 2, p: p, color: CGColor(srgbRed: 1.0, green: 0.88, blue: 0.42, alpha: 1), in: ctx)
                pxFill(0, -2, 1, 4, p: p, color: CGColor(srgbRed: 0.54, green: 0.36, blue: 0.08, alpha: 1), in: ctx)
            case .glitchBug:
                pxFill(-3, -3, 7, 7, p: p, color: bk, in: ctx)
                pxFill(-2, -2, 5, 5, p: p, color: CGColor(srgbRed: 0.20, green: 0.95, blue: 0.85, alpha: 1), in: ctx)
                pxFill(-2, 1, 3, 2, p: p, color: CGColor(srgbRed: 0.95, green: 0.22, blue: 0.78, alpha: 1), in: ctx)
                pxFill(1, -2, 2, 2, p: p, color: CGColor(srgbRed: 1.0, green: 0.95, blue: 0.24, alpha: 1), in: ctx)
            case .gnat, .mosquito:
                pxFill(-4, wingY, 3, 2, p: p, color: CGColor(srgbRed: 0.82, green: 0.90, blue: 0.98, alpha: 0.70), in: ctx)
                pxFill(2, wingY, 3, 2, p: p, color: CGColor(srgbRed: 0.82, green: 0.90, blue: 0.98, alpha: 0.70), in: ctx)
                pxFill(-2, -2, 5, 5, p: p, color: bk, in: ctx)
                pxFill(-1, -1, 3, 3, p: p, color: CGColor(srgbRed: 0.22, green: 0.25, blue: 0.30, alpha: 1), in: ctx)
                pxFill(-1, 2, 1, 1, p: p, color: CGColor(srgbRed: 0.92, green: 0.20, blue: 0.22, alpha: 1), in: ctx)
                pxFill(1, 2, 1, 1, p: p, color: CGColor(srgbRed: 0.92, green: 0.20, blue: 0.22, alpha: 1), in: ctx)
            }

            if bug.silk > 0.08 {
                let wrapAlpha = CGFloat(min(0.92, bug.silk))
                pxFill(-2, -2, 5, 4, p: p, color: CGColor(srgbRed: 0.92, green: 0.95, blue: 0.98, alpha: wrapAlpha), in: ctx)
            }
            ctx.restoreGState()
        }

        // Voxel bug-pop debris cubes
        for d in sim.bugs.debris {
            let t = CGFloat(Math2D.clamp(d.life / max(0.01, d.maxLife), min: 0, max: 1))
            let sz = max(p * 1.4, (3.2 * CGFloat(s)).rounded())
            let dx = (d.position.x / Double(p)).rounded() * Double(p)
            let dy = (d.position.y / Double(p)).rounded() * Double(p)
            let cubeCol: CGColor = {
                switch d.bug {
                case .bumblebee: return CGColor(srgbRed: 0.98, green: 0.80, blue: 0.14, alpha: t)
                case .ladybug: return CGColor(srgbRed: 0.92, green: 0.16, blue: 0.18, alpha: t)
                case .dragonfly: return CGColor(srgbRed: 0.18, green: 0.80, blue: 0.98, alpha: t)
                case .firefly: return CGColor(srgbRed: 1.0, green: 0.94, blue: 0.38, alpha: t)
                case .goldenBeetle: return CGColor(srgbRed: 0.94, green: 0.74, blue: 0.18, alpha: t)
                case .butterfly: return CGColor(srgbRed: 0.96, green: 0.56, blue: 0.18, alpha: t)
                case .glitchBug: return CGColor(srgbRed: 0.86, green: 0.28, blue: 1.0, alpha: t)
                default: return CGColor(srgbRed: 0.88, green: 0.84, blue: 0.74, alpha: t)
                }
            }()
            ctx.setFillColor(CGColor(srgbRed: 0.04, green: 0.04, blue: 0.06, alpha: t * 0.9))
            ctx.fill(CGRect(x: CGFloat(dx) - sz * 0.5 - 1, y: CGFloat(dy) - sz * 0.5 - 1, width: sz + 2, height: sz + 2))
            ctx.setFillColor(cubeCol)
            ctx.fill(CGRect(x: CGFloat(dx) - sz * 0.5, y: CGFloat(dy) - sz * 0.5, width: sz, height: sz))
        }

        ctx.restoreGState()
    }

    // MARK: - 4. Zero-Blur Voxel Ability VFX

    static func drawLowResEnderParticles(agent: SpiderAgent, in ctx: CGContext) {
        // Light, smooth 16-bit 4-stage Warp (Pixel Charge -> Scanline Split -> Gliding Pixel Rift -> Scanline Materialize)
        let warp = agent.warpState
        let arrive = agent.warpArrivePulse
        guard warp != nil || arrive > 0.02 || !agent.enderParticles.isEmpty else { return }

        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)

        if let w = warp {
            if w.progress < 0 {
                // Stage 1: Light contracting pixel brackets
                let charge = CGFloat(Math2D.smoothstep(Math2D.clamp(1.0 + w.progress * 3.0, min: 0, max: 1)))
                let cx = CGFloat(agent.position.x).rounded()
                let cy = CGFloat(agent.position.y).rounded()
                let r = (18.0 - charge * 7.0).rounded()
                let col = CGColor(srgbRed: 0.16, green: 0.94, blue: 1.0, alpha: charge * 0.58)
                ctx.setFillColor(col)
                for (sx, sy) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] as [(CGFloat, CGFloat)] {
                    ctx.fill(CGRect(x: cx + sx * r - (sx > 0 ? 4 : 0), y: cy + sy * r, width: 4, height: 2))
                    ctx.fill(CGRect(x: cx + sx * r, y: cy + sy * r - (sy > 0 ? 4 : 0), width: 2, height: 4))
                }
            } else {
                // Stage 2: Smooth staggered CRT scanlines splitting lightly outward
                if w.progress < 0.42 {
                    let u = CGFloat(w.progress / 0.42)
                    let inv = 1.0 - CGFloat(Math2D.smoothstep(Double(u)))
                    let cx = CGFloat(w.start.x).rounded()
                    let cy = CGFloat(w.start.y).rounded()
                    for k in -2...2 {
                        let dir: CGFloat = (k % 2 == 0) ? 1.0 : -1.0
                        let sw = max(6.0, (18.0 * inv + 4.0).rounded())
                        let ox = (cx + dir * u * 12.0 - sw * 0.5).rounded()
                        let oy = (cy + CGFloat(k) * 4.0).rounded()
                        let col = k == 0
                            ? CGColor(srgbRed: 0.96, green: 0.98, blue: 1.0, alpha: inv * 0.85)
                            : (k % 2 == 0
                               ? CGColor(srgbRed: 0.16, green: 0.94, blue: 1.0, alpha: inv * 0.78)
                               : CGColor(srgbRed: 0.94, green: 0.26, blue: 0.92, alpha: inv * 0.78))
                        ctx.setFillColor(col)
                        ctx.fill(CGRect(x: ox, y: oy, width: sw, height: 2.0))
                    }
                }

                // Stage 3: Gliding 16-bit stepped pixel rift dashes from start -> target
                if w.progress >= 0.08 && w.progress <= 0.94 {
                    let tHead = Math2D.smoothstep(Math2D.clamp((w.progress - 0.08) / 0.62, min: 0, max: 1))
                    let tTail = Math2D.smoothstep(Math2D.clamp((w.progress - 0.26) / 0.68, min: 0, max: 1))
                    let env = CGFloat(sin(Math2D.clamp((w.progress - 0.08) / 0.86, min: 0, max: 1) * .pi))
                    if tHead > tTail + 0.02 {
                        let steps = 6
                        for s in 0...steps {
                            let frac = tTail + (tHead - tTail) * (Double(s) / Double(steps))
                            let pt = Vec2.lerp(w.start, w.target, t: frac)
                            let col = s == steps
                                ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: env * 0.90)
                                : (s % 2 == 0
                                   ? CGColor(srgbRed: 0.16, green: 0.94, blue: 1.0, alpha: env * 0.78)
                                   : CGColor(srgbRed: 0.94, green: 0.26, blue: 0.92, alpha: env * 0.78))
                            ctx.setFillColor(col)
                            ctx.fill(CGRect(x: CGFloat(pt.x).rounded() - 3, y: CGFloat(pt.y).rounded() - 1, width: 6, height: 2))
                        }
                    }
                }
            }
        }

        // Stage 4: Crisp pixel scanline sweep on arrival
        if arrive > 0.02 {
            let p = CGFloat(arrive)
            let cx = CGFloat(agent.position.x).rounded()
            let cy = CGFloat(agent.position.y).rounded()
            let sweepY = (cy + (-12.0 + (1.0 - p) * 24.0)).rounded()
            ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.94, blue: 1.0, alpha: p * 0.78))
            ctx.fill(CGRect(x: cx - 16, y: sweepY, width: 32, height: 2))
        }

        // Light pixel glitch bits from particle bursts
        for (idx, particle) in agent.enderParticles.enumerated() {
            let t = CGFloat(Math2D.clamp(particle.life / max(0.01, particle.maxLife), min: 0, max: 1))
            let px = CGFloat(particle.position.x).rounded()
            let py = CGFloat(particle.position.y).rounded()
            let w: CGFloat = idx % 2 == 0 ? max(4.0, (CGFloat(particle.size) * 1.6).rounded()) : 2.0
            let col: CGColor = {
                switch particle.shade {
                case 0: return CGColor(srgbRed: 0.16, green: 0.94, blue: 1.0, alpha: t * 0.70)
                case 1: return CGColor(srgbRed: 0.94, green: 0.26, blue: 0.92, alpha: t * 0.70)
                default: return CGColor(srgbRed: 0.96, green: 0.98, blue: 1.0, alpha: t * 0.75)
                }
            }()
            ctx.setFillColor(col)
            ctx.fill(CGRect(x: px - w * 0.5, y: py - 1.0, width: w, height: 2.0))
        }
        ctx.restoreGState()
    }

    static func drawLowResVenom(agent: SpiderAgent, scale: Double, in ctx: CGContext) {
        guard !agent.venomProjectiles.isEmpty || !agent.venomSplatters.isEmpty else { return }
        let s = CGFloat(max(0.5, scale))
        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)

        for shot in agent.venomProjectiles {
            let sz = max(4.0, (5.0 * s).rounded())
            let x = CGFloat(shot.position.x).rounded() - sz * 0.5
            let y = CGFloat(shot.position.y).rounded() - sz * 0.5
            ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.16, blue: 0.01, alpha: 0.95))
            ctx.fill(CGRect(x: x - 1, y: y - 1, width: sz + 2, height: sz + 2))
            ctx.setFillColor(CGColor(srgbRed: 0.62, green: 0.96, blue: 0.06, alpha: 0.98))
            ctx.fill(CGRect(x: x, y: y, width: sz, height: sz))
            ctx.setFillColor(CGColor(srgbRed: 0.96, green: 1.0, blue: 0.36, alpha: 0.95))
            ctx.fill(CGRect(x: x + 1, y: y + sz - 2, width: max(1, sz * 0.35), height: max(1, sz * 0.35)))
        }
        for splat in agent.venomSplatters {
            let t = CGFloat(Math2D.clamp(splat.life / max(0.01, splat.maxLife), min: 0, max: 1))
            let sz = max(2.0, (CGFloat(splat.radius) * 1.8 * s).rounded())
            let x = CGFloat(splat.position.x).rounded() - sz * 0.5
            let y = CGFloat(splat.position.y).rounded() - sz * 0.5
            ctx.setFillColor(CGColor(srgbRed: 0.62, green: 0.96, blue: 0.06, alpha: t * 0.92))
            ctx.fill(CGRect(x: x, y: y, width: sz, height: sz))
        }
        ctx.restoreGState()
    }

    static func drawLowResHairPuffs(agent: SpiderAgent, in ctx: CGContext) {
        let color = tarantulaLook(agent.variantIndex).bellyHair
        for puff in agent.hairPuffs {
            ctx.setFillColor(color.cg(CGFloat(Math2D.clamp(puff.life / max(0.01, puff.maxLife), min: 0, max: 1)) * 0.85))
            for i in 0..<18 {
                let angle = CGFloat(i) / 18 * 2 * .pi + hairNoise(i), r = CGFloat(puff.radius) * (0.5 + hairNoise(i + 40) * 0.6)
                ctx.fill(CGRect(x: (CGFloat(puff.position.x) + cos(angle) * r).rounded(), y: (CGFloat(puff.position.y) + sin(angle) * r).rounded(), width: 2, height: 2))
            }
        }
    }

    static func drawLowResIsotopeMotes(agent: SpiderAgent, custom: CustomSpiderPreset?, in ctx: CGContext) {
        guard !agent.isotopeMotes.isEmpty else { return }
        let rgb = radioactiveGlowRGB(custom: custom)
        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setAllowsAntialiasing(false)
        for mote in agent.isotopeMotes {
            let t = CGFloat(Math2D.clamp(mote.life / max(0.01, mote.maxLife), min: 0, max: 1))
            let sz = max(2.0, (CGFloat(mote.radius) * 1.4).rounded())
            ctx.setFillColor(CGColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: t * 0.85))
            ctx.fill(CGRect(x: CGFloat(mote.position.x).rounded(), y: CGFloat(mote.position.y).rounded(), width: sz, height: sz))
        }
        ctx.restoreGState()
    }
}
