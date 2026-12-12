import AppKit
import SwiftUI
import UniformTypeIdentifiers
import SpiderCore

/// Lazily creates and manages the dedicated macOS Spider Studio designer window.
/// Releases the view hierarchy on close so the window uses no background memory when unused.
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

// MARK: - Live CoreGraphics Preview View (pixel-identical to desktop rendering)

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
    private var previewAgent: SpiderAgent?
    private var agentSpecies: SpiderSpecies?
    private var agentSize: CGSize = .zero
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
                self.advanceAgent(dt: 1.0 / 24.0)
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

        resetAgentIfNeeded()
        guard var previewAgent else { return }

        SpiderRenderer.renderCustomPreview(
            preset: preset,
            agent: &previewAgent,
            in: ctx,
            size: bounds.size,
            phase: phase,
            isDarkMode: darkBackdrop
        )
        self.previewAgent = previewAgent
    }

    private func resetAgentIfNeeded() {
        let hub = Vec2(x: Double(bounds.width * 0.5), y: Double(bounds.height * 0.56))
        if previewAgent == nil || agentSpecies != preset.behaviorSpecies || agentSize != bounds.size {
            var agent = SpiderAgent(position: hub, heading: .pi * 0.5, agentIndex: 0)
            agent.ik.reset(bodyPosition: hub, heading: .pi * 0.5, species: preset.behaviorSpecies, sizeScale: 2.6)
            previewAgent = agent
            agentSpecies = preset.behaviorSpecies
            agentSize = bounds.size
        }
    }

    private func advanceAgent(dt: Double) {
        resetAgentIfNeeded()
        guard var agent = previewAgent else { return }
        let hub = Vec2(x: Double(bounds.width * 0.5), y: Double(bounds.height * 0.56))
        let loop = phase.truncatingRemainder(dividingBy: 9.0)
        let reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let walking = loop < 3.5 && !reducedMotion
        // One full lap of an ellipse that passes through the hub, so walking starts and ends there (no teleport).
        let omega = 2.0 * .pi / 3.5
        let angle = loop * omega
        let position = walking ? hub + Vec2(x: 18.0 * sin(angle), y: 8.0 * (cos(angle) - 1.0)) : hub
        let velocity = walking ? Vec2(x: 18.0 * omega * cos(angle), y: -8.0 * omega * sin(angle)) : .zero
        let heading = walking ? .pi * 0.5 + 0.35 * sin(angle) : .pi * 0.5
        let posture: LimbPosture = loop >= 6.0 && loop < 8.0 ? .grooming : .normal
        agent.position = position
        agent.heading = heading
        agent.abdomenAngle = heading
        agent.breathPhase = phase * 2.2
        agent.lookTarget = position + Vec2.fromAngle(heading + sin(phase * 1.1) * 0.35, length: 60)
        agent.ik.update(bodyPosition: position, heading: heading, velocity: velocity,
                        species: preset.behaviorSpecies, sizeScale: 2.6, posture: posture,
                        web: nil, dt: dt)
        previewAgent = agent
    }
}

@MainActor private final class ColorPanelCoordinator: NSObject {
    private var activeBinding: Binding<SpiderCore.RGBColor>?
    private var onChange: (() -> Void)?

    /// Stop routing color-panel changes (preset switched or Studio closed).
    func detach() {
        guard activeBinding != nil else { return }
        activeBinding = nil
        onChange = nil
        NSColorPanel.shared.setTarget(nil)
        NSColorPanel.shared.setAction(nil)
    }

