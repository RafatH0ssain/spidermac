import AppKit
import SwiftUI
import SpiderCore

/// Presents the native "Unlock SpiderMac Pro" window on demand and frees it on close.
@MainActor
final class ProUpgradeWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private weak var storeManager: ProStoreManager?

    var isVisible: Bool {
        window?.isVisible == true
    }

    init(storeManager: ProStoreManager) {
        self.storeManager = storeManager
    }

    func show(highlighting feature: ProFeature? = nil) {
        guard let storeManager else { return }
        if !storeManager.isPurchasing && !storeManager.isRestoring {
            storeManager.statusMessage = nil
        }
        Task {
            if !storeManager.isPro { await storeManager.refreshEntitlements() }
            await storeManager.loadProduct()
        }
        let view = ProUpgradeView(storeManager: storeManager, highlightedFeature: feature) { [weak self] in
            self?.window?.close()
        }
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = [.preferredContentSize]

        if let window {
            window.contentViewController = hosting
            bringToFront(window)
            return
        }

        let win = NSWindow(contentViewController: hosting)
        win.title = "SpiderMac Pro"
        win.styleMask = [.titled, .closable]
        win.titlebarAppearsTransparent = true
        win.center()
        win.isReleasedWhenClosed = false
        win.delegate = self
        self.window = win
        bringToFront(win)
    }

    private func bringToFront(_ window: NSWindow) {
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        let closing = window
        window?.contentViewController = nil
        window = nil
        let anyNormalWindowVisible = NSApp.windows.contains { win in
            win.isVisible && win !== closing && win.level == .normal
        }
        if !anyNormalWindowVisible {
            NSApp.deactivate()
        }
    }
}

struct ProUpgradeView: View {
    @ObservedObject var storeManager: ProStoreManager
    let highlightedFeature: ProFeature?
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            // Header
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.21, green: 0.23, blue: 0.27), Color(red: 0.10, green: 0.11, blue: 0.14)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: 52, height: 52)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.white.opacity(0.18), lineWidth: 1)
                        )
                    Image(systemName: "sparkles")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                }

                Text("Unlock SpiderMac Pro")
                    .font(.system(size: 18, weight: .bold))

                Text("One-time purchase · No subscription · Yours forever")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 4)

            if let feature = highlightedFeature {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    Text("\(feature.title) is a Pro feature")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(Color.accentColor.opacity(0.12))
                )
            }

            // Feature list
            VStack(alignment: .leading, spacing: 5) {
                ForEach(ProFeature.allCases) { item in
                    let isHighlighted = item == highlightedFeature
                    HStack(alignment: .top, spacing: 9) {
                        Image(systemName: item.symbolName)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(isHighlighted ? Color.accentColor : .secondary)
                            .frame(width: 16, alignment: .center)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(item.summary)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isHighlighted ? Color.accentColor.opacity(0.08) : Color.clear)
                    )
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )

            if let msg = storeManager.statusMessage {
                Text(msg)
                    .font(.system(size: 11))
                    .foregroundStyle(storeManager.isPro ? .green : .secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            // Actions
            VStack(spacing: 8) {
                if storeManager.isPro {
                    Button {
                        onDismiss()
                    } label: {
                        Text("Pro Unlocked — Done")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.green)
                            )
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        Task { await storeManager.purchase() }
                    } label: {
                        HStack(spacing: 6) {
                            if storeManager.isPurchasing {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Text(storeManager.isPurchasing ? "Purchasing…" : storeManager.displayPrice.map { "Unlock Pro — \($0)" } ?? "Unlock Pro")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.accentColor)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(storeManager.isPurchasing || storeManager.isRestoring)

                    Button {
                        Task { await storeManager.restorePurchases() }
                    } label: {
                        Text(storeManager.isRestoring ? "Restoring…" : "Restore Purchases")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(storeManager.isPurchasing || storeManager.isRestoring)
                }
            }
        }
        .padding(16)
        .frame(width: 432)
    }
}
