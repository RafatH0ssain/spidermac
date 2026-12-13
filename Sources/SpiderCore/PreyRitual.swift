import Foundation

/// How a spider handles one kind of prey, from first touch to the last of the meal.
/// Web spiders bite moths and butterflies first because their loose scales let them slip off the silk,
/// wrap anything that stings or sprays from a distance, and eat small flies on the spot.
public struct PreyRitual: Equatable, Sendable {
    public enum Opening: Equatable, Sendable {
        /// Scooped up with the front legs.
        case grab
        /// Held down and bitten before any silk.
        case bite
        /// Tapped to see what it is. The spider flinches when it defends itself.
        case tap
        /// Straight to the silk.
        case none
    }

    public enum Moment: Equatable, Sendable {
        case opening(Double)
        case wrapping(Double)
        /// The front legs reach out, hook the prey and pull it to the mouth.
        case gathering(Double)
        case biting(Double)
    }

    public var opening: Opening = .none
    public var openingTime = 0.0
    public var wrapTime = 0.0
    /// How covered it ends up, 0 to 1.
    public var silk = 0.0
    /// Wrapped facing away, with silk thrown by the hind legs.
    public var throwsSilk = false
    public var biteTime = 0.0
    /// Approached slowly.
    public var isWary = false
    /// Hauled home first instead of being eaten where it was caught.
    public var carriesHome = true
    public var meal = 10.0
    /// Seconds between one re-bite and the next.
    public var round = 3.4
    /// Chewed to a pellet without pausing to drink.
    public var isMashed = false
    /// Bitten once, then let go.
    public var isRejected = false

    public var gatherTime: Double { wrapTime > 0 ? (throwsSilk ? 1.3 : 1.0) : 0 }
    public var total: Double { openingTime + wrapTime + gatherTime + biteTime }

    public func moment(at progress: Double) -> Moment {
        var t = Math2D.clamp(progress, min: 0, max: 1) * total
        if t < openingTime { return .opening(t / openingTime) }
        t -= openingTime
        if t < wrapTime { return .wrapping(t / wrapTime) }
        t -= wrapTime
        if t < gatherTime { return .gathering(t / gatherTime) }
        t -= gatherTime
        return biteTime > 0 ? .biting(min(1, t / biteTime)) : (gatherTime > 0 ? .gathering(1) : .opening(1))
    }

    public static func ritual(for kind: BugKind, species: SpiderSpecies) -> PreyRitual {
        var r = PreyRitual()
        switch kind {
        case .gnat:
            r.opening = .grab; r.openingTime = 0.55
            r.carriesHome = false; r.meal = 3.5; r.isMashed = true
        case .mosquito:
            r.opening = .grab; r.openingTime = 0.7
            r.carriesHome = false; r.meal = 6.0; r.isMashed = true
        case .moth:
            r.opening = .bite; r.openingTime = 1.4
            r.wrapTime = 2.0; r.silk = 1.0
            r.meal = 10.0
        case .butterfly:
            r.opening = .bite; r.openingTime = 1.9
            r.wrapTime = 1.6; r.silk = 0.75
            r.meal = 11.0; r.round = 4.0
        case .firefly:
            // Lightly wrapped, so it goes on glowing through the silk.
            r.opening = .grab; r.openingTime = 0.6
            r.wrapTime = 1.8; r.silk = 0.6; r.biteTime = 0.6
            r.meal = 9.0
        case .ladybug:
            r.opening = .tap; r.openingTime = 1.9
            r.wrapTime = 1.6; r.silk = 0.8; r.biteTime = 0.6
            r.meal = 12.0; r.round = 2.3
        case .dragonfly:
            // Too long to carry.
            r.opening = .bite; r.openingTime = 2.3
            r.wrapTime = 2.4; r.silk = 0.85
            r.carriesHome = false; r.meal = 14.0; r.round = 4.4
        case .bumblebee:
            r.wrapTime = 3.0; r.silk = 1.0; r.throwsSilk = true; r.biteTime = 0.8
            r.isWary = true; r.meal = 13.0
        case .goldenBeetle:
            r.opening = .tap; r.openingTime = 1.7
            r.wrapTime = 2.8; r.silk = 1.0; r.throwsSilk = true; r.biteTime = 1.2
            r.isWary = true; r.meal = 13.0; r.round = 2.0
        case .glitchBug:
            r.opening = .grab; r.openingTime = 0.5
            r.wrapTime = 2.4; r.silk = 1.0
            r.meal = 6.0; r.round = 1.6
        }
        if species == .radioactiveOrigin && r.wrapTime > 0 { r.throwsSilk = true }
        if species == .jumpingSpider {
            // No silk: it bites, holds on until the prey is still, and eats there.
            r.wrapTime = 0; r.silk = 0; r.throwsSilk = false; r.carriesHome = false
            r.biteTime = kind == .gnat ? 0.4 : (kind == .mosquito ? 0.7 : 1.3)
            if kind == .firefly {
                // Firefly toxins taste foul. Jumping spiders spit them out.
                r.isRejected = true; r.biteTime = 0.7
            }
        }
        if species == .mossback {
            r.opening = .bite; r.openingTime = 0.35
            r.wrapTime = 0; r.silk = 0; r.throwsSilk = false; r.carriesHome = false
            r.biteTime = 0.35; r.meal = 0.48; r.isMashed = true; r.isRejected = false
        }
        return r
    }
}