    func show(binding: Binding<SpiderCore.RGBColor>, onChange: @escaping () -> Void) {
        activeBinding = binding
        self.onChange = onChange
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        let rgb = binding.wrappedValue
        panel.color = NSColor(srgbRed: CGFloat(rgb.r), green: CGFloat(rgb.g), blue: CGFloat(rgb.b), alpha: 1)
        panel.setTarget(self)
        panel.setAction(#selector(colorChanged(_:)))
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func colorChanged(_ sender: NSColorPanel) {
        guard let ns = sender.color.usingColorSpace(.sRGB), let activeBinding else { return }
        activeBinding.wrappedValue = SpiderCore.RGBColor(
            r: Double(ns.redComponent), g: Double(ns.greenComponent), b: Double(ns.blueComponent)
        )
        onChange?()
    }
}

private struct ColorSwatchButton: View {
    let label: String
    @Binding var rgb: SpiderCore.RGBColor
    let coordinator: ColorPanelCoordinator
    let onChange: () -> Void
    @State private var hovering = false

    var body: some View {
        Button {
            coordinator.show(binding: $rgb, onChange: onChange)
        } label: {
            VStack(spacing: 3) {
                Circle()
                    .fill(Color(red: rgb.r, green: rgb.g, blue: rgb.b))
                    .frame(width: 26, height: 26)
                    .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                    .overlay(Circle().stroke(Color.accentColor, lineWidth: 2).padding(-3).opacity(hovering ? 1 : 0))
                Text(label)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(rgb.hexString)
        .accessibilityLabel("\(label) color")
        .frame(maxWidth: .infinity)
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
    @State private var colorPanelCoordinator = ColorPanelCoordinator()
    @FocusState private var nameFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            editorPane
        }
        .frame(width: 640, height: 470)
        .onDisappear { colorPanelCoordinator.detach() }
        .onAppear {
            if let first = viewModel.settings.customSpiders.first {
                selectPreset(first)
            } else {
                // Keep an unsaved draft until the user edits or clicks Spawn so opening Studio does not change saved presets.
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
                                SpiderMiniIcon(species: preset.behaviorSpecies, custom: preset)
                                    .equatable()
                                    .frame(width: 22, height: 22)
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
                    .frame(height: 128)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.primary.opacity(0.10), lineWidth: 1)
                    )

                Button {
                    darkPreview.toggle()
                } label: {
                    Image(systemName: darkPreview ? "sun.max" : "moon")
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 28, height: 28)
                        .background(.regularMaterial, in: Circle())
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
                Menu {
                    Button("Copy JSON") { copyJSONToClipboard() }
                    Button("Export to File…") { exportToFile() }
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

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
                    .help("Delete spider")
                    .accessibilityLabel("Delete spider")
                }

                Button("Spawn on Desktop") {
                    commitDraft()
                    viewModel.selectSlot(.custom(draft.id))
                    flashStatus("Spawned \(draft.name)")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .keyboardShortcut(.defaultAction)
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

            VStack(alignment: .leading, spacing: 5) {
                Text("Start from")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 5) {
                    ForEach(SpiderSpecies.allCases) { species in
                        Button {
                            applyStartFrom(species)
                        } label: {
                            VStack(spacing: 2) {
                                SpiderMiniIcon(species: species)
                                    .equatable()
                                    .frame(width: 20, height: 20)
                                Text(String(species.displayName.split(separator: " ").first ?? "Spider"))
                                    .font(.system(size: 10))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .help("Start from \(species.displayName)")
                    }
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
        ColorSwatchButton(label: label, rgb: rgb, coordinator: colorPanelCoordinator, onChange: scheduleColorCommit)
    }

    private func applyStartFrom(_ species: SpiderSpecies) {
        if let source = CustomSpiderPreset.curatedAlternates(for: species).first {
            draft.bodyColor = source.bodyColor
            draft.abdomenColor = source.abdomenColor
            draft.legColor = source.legColor
            draft.accentColor = source.accentColor
            draft.eyeColor = source.eyeColor
            draft.marking = source.marking
            draft.legSilhouette = source.legSilhouette
        }
        draft.behaviorSpecies = species
        commitDraft()
    }

    // MARK: - Actions

    private func selectPreset(_ preset: CustomSpiderPreset) {
        colorPanelCoordinator.detach()
        if nameCommitPending {
            commitDraft()
            nameCommitPending = false
        }
        selectedId = preset.id
        draft = preset
        appearanceTab = preset.spritePNGData != nil ? .sprite : .procedural
    }

    private func createNewSpider() {
        colorPanelCoordinator.detach()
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
        colorPanelCoordinator.detach()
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
        if panel.runModal() == .OK, let url = panel.url {
            // Refuse huge files before decoding them on the main thread.
            let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard bytes <= 20_000_000, let img = NSImage(contentsOf: url) else {
                flashStatus("Image is too large or unreadable")
                return
            }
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
