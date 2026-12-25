import SpiderCore
import SwiftUI

/// A small portrait, drawn by the same code that draws the spider on the desktop.
struct SpiderMiniIcon: View, Equatable {
    let species: SpiderSpecies
    var custom: CustomSpiderPreset? = nil
    var lowRes: Bool = false
    /// Only the abdomen, to compare markings.
    var closeUp: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (lhs: SpiderMiniIcon, rhs: SpiderMiniIcon) -> Bool {
        lhs.species == rhs.species && lhs.custom == rhs.custom && lhs.lowRes == rhs.lowRes && lhs.closeUp == rhs.closeUp
    }

    private struct Key: Hashable {
        let species: SpiderSpecies
        let look: String
        let lowRes: Bool
        let closeUp: Bool
        let dark: Bool
    }

    @MainActor private static var portraits: [Key: CGImage] = [:]

    var body: some View {
        if let image = Self.portrait(species: species, custom: custom, lowRes: lowRes, closeUp: closeUp, dark: colorScheme == .dark) {
            Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFit()
        }
    }

    @MainActor static func portrait(species: SpiderSpecies, custom: CustomSpiderPreset?, lowRes: Bool, closeUp: Bool, dark: Bool) -> CGImage? {
        let look = custom.map { "\($0.id) \($0.bodyColor) \($0.abdomenColor) \($0.legColor) \($0.accentColor) \($0.eyeColor) \($0.marking) \($0.legSilhouette) \($0.spritePNGData.hashValue) \($0.spriteDrawsProceduralLegs)" }
        let key = Key(species: species, look: look ?? "", lowRes: lowRes, closeUp: closeUp, dark: dark)
        if let cached = portraits[key] { return cached }
        let side = 132
        guard let ctx = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        var agent = SpiderAgent(position: .zero, heading: .pi / 2)
        agent.variantIndex = CustomSpiderPreset.curatedVariantIndex(for: custom) ?? 0
        agent.ik.reset(bodyPosition: .zero, heading: .pi / 2, species: species, sizeScale: 1)
        let reach = agent.ik.legs.flatMap { [$0.worldFoot, $0.worldKnee] }.map { max(abs($0.x), abs($0.y)) }.max() ?? 30
        ctx.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
        let zoom = CGFloat(side) / 2 / (closeUp ? 12.5 : CGFloat(max(18, reach) * (lowRes ? 1.32 : 1) + 3))
        ctx.scaleBy(x: zoom, y: zoom)
        if closeUp { ctx.translateBy(x: 0, y: 10.5) }
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        if dark {
            // Keeps black legs readable on a dark menu.
            ctx.setShadow(offset: .zero, blur: 5, color: CGColor(gray: 1, alpha: 0.6))
        }
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        if lowRes {
            SpiderRenderer.drawLowResSpider(agent: agent, species: species, custom: custom, scale: 1, elapsedTime: 0, in: ctx, isDarkMode: dark)
        } else {
            SpiderRenderer.drawSpider(agent: agent, species: species, custom: custom, scale: 1, elapsedTime: 0, in: ctx, isDarkMode: dark)
        }
        ctx.endTransparencyLayer()
        let image = ctx.makeImage()
        // Editing in the Studio makes a new look with every change.
        if portraits.count > 120 { portraits.removeAll() }
        portraits[key] = image
        return image
    }
}
