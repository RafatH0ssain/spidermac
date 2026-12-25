import Foundation

/// The app saves what the user asked for and runs a trimmed copy of it. Limits that come and go
/// (Pro, connected displays) only ever touch the running copy, so nothing is lost when they lift.
extension SpiderSettings {
    /// The copy that can actually run right now.
    public func effective(isPro: Bool, monitorCount: Int) -> SpiderSettings {
        var result = self
        if !isPro {
            ProEntitlements.enforceFreeTier(&result)
        }
        ColonyRules.sanitize(&result, monitorCount: monitorCount)
        return result
    }

    /// Finds the chosen displays among the connected ones, main display first. One that is missing waits on the main display.
    public func onDisplays(_ connected: [String]) -> SpiderSettings {
        guard !connected.isEmpty else { return self }
        func find(_ index: inout Int, _ id: inout String?) {
            if let chosen = id {
                index = connected.firstIndex(of: chosen) ?? 0
            } else if index > 0, connected.indices.contains(index) {
                id = connected[index]
            }
        }
        var result = self
        find(&result.displayIndex, &result.displayID)
        if var second = secondaryColony {
            find(&second.displayIndex, &second.displayID)
            result.secondaryColony = second
        }
        return result
    }

    /// Carries an edit of the running copy back to the saved settings. Limited fields the edit left alone keep their saved value.
    public func applyingEdits(from before: SpiderSettings, to after: SpiderSettings) -> SpiderSettings {
        var result = after
        if after.activeRoster == before.activeRoster {
            result.activeRoster = activeRoster
            result.activeSpecies = activeSpecies
            result.species = species
            result.spiderCount = spiderCount
        }
        if after.territorySpan == before.territorySpan { result.territorySpan = territorySpan }
        if after.displayIndex == before.displayIndex && after.displayID == before.displayID {
            result.displayIndex = displayIndex
            result.displayID = displayID
        }
        if after.silkTint == before.silkTint { result.silkTint = silkTint }
        if after.curiosity == before.curiosity { result.curiosity = curiosity }
        if after.stayWhereDropped == before.stayWhereDropped { result.stayWhereDropped = stayWhereDropped }

        if after.secondaryColony == before.secondaryColony {
            result.secondaryColony = secondaryColony
        } else if let saved = secondaryColony, let old = before.secondaryColony, var new = after.secondaryColony {
            if new.activeRoster == old.activeRoster {
                new.activeRoster = saved.activeRoster
                new.species = saved.species
            }
            if new.homeCorner == old.homeCorner { new.homeCorner = saved.homeCorner }
            if new.territorySpan == old.territorySpan { new.territorySpan = saved.territorySpan }
            if new.displayIndex == old.displayIndex && new.displayID == old.displayID {
                new.displayIndex = saved.displayIndex
                new.displayID = saved.displayID
            }
            result.secondaryColony = new
        }
        return result
    }
}

/// Where a colony was dropped with Stay Where Dropped on, so it survives a relaunch or display change.
public struct DropRecord: Codable, Equatable, Sendable {
    /// Overlay frame in global screen coordinates, as they were then.
    private let frame: Rect2
    /// The display it was dropped on and where that display was. Global coordinates change with the arrangement.
    private let screenID: String?
    private let screenOrigin: Vec2?
    /// Drop point inside `frame`.
    public let point: Vec2
    private let corner: HomeCorner
    private let span: TerritorySpan
    private let displayIndex: Int
    private let displayID: String?

    /// `settings` are the saved settings, not the running copy. Nil if the colony does not exist in them.
    public init?(frame: Rect2, point: Vec2, screenID: String? = nil, screenOrigin: Vec2? = nil, colony: Int, settings: SpiderSettings) {
        guard let layout = Self.layout(of: colony, in: settings) else { return nil }
        self.frame = frame
        self.screenID = screenID
        self.screenOrigin = screenOrigin
        self.point = point
        corner = layout.corner
        span = layout.span
        displayIndex = layout.displayIndex
        displayID = layout.displayID
    }

    /// Where the drop is now, given each connected display's origin. Nil while its display is away.
    public func frame(on origins: [String: Vec2]) -> Rect2? {
        guard let screenID, let screenOrigin else { return frame }
        return origins[screenID].map {
            Rect2(x: frame.x + $0.x - screenOrigin.x, y: frame.y + $0.y - screenOrigin.y, width: frame.width, height: frame.height)
        }
    }

    /// False once the user turns the option off or picks another corner, area or display.
    public func isValid(for settings: SpiderSettings, colony: Int) -> Bool {
        guard settings.stayWhereDropped, let layout = Self.layout(of: colony, in: settings) else { return false }
        guard layout.corner == corner, layout.span == span else { return false }
        return displayID != nil ? layout.displayID == displayID : layout.displayIndex == displayIndex
    }

    private static func layout(of colony: Int, in settings: SpiderSettings) -> (corner: HomeCorner, span: TerritorySpan, displayIndex: Int, displayID: String?)? {
        guard colony == 1 else { return (settings.homeCorner, settings.territorySpan, settings.displayIndex, settings.displayID) }
        return settings.secondaryColony.map { ($0.homeCorner, $0.territorySpan, $0.displayIndex, $0.displayID) }
    }
}

public enum FullscreenRule {
    /// Native fullscreen windows stop below the notch, within a point of the size of a maximized window.
    /// The desktop is what tells them apart: it is not on screen in a fullscreen Space.
    public static func isFullscreen(
        windowWidth: Double,
        windowHeight: Double,
        screenWidth: Double,
        screenHeight: Double,
        notchInset: Double,
        desktopVisible: Bool,
        isOnTop: Bool,
        mayBeMaximized: Bool
    ) -> Bool {
        // A fullscreen Space has nothing else in it. A borderless window over the desktop may have others on top.
        guard !desktopVisible || (isOnTop && !mayBeMaximized) else { return false }
        guard windowWidth >= screenWidth - 2 else { return false }
        if windowHeight >= screenHeight - 2 { return true }
        return notchInset > 0 && !desktopVisible && windowHeight >= screenHeight - notchInset - 8
    }
}