/// How each bug flies and fights the web.
struct BugHabits {
    var speed: Double
    var wingRate: Double = 60
    /// Size of the shaking in the web, and how fast it is.
    var thrash: Double = 1.6
    var thrashRate: Double = 30
    var tugEvery: Double = 0.65
    var tug: Double = 3.2
    /// Share of the time it spends struggling between rests.
    var stamina: Double = 0.6

    static func habits(of kind: BugKind) -> BugHabits {
        switch kind {
        case .gnat: return BugHabits(speed: 66, wingRate: 70, thrash: 0.7, thrashRate: 44, tugEvery: 0.9, tug: 1.5, stamina: 0.5)
        case .mosquito: return BugHabits(speed: 52, wingRate: 80, thrash: 1.0, thrashRate: 24, tugEvery: 1.0, tug: 1.8, stamina: 0.35)
        case .moth: return BugHabits(speed: 56, wingRate: 26, thrash: 2.0, thrashRate: 17, tugEvery: 0.5, tug: 3.4, stamina: 0.65)
        case .butterfly: return BugHabits(speed: 48, wingRate: 13, thrash: 2.2, thrashRate: 10, tugEvery: 0.55, tug: 4.4, stamina: 0.55)
        case .firefly: return BugHabits(speed: 42, wingRate: 46, thrash: 0.9, thrashRate: 15, tugEvery: 0.8, tug: 2.4, stamina: 0.45)
        // Plays dead for long stretches.
        case .ladybug: return BugHabits(speed: 48, wingRate: 56, thrash: 0.8, thrashRate: 9, tugEvery: 0.9, tug: 2.6, stamina: 0.3)
        case .dragonfly: return BugHabits(speed: 112, wingRate: 34, thrash: 3.0, thrashRate: 21, tugEvery: 0.4, tug: 5.6, stamina: 0.5)
        case .bumblebee: return BugHabits(speed: 60, wingRate: 88, thrash: 1.2, thrashRate: 62, tugEvery: 0.35, tug: 5.2, stamina: 0.9)
        case .goldenBeetle: return BugHabits(speed: 60, wingRate: 52, thrash: 1.7, thrashRate: 6, tugEvery: 1.0, tug: 5.0, stamina: 0.7)
        case .glitchBug: return BugHabits(speed: 74, wingRate: 40, thrash: 2.4, thrashRate: 34, tugEvery: 0.6, tug: 3.6, stamina: 0.6)
        }
    }
}
