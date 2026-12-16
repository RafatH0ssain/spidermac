#!/usr/bin/env swift
import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Draws the L3 Apple Minimal Drop app icon so there is no binary in the repo.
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

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
for (px, filename) in sizes {
    let s = CGFloat(px)
    guard let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fputs("Failed to create CGContext for \(filename)\n", stderr)
        exit(1)
    }

    // Matte-graphite Apple-native squircle
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerR = rect.width * 0.225
    let bgPath = CGPath(roundedRect: rect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
    if px >= 64 {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.035, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.34))
        ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.13, blue: 0.16, alpha: 1.0))
        ctx.addPath(bgPath)
        ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let grad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(srgbRed: 0.21, green: 0.23, blue: 0.27, alpha: 1.0),
            CGColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 1.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(grad, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])

    // Single crisp vertical silk thread descending from top edge
    let cx = rect.midX
    let cy = rect.midY
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.56))
    ctx.setLineWidth(max(0.5, rect.width * 0.011))
    ctx.beginPath()
    ctx.move(to: CGPoint(x: cx, y: rect.maxY))
    ctx.addLine(to: CGPoint(x: cx, y: cy - rect.height * 0.04))
    ctx.strokePath()

    // Crisp white descending spider silhouette
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy - rect.height * 0.05)
    ctx.rotate(by: .pi)
    let u = rect.width / 96.0
    let legPairs: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (3.5, 4.0, 14.0, 17.5, 22.0, 26.5),
        (4.0, 1.5, 19.5, 8.5, 29.0, 11.5),
        (4.0, -2.0, 20.0, -7.5, 29.5, -12.5),
        (3.2, -5.0, 15.5, -18.5, 22.5, -29.0)
    ]
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(CGColor(srgbRed: 0.95, green: 0.96, blue: 0.98, alpha: 1.0))
    for side in [-1.0 as CGFloat, 1.0 as CGFloat] {
        for (hx, hy, kx, ky, fx, fy) in legPairs {
            ctx.setLineWidth(max(0.5, 3.2 * u))
            ctx.beginPath()
            ctx.move(to: CGPoint(x: side * hx * u, y: hy * u))
            ctx.addLine(to: CGPoint(x: side * kx * u, y: ky * u))
            ctx.strokePath()
            ctx.setLineWidth(max(0.4, 2.1 * u))
            ctx.beginPath()
            ctx.move(to: CGPoint(x: side * kx * u, y: ky * u))
            ctx.addLine(to: CGPoint(x: side * fx * u, y: fy * u))
            ctx.strokePath()
        }
    }
    ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.97, blue: 0.99, alpha: 0.99))
    ctx.fillEllipse(in: CGRect(x: -10.5 * u, y: -23.5 * u, width: 21.0 * u, height: 24.0 * u))
    ctx.fillEllipse(in: CGRect(x: -6.8 * u, y: -1.5 * u, width: 13.6 * u, height: 13.2 * u))
    ctx.restoreGState()

    // Subtle glass rim highlight
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.20))
    ctx.setLineWidth(max(1.0, rect.width * 0.010))
    ctx.addPath(bgPath)
    ctx.strokePath()
    ctx.restoreGState()

    guard let cgImage = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(filename) as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fputs("Failed to create image destination for \(filename)\n", stderr)
        exit(1)
    }
    CGImageDestinationAddImage(dest, cgImage, nil)
    guard CGImageDestinationFinalize(dest) else {
        fputs("Failed to write \(filename)\n", stderr)
        exit(1)
    }
}
