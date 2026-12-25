import AppKit
import SwiftUI

/// A small note beside a spider. It never takes the keyboard from the app in use.
@MainActor
final class SpiderNote {
    struct Choice {
        let title: String
        var isMain = false
        let action: () -> Void
    }

    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    /// The first click on a note counts, although another app is in front.
    private final class Host<Content: View>: NSHostingView<Content> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    private var panel: NSPanel?
    private var expiry: Timer?

    var isVisible: Bool { panel != nil }
    var middle: NSPoint { panel.map { NSPoint(x: $0.frame.midX, y: $0.frame.midY) } ?? .init(x: CGFloat.infinity, y: 0) }

    /// - Parameters:
    ///   - spot: where the spider is, in screen coordinates.
    ///   - area: the part of her display the note may cover.
    ///   - seconds: closes the note by itself after this long.
    func show(_ text: String, _ choices: [Choice] = [], beside spot: NSPoint, clearOf distance: CGFloat, in area: NSRect, for seconds: Double? = nil) {
        close()
        let host = Host(rootView: NoteView(text: text, choices: choices.map { choice in
            Choice(title: choice.title, isMain: choice.isMain) { [weak self] in
                self?.close()
                choice.action()
            }
        }))
        let size = host.fittingSize
        let panel = Panel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.contentView = host
        panel.setFrameOrigin(Self.origin(for: size, beside: spot, clearOf: distance, in: area))
        panel.orderFrontRegardless()
        self.panel = panel
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        if let seconds {
            let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }
            RunLoop.main.add(timer, forMode: .common)
            expiry = timer
        }
    }

    func close() {
        expiry?.invalidate()
        expiry = nil
        panel?.orderOut(nil)
        panel = nil
    }

    /// Level with the spider, on the side with more room, and never off the display.
    static func origin(for size: NSSize, beside spot: NSPoint, clearOf distance: CGFloat, in area: NSRect) -> NSPoint {
        let isRoomOnLeft = spot.x - area.minX > area.maxX - spot.x
        let x = isRoomOnLeft ? spot.x - distance - size.width : spot.x + distance
        return NSPoint(
            x: min(max(x, area.minX + 8), area.maxX - size.width - 8),
            y: min(max(spot.y - size.height / 2, area.minY + 8), area.maxY - size.height - 8)
        )
    }
}

private struct NoteView: View {
    let text: String
    let choices: [SpiderNote.Choice]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text)
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
            if !choices.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                        Button(action: choice.action) {
                            Text(choice.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(choice.isMain ? Color.white : Color.primary)
                                .padding(.horizontal, 11)
                                .frame(height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(choice.isMain ? Color.accentColor : Color.primary.opacity(0.1))
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(13)
        .frame(width: 236, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.primary.opacity(0.12), lineWidth: 0.7)
        )
    }
}
