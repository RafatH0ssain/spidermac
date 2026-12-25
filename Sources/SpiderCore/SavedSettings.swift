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
        if after.displayIndex == before.displayIndex { result.displayIndex = displayIndex }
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
            if new.displayIndex == old.displayIndex { new.displayIndex = saved.displayIndex }
            result.secondaryColony = new
        }
        return result
    }
}

/// Where a colony was dropped with Stay Where Dropped on, so it survives a relaunch or display change.
public struct DropRecord: Codable, Equatable, Sendable {
    /// Overlay frame in global screen coordinates.
    public let frame: Rect2
    /// Drop point inside `frame`.
    public let point: Vec2
    private let corner: HomeCorner
    private let span: TerritorySpan
    private let displayIndex: Int

    /// `settings` are the saved settings, not the running copy. Nil if the colony does not exist in them.
    public init?(frame: Rect2, point: Vec2, colony: Int, settings: SpiderSettings) {
        guard let layout = Self.layout(of: colony, in: settings) else { return nil }
        self.frame = frame
        self.point = point
        corner = layout.corner
        span = layout.span
        displayIndex = layout.displayIndex
    }

    /// False once the user turns the option off or picks another corner, area or display.
    public func isValid(for settings: SpiderSettings, colony: Int) -> Bool {
        guard settings.stayWhereDropped, let layout = Self.layout(of: colony, in: settings) else { return false }
        return layout == (corner, span, displayIndex)
    }

    private static func layout(of colony: Int, in settings: SpiderSettings) -> (corner: HomeCorner, span: TerritorySpan, displayIndex: Int)? {
        guard colony == 1 else { return (settings.homeCorner, settings.territorySpan, settings.displayIndex) }
        return settings.secondaryColony.map { ($0.homeCorner, $0.territorySpan, $0.displayIndex) }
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
