import AppKit
import AVFoundation
import SpiderCore

/// A short upright video of one of the user's own spiders. Only she is in it, never anything from the desktop.
@MainActor
struct ShowOffScene {
    static let size = CGSize(width: 1080, height: 1920)
    static let seconds = 8.0
    static let fps = 30

    let name: String
    private(set) var time = 0.0
    private var simulation: WorldSimulation
    private let species: SpiderSpecies
    /// The part of the web in view, in simulation points.
    private static let view = 268.0
    private var left = 400 - Self.view

    init(slot: SpiderSlot, name: String, settings: SpiderSettings) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = trimmed.isEmpty ? Self.name(of: slot, in: settings) : trimmed
        var own = SpiderSettings(activeRoster: [slot], sizeScale: 1.5, webOpacity: 1, windowEdgeWebbing: false, ambientBugsEnabled: false)
        own.customSpiders = settings.customSpiders
        own.lowResMode = settings.lowResMode
        own.silkTint = settings.silkTint
        simulation = WorldSimulation(bounds: Rect2(x: 0, y: 0, width: 400, height: 400), settings: own, prebuildWebFraction: 1)
        simulation.updateCursor(to: Vec2(x: 60, y: 60), dt: 1)
        simulation.makeEntrance()
        species = simulation.settings.species
    }

    static func name(of slot: SpiderSlot, in settings: SpiderSettings) -> String {
        slot.resolvedCustom(in: settings.customSpiders)?.name ?? slot.resolvedSpecies(in: settings.customSpiders).classicVariantName
    }

    mutating func advance() {
        let dt = 1.0 / Double(Self.fps)
        simulation.advance(dt: dt)
        for moment in [3.0, 5.4] where time < moment && time + dt >= moment {
            simulation.triggerPlayfulReaction()
        }
        time += dt
        // Follows her when she wanders off to the side.
        let x = simulation.spider.position.x, margin = 46.0
        let wanted = min(max(left, x + margin - Self.view), x - margin)
        left += (min(max(wanted, 0), 400 - Self.view) - left) * 0.12
    }

    func draw(in ctx: CGContext, size: CGSize) {
        let isDark = Self.isDark(species), scale = size.width / 1080
        ctx.saveGState()
        ctx.setFillColor(Self.background(species))
        ctx.fill(CGRect(origin: .zero, size: size))

        ctx.saveGState()
        let zoom = size.width / Self.view
        ctx.translateBy(x: -left * zoom, y: size.height - 400 * zoom)
        ctx.scaleBy(x: zoom, y: zoom)
        SpiderRenderer.renderWeb(simulation: simulation, in: ctx, isDarkMode: isDark)
        SpiderRenderer.renderLive(simulation: simulation, in: ctx, isDarkMode: isDark)
        ctx.restoreGState()

        // Pixel Mode switches smoothing off.
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        // Above the captions and buttons that TikTok and Instagram lay over the bottom.
        let ink = CGColor(gray: isDark ? 1 : 0.08, alpha: 1)
        Self.line("this is \(name).", at: 625, size: 128, weight: .bold, color: ink, appear: time - 0.7, scale: scale, width: size.width, in: ctx)
        Self.line("she lives on my mac.", at: 500, size: 84, weight: .semibold, color: ink, appear: time - 2.2, scale: scale, width: size.width, in: ctx)
        Self.line("SpiderMac", at: 385, size: 46, weight: .semibold, color: ink.copy(alpha: 0.72)!, appear: time - 4.2, scale: scale, width: size.width, in: ctx)
        ctx.restoreGState()
    }

    private static func line(_ text: String, at y: CGFloat, size: CGFloat, weight: NSFont.Weight, color: CGColor, appear: Double, scale: CGFloat, width: CGFloat, in ctx: CGContext) {
        guard appear > 0 else { return }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size * scale, weight: weight, width: .condensed),
            .init(kCTForegroundColorAttributeName as String): color
        ]))
        let natural = CTLineGetTypographicBounds(line, nil, nil, nil), fit = min(1, width * 0.86 / natural)
        let arrived = 1 - pow(1 - min(1, appear / 0.35), 3)
        ctx.saveGState()
        ctx.setAlpha(arrived)
        ctx.translateBy(x: (width - natural * fit) / 2, y: (y - 40 * (1 - arrived)) * scale)
        ctx.scaleBy(x: fit, y: fit)
        ctx.textPosition = .zero
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private static func isDark(_ species: SpiderSpecies) -> Bool {
        species == .orbWeaver || species == .jumpingSpider || species == .radioactiveOrigin
    }

    private static func background(_ species: SpiderSpecies) -> CGColor {
        let hex: UInt32 = switch species {
        case .orbWeaver: 0xCF3A2C
        case .jumpingSpider: 0x2C5FD6
        case .tarantula: 0x8FBF63
        case .radioactiveOrigin: 0x1B1D2A
        case .suitSpider: 0xEFE9DC
        case .mossback: 0xF2B93B
        }
        return CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

enum ShowOffClip {
    enum Failure: Error { case couldNotWrite }

    /// Draws the scene from the start into an H.264 file. Gives the app room to breathe between frames.
    @MainActor
    static func write(_ start: ShowOffScene, to url: URL, seconds: Double = ShowOffScene.seconds, progress: (Double) -> Void = { _ in }) async throws {
        try? FileManager.default.removeItem(at: url)
        let size = ShowOffScene.size
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000]
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height)
        ])
        input.expectsMediaDataInRealTime = false
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? Failure.couldNotWrite }
        writer.startSession(atSourceTime: .zero)

        var scene = start
        let frames = Int(seconds * Double(ShowOffScene.fps))
        do {
            for frame in 0..<frames {
                while !input.isReadyForMoreMediaData {
                    guard writer.status == .writing else { throw writer.error ?? Failure.couldNotWrite }
                    try await Task.sleep(for: .milliseconds(4))
                }
                try Task.checkCancellation()
                try autoreleasepool {
                    guard let pool = adaptor.pixelBufferPool else { throw Failure.couldNotWrite }
                    var made: CVPixelBuffer?
                    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
                    guard let buffer = made else { throw Failure.couldNotWrite }
                    CVPixelBufferLockBaseAddress(buffer, [])
                    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
                    guard let ctx = CGContext(
                        data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                        bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                    ) else { throw Failure.couldNotWrite }
                    scene.advance()
                    scene.draw(in: ctx, size: size)
                    guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(ShowOffScene.fps))) else {
                        throw writer.error ?? Failure.couldNotWrite
                    }
                }
                progress(Double(frame + 1) / Double(frames))
                await Task.yield()
            }
        } catch {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? Failure.couldNotWrite }
    }
}
