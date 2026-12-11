#!/usr/bin/env swift
import AppKit

/// Generates a clean native macOS app icon (.iconset) for SpiderMac.app with zero binary repo bloat.
let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: make-icon.swift <output-iconset-dir>\n", stderr)
    exit(1)
}
let outDir = URL(fileURLWithPath: args[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (px, filename) in sizes {
    let s = CGFloat(px)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { continue }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { continue }

    // macOS squircle backdrop (deep obsidian-cobalt gradient)
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerR = rect.width * 0.225
    let bgPath = CGPath(roundedRect: rect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
    ctx.addPath(bgPath)
    ctx.clip()

    let cs = CGColorSpaceCreateDeviceRGB()
    let grad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 0.14, green: 0.16, blue: 0.22, alpha: 1.0),
            CGColor(srgbRed: 0.06, green: 0.07, blue: 0.10, alpha: 1.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(grad, start: CGPoint(x: s * 0.5, y: s), end: CGPoint(x: s * 0.5, y: 0), options: [])

    // Subtle corner cobweb arcs in top-right
    ctx.setStrokeColor(CGColor(srgbRed: 0.85, green: 0.90, blue: 0.98, alpha: 0.22))
    ctx.setLineWidth(max(1.0, s * 0.008))
    let webOrigin = CGPoint(x: rect.maxX, y: rect.maxY)
    for i in 0..<5 {
        let ang = CGFloat.pi + CGFloat(i) * (CGFloat.pi * 0.5 / 4.0)
        ctx.beginPath()
        ctx.move(to: webOrigin)
        ctx.addLine(to: CGPoint(x: webOrigin.x + cos(ang) * rect.width * 0.85, y: webOrigin.y + sin(ang) * rect.height * 0.85))
        ctx.strokePath()
    }
    for rFrac in [0.25, 0.48, 0.72] as [CGFloat] {
        ctx.beginPath()
        ctx.addArc(center: webOrigin, radius: rect.width * rFrac, startAngle: .pi, endAngle: 1.5 * .pi, clockwise: false)
        ctx.strokePath()
    }

    // Sleek central spider silhouette (crisp white/silver with scarlet accent)
    let cx = s * 0.5, cy = s * 0.49
    ctx.setStrokeColor(CGColor(srgbRed: 0.94, green: 0.95, blue: 0.98, alpha: 0.96))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(max(1.2, s * 0.032))

    let legPairs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (0.05, 0.17, 0.23, 0.26),
        (0.01, 0.06, 0.27, 0.09),
        (-0.04, -0.06, 0.26, -0.10),
        (-0.09, -0.18, 0.21, -0.27)
    ]
    for side in [-1.0, 1.0] as [CGFloat] {
        for (hy, ky, fx, fy) in legPairs {
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx + side * s * 0.05, y: cy + hy * s))
            ctx.addLine(to: CGPoint(x: cx + side * fx * 0.62 * s, y: cy + ky * s))
            ctx.addLine(to: CGPoint(x: cx + side * fx * s, y: cy + fy * s))
            ctx.strokePath()
        }
    }

    ctx.setFillColor(CGColor(srgbRed: 0.94, green: 0.95, blue: 0.98, alpha: 0.98))
    ctx.fillEllipse(in: CGRect(x: cx - s * 0.10, y: cy - s * 0.20, width: s * 0.20, height: s * 0.23))
    ctx.fillEllipse(in: CGRect(x: cx - s * 0.075, y: cy + s * 0.01, width: s * 0.15, height: s * 0.14))

    // Crimson hourglass accent on abdomen
    ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.14, blue: 0.20, alpha: 1.0))
    ctx.beginPath()
    ctx.move(to: CGPoint(x: cx, y: cy - s * 0.03))
    ctx.addLine(to: CGPoint(x: cx + s * 0.045, y: cy - s * 0.085))
    ctx.addLine(to: CGPoint(x: cx, y: cy - s * 0.14))
    ctx.addLine(to: CGPoint(x: cx - s * 0.045, y: cy - s * 0.085))
    ctx.closePath()
    ctx.fillPath()

    NSGraphicsContext.restoreGraphicsState()

    if let data = rep.representation(using: .png, properties: [:]) {
        try data.write(to: outDir.appendingPathComponent(filename))
    }
}
