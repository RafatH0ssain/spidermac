import AppKit
import SpiderCore
import SwiftUI
import UniformTypeIdentifiers

/// The "Show Someone" window: a live preview of the clip, her name, and what to do with it.
@MainActor
final class ShowOffWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    var isVisible: Bool { window?.isVisible == true }

    /// - Parameter spiders: whoever is on the web right now.
    func show(_ spiders: [SpiderSlot], settings: SpiderSettings) {
        guard !spiders.isEmpty else { return }
        if let window {
            // Keeps a name being typed or a video being made.
            bringToFront(window)
            return
        }
        let hosting = NSHostingController(rootView: ShowOffView(spiders: spiders, settings: settings))
        hosting.sizingOptions = [.preferredContentSize]
        let win = EscapableWindow(contentViewController: hosting)
        win.title = "Show Someone"
        win.styleMask = [.titled, .closable]
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        window = win
        bringToFront(win)
    }

    private func bringToFront(_ window: NSWindow) {
        // Plain activate() is turned down after a click on the menu bar icon, and the name would go to another app.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        let closing = window
        window?.contentViewController = nil
        window = nil
        MacOSSystemBridge.giveFocusBack(closing: closing)
    }
}

struct ShowOffView: View {
    let spiders: [SpiderSlot]
    let settings: SpiderSettings
    @State private var chosen = 0
    @State private var name = ""
    @State private var progress: Double?
    @State private var problem: String?
    @State private var work: Task<Void, Never>?
    @FocusState private var isNaming: Bool

    private var ownName: String { ShowOffScene.name(of: spiders[chosen], in: settings) }
    private var shownName: String {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? ownName : typed
    }
    /// Safe in any file name.
    private var fileName: String {
        let plain = shownName.filter { $0.isLetter || $0.isNumber || $0 == " " }.trimmingCharacters(in: .whitespaces)
        return "\(plain.isEmpty ? "Spider" : plain) on my Mac.mp4"
    }

    var body: some View {
        VStack(spacing: 12) {
            ShowOffPreview(slot: spiders[chosen], name: name, settings: settings)
                .frame(width: 216, height: 384)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityElement()
                .accessibilityLabel("A video of \(shownName) on her web")

            if spiders.count > 1 {
                HStack(spacing: 4) {
                    ForEach(spiders.indices, id: \.self) { index in
                        let custom = spiders[index].resolvedCustom(in: settings.customSpiders)
                        Button {
                            chosen = index
                            name = ""
                        } label: {
                            SpiderMiniIcon(species: spiders[index].resolvedSpecies(in: settings.customSpiders), custom: custom, lowRes: settings.lowResMode)
                                .equatable()
                                .frame(width: 34, height: 34)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.accentColor.opacity(index == chosen ? 0.28 : 0))
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(ShowOffScene.name(of: spiders[index], in: settings))
                        .accessibilityAddTraits(index == chosen ? .isSelected : [])
                    }
                }
            }

            TextField("Her name", text: $name, prompt: Text(ownName))
                .textFieldStyle(.roundedBorder)
                .focused($isNaming)
                .onAppear {
                    // Opened from the icon's right-click menu, the window gets the keyboard a moment later.
                    DispatchQueue.main.async { isNaming = true }
                }
                .onChange(of: name) { _, new in
                    if new.count > 24 { name = String(new.prefix(24)) }
                }

            if let progress {
                ProgressView(value: progress)
                    .frame(height: 28)
            } else {
                HStack(spacing: 8) {
                    Button("Save Video…") { save() }
                        .keyboardShortcut(.defaultAction)
                    Button("Share…") { share() }
                }
                .frame(height: 28)
            }

            Text(problem ?? "Eight seconds, only her and her web. Nothing from your screen.")
                .font(.system(size: 10.5))
                .foregroundStyle(problem == nil ? Color.secondary : Color.red)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(progress != nil)
        .padding(16)
        .frame(width: 260)
        .onDisappear { work?.cancel() }
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = fileName
        guard let window = NSApp.keyWindow else { return }
        // A sheet hands the keyboard back to its window. A panel of its own leaves nobody with it.
        panel.beginSheetModal(for: window) { answer in
            guard answer == .OK, let target = panel.url else { return }
            render { made in
                // Made elsewhere first, so a clip that fails cannot damage a file that was already there.
                try Data(contentsOf: made).write(to: target, options: .atomic)
                NSWorkspace.shared.activateFileViewerSelecting([target])
            }
        }
    }

    private func share() {
        let window = NSApp.keyWindow
        render { made in
            guard let view = window?.contentView else { return }
            let edge = NSRect(x: view.bounds.midX - 20, y: view.isFlipped ? view.bounds.maxY - 60 : 40, width: 40, height: 20)
            NSSharingServicePicker(items: [made]).show(relativeTo: edge, of: view, preferredEdge: .maxY)
        }
    }

    /// Clears out earlier clips, except recent ones: a share may still be reading its file after the window has closed.
    private static func freshFolder() -> URL {
        let files = FileManager.default, folder = files.temporaryDirectory.appendingPathComponent("Show Someone", isDirectory: true)
        for old in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            let made = (try? old.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if made.map({ $0.timeIntervalSinceNow < -3600 }) ?? true { try? files.removeItem(at: old) }
        }
        let own = folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? files.createDirectory(at: own, withIntermediateDirectories: true)
        return own
    }

    private func render(then finish: @escaping @MainActor (URL) throws -> Void) {
        let scene = ShowOffScene(slot: spiders[chosen], name: name, settings: settings)
        let url = Self.freshFolder().appendingPathComponent(fileName)
        problem = nil
        progress = 0
        work = Task {
            do {
                try await ShowOffClip.write(scene, to: url) { progress = $0 }
                progress = nil
                try finish(url)
            } catch is CancellationError {
                progress = nil
            } catch {
                progress = nil
                problem = "That didn’t work. Is there room on the disk?"
            }
        }
    }
}

private struct ShowOffPreview: NSViewRepresentable {
    let slot: SpiderSlot
    let name: String
    let settings: SpiderSettings

    func makeNSView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.restart = { ShowOffScene(slot: slot, name: name, settings: settings) }
        return view
    }

    func updateNSView(_ view: PreviewView, context: Context) {
        guard view.slot != slot || view.name != name else { return }
        view.slot = slot
        view.name = name
        view.restart = { ShowOffScene(slot: slot, name: name, settings: settings) }
    }

    final class PreviewView: NSView {
        var slot: SpiderSlot?
        var name: String?
        var restart: (() -> ShowOffScene)? {
            didSet {
                scene = restart?()
                if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    // A still from after all the words have arrived.
                    for _ in 0..<150 { scene?.advance() }
                    needsDisplay = true
                }
            }
        }
        private var scene: ShowOffScene?
        private var timer: Timer?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            timer?.invalidate()
            timer = nil
            guard window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            let timer = Timer(timeInterval: 1 / Double(ShowOffScene.fps), repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            timer.tolerance = 0.006
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }

        private func tick() {
            guard window?.occlusionState.contains(.visible) == true else { return }
            if scene.map({ $0.time >= ShowOffScene.seconds + 1 }) ?? true { scene = restart?() }
            scene?.advance()
            needsDisplay = true
        }

        override func draw(_ dirtyRect: NSRect) {
            guard let ctx = NSGraphicsContext.current?.cgContext else { return }
            scene?.draw(in: ctx, size: bounds.size)
        }
    }
}
