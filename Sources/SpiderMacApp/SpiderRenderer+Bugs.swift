import AppKit
import CoreGraphics
import SpiderCore

extension SpiderRenderer {
    static func drawBugs(sim: WorldSimulation, in ctx: CGContext) {
        for bug in sim.bugs.bugs {
            ctx.saveGState()
            ctx.translateBy(x: bug.position.x, y: bug.position.y)
            switch bug.state {
            case .wrapped(let progress):
                // Struggles less and less.
                let kick = CGFloat(1.0 - progress) * 1.3
                ctx.translateBy(x: CGFloat(sin(bug.wingPhase * 0.9)) * kick, y: CGFloat(cos(bug.wingPhase * 0.7)) * kick)
            case .eaten(let progress):
                // Drained a little at a time, then the husk is dropped.
                let left = CGFloat(1.0 - progress * 0.45)
                ctx.scaleBy(x: left, y: left)
                if bug.silk == 0 { ctx.rotate(by: CGFloat(bug.roll * 1.4)) }
                ctx.setAlpha(CGFloat(min(1.0, (1.0 - progress) * 14.0)))
            default:
                break
            }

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
                ctx.setFillColor(CGColor(srgbRed: 0.88, green: 0.14, blue: 0.16, alpha: 0.98))
                ctx.fillEllipse(in: CGRect(x: -3.5, y: -3.8, width: 7.0, height: 7.6))
                ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.08, blue: 0.10, alpha: 0.98))
                ctx.fillEllipse(in: CGRect(x: -1.6, y: 2.4, width: 3.2, height: 2.2))
                ctx.fillEllipse(in: CGRect(x: -2.0, y: -0.5, width: 1.4, height: 1.4))
                ctx.fillEllipse(in: CGRect(x: 0.6, y: -0.5, width: 1.4, height: 1.4))
                ctx.fillEllipse(in: CGRect(x: -0.7, y: -2.4, width: 1.4, height: 1.4))

            case .dragonfly:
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
                ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.95, blue: 1.0, alpha: 0.58))
                ctx.fillEllipse(in: CGRect(x: -5.5, y: 0.5 + wingFlap * 2.0, width: 5.0, height: 3.0))
                ctx.fillEllipse(in: CGRect(x: 0.5, y: 0.5 - wingFlap * 2.0, width: 5.0, height: 3.0))
                ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.80, blue: 0.12, alpha: 0.98))
                ctx.fillEllipse(in: CGRect(x: -3.2, y: -4.2, width: 6.4, height: 8.4))
                ctx.setFillColor(CGColor(srgbRed: 0.10, green: 0.09, blue: 0.08, alpha: 0.96))
                ctx.fill(CGRect(x: -3.0, y: -1.6, width: 6.0, height: 1.5))
                ctx.fill(CGRect(x: -2.8, y: 1.0, width: 5.6, height: 1.5))

            case .glitchBug:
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

            if bug.silk > 0 { drawSilkWrap(bug: bug, in: ctx) }

            ctx.restoreGState()
        }
    }

    /// Silk building up over the prey. The bands travel as it is rolled.
    private static func drawSilkWrap(bug: DesktopBug, in ctx: CGContext) {
        let rx = CGFloat(4.6 + bug.silk * 1.2)
        let ry = rx * 0.80
        let rect = CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2)
        ctx.setFillColor(CGColor(srgbRed: 0.93, green: 0.94, blue: 0.96, alpha: CGFloat(bug.silk * bug.silk * 0.9)))
        ctx.fillEllipse(in: rect)

        ctx.addEllipse(in: rect)
        ctx.clip()
        ctx.beginPath()
        let bands = 2 + Int(bug.silk * 3.0)
        for i in 0..<bands {
            let across = (Double(i) / Double(bands) + bug.roll).truncatingRemainder(dividingBy: 1.0)
            let y = ry * CGFloat(across * 2.0 - 1.0)
            ctx.move(to: CGPoint(x: -rx, y: y - ry * 0.35))
            ctx.addQuadCurve(to: CGPoint(x: rx, y: y + ry * 0.35), control: CGPoint(x: 0, y: y + ry * 0.30))
        }
        ctx.setStrokeColor(CGColor(srgbRed: 0.64, green: 0.67, blue: 0.73, alpha: 0.85))
        ctx.setLineWidth(0.6)
        ctx.strokePath()
    }

    static func drawVenom(agent: SpiderAgent, in ctx: CGContext) {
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

        for splat in agent.venomSplatters {
            let alpha = Math2D.clamp(splat.life / splat.maxLife, min: 0, max: 1)
            let r = CGFloat(splat.radius)
            ctx.setFillColor(CGColor(srgbRed: 0.16, green: 0.92, blue: 0.48, alpha: CGFloat(0.28 * alpha)))
            ctx.fillEllipse(in: CGRect(x: splat.position.x - r * 1.5, y: splat.position.y - r * 1.5, width: r * 3.0, height: r * 3.0))
            ctx.setFillColor(CGColor(srgbRed: 0.42, green: 1.0, blue: 0.64, alpha: CGFloat(0.75 * alpha)))
            ctx.fillEllipse(in: CGRect(x: splat.position.x - r, y: splat.position.y - r, width: r * 2.0, height: r * 2.0))
        }
    }

    @MainActor static func drawFireflyLure(at pt: Vec2, time: Double, in ctx: CGContext) {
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

    static func drawInkRipples(agent: SpiderAgent, in ctx: CGContext, isDarkMode: Bool) {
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
}
