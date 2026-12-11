import AppKit
import SwiftUI
import UniformTypeIdentifiers
import SpiderCore

/// Lazily creates and manages the dedicated macOS Spider Studio designer window.
/// Releases view hierarchy on close so background RAM footprint stays zero when unused.
@MainActor
final class SpiderStudioWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private weak var viewModel: SpiderAppViewModel?

    var isVisible: Bool {
        window?.isVisible == true
    }

    init(viewModel: SpiderAppViewModel) {
        self.viewModel = viewModel
    }

    func show() {
        guard let viewModel else { return }
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }

        let studioView = SpiderStudioView(viewModel: viewModel)
        let hosting = NSHostingController(rootView: studioView)
        let win = NSWindow(contentViewController: hosting)
        win.title = "Spider Studio"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.titlebarAppearsTransparent = false
        win.setContentSize(NSSize(width: 640, height: 470))
        win.center()
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.makeKeyAndOrderFront(nil)
        NSApp.activate()
        self.window = win
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window = nil
        NSApp.deactivate()
    }
}

// MARK: - Live CoreGraphics Preview View (pixel-identical to desktop rendering!)

private struct LiveSpiderPreviewCanvas: NSViewRepresentable {
    let preset: CustomSpiderPreset
    let darkBackdrop: Bool

    func makeNSView(context: Context) -> LivePreviewNSView {
        let view = LivePreviewNSView()
        view.preset = preset
        view.darkBackdrop = darkBackdrop
        return view
    }

    func updateNSView(_ nsView: LivePreviewNSView, context: Context) {
        nsView.preset = preset
        nsView.darkBackdrop = darkBackdrop
        nsView.needsDisplay = true
    }
}

private final class LivePreviewNSView: NSView {
    var preset: CustomSpiderPreset = .starterTemplate()
    var darkBackdrop: Bool = true
    private var timer: Timer?
    private var phase: Double = 0
    private var windowObservers: [NSObjectProtocol] = []

    override var isOpaque: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for tok in windowObservers { NotificationCenter.default.removeObserver(tok) }
        windowObservers.removeAll()

        if let win = window {
            startTimer()
            let nc = NotificationCenter.default
            windowObservers.append(nc.addObserver(forName: NSWindow.willMiniaturizeNotification, object: win, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stopTimer() }
            })
            windowObservers.append(nc.addObserver(forName: NSWindow.didDeminiaturizeNotification, object: win, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.startTimer() }
            })
        } else {
            stopTimer()
        }
    }

    private func startTimer() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 24.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.phase += 1.0 / 24.0
                self.needsDisplay = true
            }
        }
        t.tolerance = 0.01
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let bg = darkBackdrop
            ? CGColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 1.0)
            : CGColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 1.0)
        ctx.setFillColor(bg)
        ctx.fill(bounds)

        SpiderRenderer.renderCustomPreview(
            preset: preset,
            in: ctx,
            size: bounds.size,
            phase: phase,
            isDarkMode: darkBackdrop
        )
    }
}

// MARK: - Spider Studio SwiftUI View

private enum AppearanceTab: String, CaseIterable, Identifiable {
    case procedural = "Procedural"
    case sprite = "PNG Sprite"
    var id: String { rawValue }
}

