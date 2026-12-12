import SwiftUI
import SpiderCore

/// Small spider icon in the colors of its species or palette.
struct SpiderMiniIcon: View, Equatable {
    let species: SpiderSpecies
    var custom: CustomSpiderPreset? = nil
    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (lhs: SpiderMiniIcon, rhs: SpiderMiniIcon) -> Bool {
        lhs.species == rhs.species && lhs.custom == rhs.custom
    }

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width * 0.5
            let cy = size.height * 0.52

            let (legColor, abdColor, headColor, accentColor): (Color, Color, Color, Color) = {
                if let custom {
                    return (
                        Color(red: custom.legColor.r, green: custom.legColor.g, blue: custom.legColor.b),
                        Color(red: custom.abdomenColor.r, green: custom.abdomenColor.g, blue: custom.abdomenColor.b),
                        Color(red: custom.bodyColor.r, green: custom.bodyColor.g, blue: custom.bodyColor.b),
                        Color(red: custom.accentColor.r, green: custom.accentColor.g, blue: custom.accentColor.b)
                    )
                }
                switch species {
                case .orbWeaver:
                    return (
                        Color(red: 0.24, green: 0.16, blue: 0.11),
                        Color(red: 0.16, green: 0.11, blue: 0.08),
                        Color(red: 0.12, green: 0.08, blue: 0.06),
                        Color(red: 0.80, green: 0.62, blue: 0.34)
                    )
                case .jumpingSpider:
                    return (
                        Color(red: 0.14, green: 0.18, blue: 0.22),
                        Color(red: 0.10, green: 0.13, blue: 0.16),
                        Color(red: 0.08, green: 0.20, blue: 0.22),
                        Color(red: 0.12, green: 0.82, blue: 0.68)
                    )
                case .inkMinimal:
                    let ink = colorScheme == .dark ? Color.white.opacity(0.92) : Color.black.opacity(0.88)
                    return (ink, ink, ink, Color.clear)
                case .radioactiveOrigin:
                    return (
                        Color(red: 0.10, green: 0.28, blue: 0.72),
                        Color(red: 0.08, green: 0.20, blue: 0.54),
                        Color(red: 0.10, green: 0.26, blue: 0.68),
                        Color(red: 0.94, green: 0.14, blue: 0.20)
                    )
                case .suitSpider:
                    return (
                        Color(red: 0.86, green: 0.12, blue: 0.18),
                        Color(red: 0.10, green: 0.30, blue: 0.78),
                        Color(red: 0.88, green: 0.12, blue: 0.18),
                        Color.white
                    )
                }
            }()

            let legWidth: CGFloat = species == .jumpingSpider ? 1.5 : 1.15
            var legs = Path()
            let pairs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                (-1.5, -5.5, -6.5, -7.2),
                (-0.5, -1.8, -7.4, -2.6),
                ( 0.8,  1.6, -7.2,  2.4),
                ( 2.0,  4.8, -6.0,  7.4)
            ]
            for side in [-1.0, 1.0] {
                let s = CGFloat(side)
                for (hy, ky, fx, fy) in pairs {
                    let start = CGPoint(x: cx + s * 1.6, y: cy + hy)
                    let knee = CGPoint(x: cx + s * abs(fx) * 0.62, y: cy + ky)
                    let foot = CGPoint(x: cx + s * abs(fx), y: cy + fy)
                    legs.move(to: start)
                    legs.addLine(to: knee)
                    legs.addLine(to: foot)
                }
            }
            ctx.stroke(legs, with: .color(legColor), style: StrokeStyle(lineWidth: legWidth, lineCap: .round, lineJoin: .round))

            let abdW: CGFloat = species == .jumpingSpider ? 5.6 : 5.4
            let abdH: CGFloat = species == .jumpingSpider ? 5.8 : 6.8
            let abdRect = CGRect(x: cx - abdW * 0.5, y: cy + 0.4, width: abdW, height: abdH)
            ctx.fill(Path(ellipseIn: abdRect), with: .color(abdColor))

            let headW: CGFloat = species == .jumpingSpider ? 6.0 : 4.4
            let headH: CGFloat = species == .jumpingSpider ? 4.8 : 4.4
            let headRect = CGRect(x: cx - headW * 0.5, y: cy - headH + 0.6, width: headW, height: headH)
            ctx.fill(Path(ellipseIn: headRect), with: .color(headColor))

            switch species {
            case .orbWeaver:
                var cross = Path()
                cross.move(to: CGPoint(x: cx, y: cy + 2.0))
                cross.addLine(to: CGPoint(x: cx, y: cy + 5.4))
                cross.move(to: CGPoint(x: cx - 1.4, y: cy + 3.4))
                cross.addLine(to: CGPoint(x: cx + 1.4, y: cy + 3.4))
                ctx.stroke(cross, with: .color(accentColor), lineWidth: 1.0)
            case .jumpingSpider:
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 2.0, y: cy - 4.0, width: 1.6, height: 1.6)), with: .color(accentColor))
                ctx.fill(Path(ellipseIn: CGRect(x: cx + 0.4, y: cy - 4.0, width: 1.6, height: 1.6)), with: .color(accentColor))
            case .inkMinimal:
                break
            case .radioactiveOrigin:
                var d = Path()
                d.move(to: CGPoint(x: cx, y: cy + 1.8))
                d.addLine(to: CGPoint(x: cx + 1.7, y: cy + 3.8))
                d.addLine(to: CGPoint(x: cx, y: cy + 5.8))
                d.addLine(to: CGPoint(x: cx - 1.7, y: cy + 3.8))
                d.closeSubpath()
                ctx.fill(d, with: .color(accentColor))
            case .suitSpider:
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.9, y: cy - 3.2, width: 1.5, height: 1.2)), with: .color(accentColor))
                ctx.fill(Path(ellipseIn: CGRect(x: cx + 0.4, y: cy - 3.2, width: 1.5, height: 1.2)), with: .color(accentColor))
            }
        }
    }
}
