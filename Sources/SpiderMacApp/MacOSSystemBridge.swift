import AppKit
import Carbon.HIToolbox
import ServiceManagement

/// Lightweight, zero-permission macOS system utilities for spidermac:
/// - Launch at Login (SMAppService)
/// - Global hotkeys (⌥⌘S toggle hide/show, ⌥⌘B spawn bug) via Carbon RegisterEventHotKey (needs zero Accessibility permission!)
/// - Notch & active-window top-edge anchor detection
/// - Screen-sharing / presentation auto-hide detection
@MainActor
final class MacOSSystemBridge {
    private var hotKeyToggleRef: EventHotKeyRef?
    private var hotKeyBugRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    private(set) var unavailableHotkeys: [String] = []

    var onToggleHide: (() -> Void)?
    var onSpawnBug: (() -> Void)?

    // MARK: - Launch at Login (SMAppService, macOS 13+)

    static var isLaunchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            return false
        }
    }

    // MARK: - Global Hotkeys (Zero Accessibility Permission Required)

    func registerGlobalHotkeys() {
        unregisterGlobalHotkeys()

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData, let event else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let err = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard err == noErr, hotKeyID.signature == 0x53504D43 else { return OSStatus(eventNotHandledErr) }
                let bridge = Unmanaged<MacOSSystemBridge>.fromOpaque(userData).takeUnretainedValue()
                if hotKeyID.id == 1 {
                    MainActor.assumeIsolated { bridge.onToggleHide?() }
                    return noErr
                } else if hotKeyID.id == 2 {
                    MainActor.assumeIsolated { bridge.onSpawnBug?() }
                    return noErr
                }
                return OSStatus(eventNotHandledErr)
            },
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )
        guard status == noErr else { return }

        let signature: OSType = 0x53504D43 // 'SPMC'
        let modifiers = UInt32(optionKey | cmdKey)

        // ⌥⌘S -> Toggle spider visibility
        let toggleID = EventHotKeyID(signature: signature, id: 1)
        let toggleStatus = RegisterEventHotKey(UInt32(kVK_ANSI_S), modifiers, toggleID, GetApplicationEventTarget(), 0, &hotKeyToggleRef)
        if toggleStatus != noErr {
            hotKeyToggleRef = nil
            unavailableHotkeys.append("⌥⌘S")
            NSLog("spidermac: failed to register global hotkey ⌥⌘S (OSStatus %d)", toggleStatus)
        }

        // ⌥⌘B -> Spawn a bug immediately
        let bugID = EventHotKeyID(signature: signature, id: 2)
        let bugStatus = RegisterEventHotKey(UInt32(kVK_ANSI_B), modifiers, bugID, GetApplicationEventTarget(), 0, &hotKeyBugRef)
        if bugStatus != noErr {
            hotKeyBugRef = nil
            unavailableHotkeys.append("⌥⌘B")
            NSLog("spidermac: failed to register global hotkey ⌥⌘B (OSStatus %d)", bugStatus)
        }
    }

    func unregisterGlobalHotkeys() {
        unavailableHotkeys.removeAll()
        if let ref = hotKeyToggleRef {
            UnregisterEventHotKey(ref)
            hotKeyToggleRef = nil
        }
        if let ref = hotKeyBugRef {
            UnregisterEventHotKey(ref)
            hotKeyBugRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    // MARK: - Notch & Active Window Anchor Detection

    /// Returns the horizontal notch span in overlay-local coordinates if the screen has a MacBook camera notch.
    static func notchAnchorSpan(for screen: NSScreen, inWindowFrame winFrame: NSRect) -> (minX: Double, maxX: Double)? {
        guard let leftArea = screen.auxiliaryTopLeftArea,
              let rightArea = screen.auxiliaryTopRightArea,
              rightArea.minX > leftArea.maxX else {
            return nil
        }
        let minX = Double(leftArea.maxX - winFrame.origin.x)
        let maxX = Double(rightArea.minX - winFrame.origin.x)
        guard maxX > minX + 20, maxX > 0, minX < Double(winFrame.width) else { return nil }
        return (max(0, minX), min(Double(winFrame.width), maxX))
    }

    /// Returns the top edge segment of the frontmost app's main window (in overlay-local coords) if it overlaps the overlay.
    static func frontmostWindowTopEdge(inWindowFrame winFrame: NSRect) -> (minX: Double, maxX: Double, y: Double)? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier,
              let primaryH = NSScreen.screens.first?.frame.height else {
            return nil
        }

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        for info in infoList {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == frontApp.processIdentifier,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = boundsDict["X"],
                  let yTop = boundsDict["Y"],
                  let w = boundsDict["Width"],
                  let h = boundsDict["Height"],
                  w > 180, h > 120 else {
                continue
            }
            let appKitBottom = primaryH - yTop - h
            let appKitTop = appKitBottom + h
            let localY = Double(appKitTop - winFrame.origin.y)
            // Only anchor if the window's top edge sits nicely inside the overlay's vertical band (below menu bar)
            guard localY > 36 && localY < Double(winFrame.height) - 24 else { continue }
            let localMinX = max(12.0, Double(x - winFrame.origin.x))
            let localMaxX = min(Double(winFrame.width) - 12.0, Double(x + w - winFrame.origin.x))
            guard localMaxX - localMinX > 60 else { continue }
            return (localMinX, localMaxX, localY)
        }
        return nil
    }

    // MARK: - Screen Sharing & Fullscreen Detection

    /// Detects active screen sharing (macOS Screen Sharing agents, Zoom, Microsoft Teams) without Screen Recording permission.
    static func isScreenSharingActive() -> Bool {
        let options: CGWindowListOption = [.optionOnScreenOnly]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        for info in infoList {
            guard let ownerName = info[kCGWindowOwnerName as String] as? String else { continue }
            let layer = (info[kCGWindowLayer as String] as? Int) ?? 0
            // macOS ScreenSharing / ControlCenter purple capture indicator or Zoom/Meet floating share toolbar
            if ownerName == "ScreenSharingAgent" || ownerName == "screensharingd" {
                return true
            }
            if layer > 20 && (ownerName.contains("zoom.us") || ownerName.contains("Microsoft Teams")) {
                if let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat],
                   let w = boundsDict["Width"], let h = boundsDict["Height"],
                   w > 180 && w < 700 && h >= 24 && h <= 72 {
                    return true
                }
            }
        }
        return false
    }
}