private struct SpiderStudioView: View {
    @ObservedObject var viewModel: SpiderAppViewModel
    @State private var selectedId: UUID?
    @State private var draft: CustomSpiderPreset = .starterTemplate()
    @State private var darkPreview: Bool = true
    @State private var appearanceTab: AppearanceTab = .procedural
    @State private var statusBanner: String? = nil
    @State private var nameCommitPending = false
    @State private var colorCommitScheduled = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            editorPane
        }
        .frame(width: 640, height: 470)
        .onAppear {
            if let first = viewModel.settings.customSpiders.first {
                selectPreset(first)
            } else {
                // Keep an unsaved draft until the user edits or clicks Spawn so opening Studio never pollutes saved presets!
                selectedId = nil
                draft = .starterTemplate()
                appearanceTab = .procedural
            }
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Custom Spiders")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    createNewSpider()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("Create new custom spider")
                .accessibilityLabel("Create new custom spider")
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)

            ScrollView {
                VStack(spacing: 3) {
                    ForEach(viewModel.settings.customSpiders) { preset in
                        let isSelected = preset.id == selectedId
                        Button {
                            selectPreset(preset)
                        } label: {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color(red: preset.accentColor.r, green: preset.accentColor.g, blue: preset.accentColor.b))
                                    .overlay(Circle().stroke(Color(red: preset.bodyColor.r, green: preset.bodyColor.g, blue: preset.bodyColor.b), lineWidth: 2.5))
                                    .frame(width: 12, height: 12)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(preset.name)
                                        .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                        .lineLimit(1)
                                    Text(preset.behaviorSpecies.displayName)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
            }

            Divider()

            HStack(spacing: 6) {
                Button("Import JSON") {
                    importFromFile()
                }
                .controlSize(.small)

                Button("Paste") {
                    importFromClipboard()
                }
                .controlSize(.small)
                .help("Import spider preset JSON from clipboard")
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
        .frame(width: 180)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
    }

    // MARK: - Editor

    private var editorPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Live Preview Stage
            ZStack(alignment: .topTrailing) {
                LiveSpiderPreviewCanvas(preset: draft, darkBackdrop: darkPreview)
                    .frame(height: 156)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                    )

                Button {
                    darkPreview.toggle()
                } label: {
                    Image(systemName: darkPreview ? "sun.max" : "moon")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 24, height: 24)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .padding(8)
                .help("Toggle Light / Dark preview backdrop")
                .accessibilityLabel("Toggle Light / Dark preview backdrop")
            }

            // Name + Behavior Preset
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Name")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("Spider name", text: Binding(
                        get: { draft.name },
                        set: { val in
                            guard draft.name != val else { return }
                            draft.name = val
                            nameCommitPending = true
                        }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .focused($nameFocused)
                    .onSubmit {
                        if nameCommitPending {
                            commitDraft()
                            nameCommitPending = false
                        }
                    }
                    .onChange(of: nameFocused) { _, focused in
                        if !focused && nameCommitPending {
                            commitDraft()
                            nameCommitPending = false
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Behavior & Ability")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Picker("", selection: Binding(
                        get: { draft.behaviorSpecies },
                        set: { sp in
                            draft.behaviorSpecies = sp
                            commitDraft()
                        }
                    )) {
                        ForEach(SpiderSpecies.allCases) { sp in
                            Text(sp.displayName).tag(sp)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }
                .frame(width: 175)
            }

            // Procedural vs PNG Sprite mode
            Picker("", selection: $appearanceTab) {
                ForEach(AppearanceTab.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)

            if appearanceTab == .procedural {
                proceduralControls
            } else {
                spriteControls
            }

            Spacer(minLength: 0)

            Divider()

            // Footer actions
            HStack(spacing: 8) {
                Button("Copy JSON") {
                    copyJSONToClipboard()
                }
                .controlSize(.small)

                Button("Export…") {
                    exportToFile()
                }
                .controlSize(.small)

                if let statusBanner {
                    Text(statusBanner)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if let sel = selectedId, viewModel.settings.customSpiders.contains(where: { $0.id == sel }) {
                    Button(role: .destructive) {
                        deleteSelected()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .controlSize(.small)
                    .help("Delete custom spider")
                    .accessibilityLabel("Delete custom spider")
                }

                Button("Spawn on Desktop") {
                    commitDraft()
                    viewModel.selectSlot(.custom(draft.id))
                    flashStatus("Spawned \(draft.name)")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(14)
    }

    private var proceduralControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if draft.spritePNGData != nil {
                HStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text("A PNG sprite is overriding body colors.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear Sprite") {
                        draft.spritePNGData = nil
                        commitDraft()
                        flashStatus("Switched to procedural")
                    }
                    .controlSize(.mini)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
            }

            HStack(spacing: 12) {
                colorSwatch("Body", rgb: Binding(get: { draft.bodyColor }, set: { draft.bodyColor = $0 }))
                colorSwatch("Abdomen", rgb: Binding(get: { draft.abdomenColor }, set: { draft.abdomenColor = $0 }))
                colorSwatch("Legs", rgb: Binding(get: { draft.legColor }, set: { draft.legColor = $0 }))
                colorSwatch("Accent", rgb: Binding(get: { draft.accentColor }, set: { draft.accentColor = $0 }))
                colorSwatch("Eyes", rgb: Binding(get: { draft.eyeColor }, set: { draft.eyeColor = $0 }))
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Back Marking")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Picker("", selection: Binding(
                        get: { draft.marking },
                        set: { m in draft.marking = m; commitDraft() }
                    )) {
                        ForEach(CustomMarking.allCases) { m in
                            Text(m.displayName).tag(m)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Leg Style")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Picker("", selection: Binding(
                        get: { draft.legSilhouette },
                        set: { s in draft.legSilhouette = s; commitDraft() }
                    )) {
                        ForEach(CustomLegSilhouette.allCases) { s in
                            Text(s.displayName).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                }
            }
        }
    }

    private var spriteControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button("Choose PNG / Image…") {
                    pickSpriteImage()
                }
                .controlSize(.small)

                if draft.spritePNGData != nil {
                    Button("Clear Image") {
                        draft.spritePNGData = nil
                        commitDraft()
                        flashStatus("Cleared sprite")
                    }
                    .controlSize(.small)
                }

                Spacer()

                Text(draft.spritePNGData == nil ? "No image loaded" : "Sprite loaded (≤160px)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Toggle("Draw animated 8-leg IK underneath sprite", isOn: Binding(
                get: { draft.spriteDrawsProceduralLegs },
                set: { v in draft.spriteDrawsProceduralLegs = v; commitDraft() }
            ))
            .toggleStyle(.switch)
            .controlSize(.small)
            .font(.system(size: 12))

            Text("Transparent PNGs work best (top-down facing up). Images are auto-resized to ≤160px to keep RAM minimal.")
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
        }
    }

    private func colorSwatch(_ label: String, rgb: Binding<SpiderCore.RGBColor>) -> some View {
        VStack(spacing: 3) {
            ColorPicker("", selection: Binding(
                get: { Color(red: rgb.wrappedValue.r, green: rgb.wrappedValue.g, blue: rgb.wrappedValue.b) },
                set: { newColor in
                    if let ns = NSColor(newColor).usingColorSpace(.sRGB) {
                        rgb.wrappedValue = SpiderCore.RGBColor(r: Double(ns.redComponent), g: Double(ns.greenComponent), b: Double(ns.blueComponent))
                        scheduleColorCommit()
                    }
                }
            ), supportsOpacity: false)
            .labelsHidden()
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Actions

    private func selectPreset(_ preset: CustomSpiderPreset) {
        if nameCommitPending {
            commitDraft()
            nameCommitPending = false
        }
        selectedId = preset.id
        draft = preset
        appearanceTab = preset.spritePNGData != nil ? .sprite : .procedural
    }

    private func createNewSpider() {
        var next = CustomSpiderPreset.starterTemplate()
        let count = viewModel.settings.customSpiders.count
        if count > 0 {
            next.name = "Custom Spider \(count + 1)"
        }
        viewModel.saveCustomSpider(next)
        selectPreset(next)
    }

    private func commitDraft() {
        selectedId = draft.id
        viewModel.saveCustomSpider(draft)
    }

    private func scheduleColorCommit() {
        guard !colorCommitScheduled else { return }
        colorCommitScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            colorCommitScheduled = false
            commitDraft()
        }
    }

    private func deleteSelected() {
        guard let id = selectedId else { return }
        viewModel.deleteCustomSpider(id: id)
        if let first = viewModel.settings.customSpiders.first {
            selectPreset(first)
        } else {
            selectedId = nil
            draft = .starterTemplate()
            appearanceTab = .procedural
        }
    }

    private func pickSpriteImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .webP, .tiff]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) {
            if let png = downscaledPNGData(from: img, maxDimension: 160) {
                draft.spritePNGData = png
                commitDraft()
                flashStatus("Loaded sprite")
            }
        }
    }

    private func downscaledPNGData(from image: NSImage, maxDimension: CGFloat) -> Data? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let origW = CGFloat(cg.width)
        let origH = CGFloat(cg.height)
        guard origW > 0, origH > 0 else { return nil }
        let scale = min(1.0, maxDimension / max(origW, origH))
        let w = max(16, Int(round(origW * scale)))
        let h = max(16, Int(round(origH * scale)))

        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                data: nil, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let scaled = ctx.makeImage() else { return nil }
        let rep = NSBitmapImageRep(cgImage: scaled)
        return rep.representation(using: .png, properties: [:])
    }

    private func sanitizedImportedPreset(_ preset: CustomSpiderPreset) -> CustomSpiderPreset {
        var clean = preset
        if let data = clean.spritePNGData {
            if let img = NSImage(data: data) {
                clean.spritePNGData = downscaledPNGData(from: img, maxDimension: 160)
            } else {
                clean.spritePNGData = nil
            }
        }
        return clean
    }

    private func copyJSONToClipboard() {
        if let json = try? draft.exportJSON() {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(json, forType: .string)
            flashStatus("Copied JSON!")
        }
    }

    private func exportToFile() {
        guard let json = try? draft.exportJSON() else {
            flashStatus("Export failed")
            return
        }
        let safeBase = draft.name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: " ", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(safeBase.isEmpty ? "spider" : safeBase).json"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try json.write(to: url, atomically: true, encoding: .utf8)
                flashStatus("Exported JSON")
            } catch {
                flashStatus("Save failed")
            }
        }
    }

    private func importFromClipboard() {
        guard let str = NSPasteboard.general.string(forType: .string),
              let imported = try? CustomSpiderPreset.importJSON(str) else {
            flashStatus("Invalid JSON in clipboard")
            return
        }
        let clean = sanitizedImportedPreset(imported)
        viewModel.saveCustomSpider(clean)
        selectPreset(clean)
        flashStatus("Imported \(clean.name)")
    }

    private func importFromFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if fileSize > 2 * 1024 * 1024 {
                flashStatus("JSON file too large (max 2 MB)")
                return
            }
            if let str = try? String(contentsOf: url, encoding: .utf8),
               let imported = try? CustomSpiderPreset.importJSON(str) {
                let clean = sanitizedImportedPreset(imported)
                viewModel.saveCustomSpider(clean)
                selectPreset(clean)
                flashStatus("Imported \(clean.name)")
            } else {
                flashStatus("Invalid JSON file")
            }
        }
    }

    private func flashStatus(_ text: String) {
        statusBanner = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            if statusBanner == text {
                statusBanner = nil
            }
        }
    }
}
