import AppKit
import Carbon.HIToolbox
import ServiceManagement

@MainActor
final class MacOSSystemBridge {
    private var hotKeyToggleRef: EventHotKeyRef?
    private var hotKeyBugRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    private(set) var unavailableHotkeys: [String] = []

    var onToggleHide: (() -> Void)?
    var onSpawnBug: (() -> Void)?

    // MARK: - Launch at login

    static var isLaunchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Set once the user has been asked, or has used the switch.
    static let keepHerAskedKey = "spidermac.keepHerAsked"

    /// Returns whether it is on afterwards. If macOS wants the user's approval first, opens the page where they give it.
    static func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        UserDefaults.standard.set(true, forKey: keepHerAskedKey)
        if enabled {
            try? SMAppService.mainApp.register()
        } else {
            try? SMAppService.mainApp.unregister()
        }
        if enabled && !isLaunchAtLoginEnabled {
            SMAppService.openSystemSettingsLoginItems()
        }
        return isLaunchAtLoginEnabled
    }

    // MARK: - Global hotkeys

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

        let toggleID = EventHotKeyID(signature: signature, id: 1)
        let toggleStatus = RegisterEventHotKey(UInt32(kVK_ANSI_S), modifiers, toggleID, GetApplicationEventTarget(), 0, &hotKeyToggleRef)
        if toggleStatus != noErr {
            hotKeyToggleRef = nil
            unavailableHotkeys.append("⌥⌘S")
            NSLog("spidermac: failed to register global hotkey ⌥⌘S (OSStatus %d)", toggleStatus)
        }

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

    // MARK: - Front window

    /// Top edge of the front app's main window in overlay coordinates, if it is inside the overlay.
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

        return topEdge(ofApp: frontApp.processIdentifier, in: infoList, primaryHeight: primaryH, windowFrame: winFrame)
    }

    static func topEdge(
        ofApp pid: pid_t, in infoList: [[String: Any]], primaryHeight primaryH: CGFloat, windowFrame winFrame: NSRect
    ) -> (minX: Double, maxX: Double, y: Double)? {
        for info in infoList {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == pid,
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
            // Out of reach. Windows further down the list may be hidden behind this one.
            guard localY > 36 && localY < Double(winFrame.height) - 24 else { return nil }
            let localMinX = max(12.0, Double(x - winFrame.origin.x))
            let localMaxX = min(Double(winFrame.width) - 12.0, Double(x + w - winFrame.origin.x))
            guard localMaxX - localMinX > 60 else { return nil }
            return (localMinX, localMaxX, localY)
        }
        return nil
    }

    // MARK: - Screen sharing

    /// Detects Screen Sharing, Zoom and Teams without Screen Recording permission.
    static func isScreenSharingActive() -> Bool {
        let options: CGWindowListOption = [.optionOnScreenOnly]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        for info in infoList {
            guard let ownerName = info[kCGWindowOwnerName as String] as? String else { continue }
            let layer = (info[kCGWindowLayer as String] as? Int) ?? 0
            if ownerName == "ScreensharingAgent" || ownerName == "screensharingd" {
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

    // MARK: - Focus

    /// The app in front before SpiderMac.
    static var previousApp: NSRunningApplication?

    /// Spider Studio, the Pro window or the controls window, as opposed to webs, popovers and menus.
    static func isOwnWindow(_ window: NSWindow?) -> Bool {
        window.map { $0.level == .normal && $0.canBecomeMain } ?? false
    }

    /// Returns the keyboard to the app the user came from. `NSApp.deactivate()` leaves SpiderMac in front.
    static func giveFocusBack(closing: NSWindow? = nil, evenWithWindowsOpen: Bool = false) {
        guard NSApp.isActive else { return }
        let stillInUse = NSApp.windows.contains { $0.isVisible && $0 !== closing && isOwnWindow($0) }
        guard !stillInUse || evenWithWindowsOpen, let app = previousApp, !app.isTerminated else { return }
        NSApp.yieldActivation(to: app)
        app.activate()
    }
}

/// Lets a window ask its view to close a picker or popover first.
@MainActor
final class EscapeStack {
    /// True if there was something to close.
    var closeTop: (() -> Bool)?
}

/// Closes with Esc, after anything opened on top of it.
final class EscapableWindow: NSWindow {
    let escape = EscapeStack()

    override func cancelOperation(_ sender: Any?) {
        if escape.closeTop?() == true { return }
        performClose(sender)
    }
}
