import Foundation

/// Pro-tier features unlocked by the one-time $2.99 SpiderMac Pro purchase.
public enum ProFeature: String, CaseIterable, Identifiable, Sendable {
    case proSpecies
    case secondColony
    case fullAndAllWebs
    case premiumSilk
    case customSpiderDeploy
    case specificBugPicker
    case curiosityControl
    case stayWhereDropped

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .proSpecies: return "12 Pro Spiders & Powers"
        case .secondColony: return "Dual Colonies"
        case .fullAndAllWebs: return "Full & Multi-Monitor Webs"
        case .premiumSilk: return "Premium Silk Styles"
        case .customSpiderDeploy: return "Deploy Studio Spiders"
        case .specificBugPicker: return "Specific Bug Spawner"
        case .curiosityControl: return "Curiosity Control"
        case .stayWhereDropped: return "Stay Where Dropped"
        }
    }

    public var summary: String {
        switch self {
        case .proSpecies: return "Ink, Bioluminescent, Origami & Robot spiders — all 12 variants & powers"
        case .secondColony: return "Run two independent colonies across corners or displays"
        case .fullAndAllWebs: return "Span webs across the entire top edge or all connected monitors"
        case .premiumSilk: return "Dewdrop, Cobweb & Gossamer silk styles"
        case .customSpiderDeploy: return "Add your custom Spider Studio creations right onto your desktop"
        case .specificBugPicker: return "Spawn any specific bug — Bee, Firefly, Dragonfly, Moth, Golden Beetle & more"
        case .curiosityControl: return "Tune spider curiosity from shy to nosy"
        case .stayWhereDropped: return "Build a fresh web wherever you drop a spider"
        }
    }

    public var symbolName: String {
        switch self {
        case .proSpecies: return "sparkles"
        case .secondColony: return "square.on.square"
        case .fullAndAllWebs: return "display.2"
        case .premiumSilk: return "drop.fill"
        case .customSpiderDeploy: return "paintbrush.pointed.fill"
        case .specificBugPicker: return "ant.fill"
        case .curiosityControl: return "slider.horizontal.3"
        case .stayWhereDropped: return "pin.fill"
        }
    }
}

/// Pure, deterministic entitlement rules for SpiderMac Free vs. Pro ($2.99 one-time).
public enum ProEntitlements {
    public static let productID = "com.spidermac.app.pro"
    public static let fallbackDisplayPrice = "$2.99"

    /// Free species: Black Widow (.orbWeaver) & Jumping Spider (.jumpingSpider), all 3 colors each.
    /// Pro species: Ink Spider, Bioluminescent, Origami Spider, Robot Spider (12 variants + powers).
    public static func isProSpecies(_ species: SpiderSpecies) -> Bool {
        switch species {
        case .orbWeaver, .jumpingSpider:
            return false
        case .inkMinimal, .radioactiveOrigin, .suitSpider, .mossback:
            return true
        }
    }

    /// Returns true if deploying this slot to a colony requires Pro.
    /// Free: built-in Free species + their 4 curated alternate palettes.
    /// Pro: Pro species, curated Pro presets, and any user-created custom Studio spider.
    public static func isProSlot(_ slot: SpiderSlot, customSpiders: [CustomSpiderPreset] = []) -> Bool {
        switch slot {
        case .builtIn(let sp):
            return isProSpecies(sp)
        case .custom(let id):
            if let curated = CustomSpiderPreset.curatedPalettes.first(where: { $0.id == id }) {
                return isProSpecies(curated.behaviorSpecies)
            }
            // Any user-created custom spider requires Pro to deploy to a colony (Studio preview is Free).
            return true
        }
    }

    /// Free: Corner & Half. Pro: Full & All Monitors.
    public static func isProTerritory(_ span: TerritorySpan) -> Bool {
        switch span {
        case .corner, .halfTop:
            return false
        case .fullTop, .allMonitors:
            return true
        }
    }

    /// Free: Natural silk. Pro: Dewdrop, Cobweb, Gossamer.
    public static func isProSilk(_ tint: SilkTint) -> Bool {
        tint != .natural
    }

    /// Enforces Free-tier invariants on `settings` when `isPro == false`.
    /// Preserves all Free features (Low-Res mode, custom ambient bug interval, drag dangle, trackpad, haptics, auto-hide, etc.).
    public static func enforceFreeTier(_ settings: inout SpiderSettings) {
        // 1. Strip any Pro slots from active roster (preserve 0-spider web-only mode if user intentionally cleared).
        let hadSpiders = !settings.activeRoster.isEmpty
        let freeRoster = settings.activeRoster.filter { !isProSlot($0, customSpiders: settings.customSpiders) }
        if hadSpiders && freeRoster.isEmpty {
            settings.activeRoster = [.builtIn(.orbWeaver)]
        } else {
            settings.activeRoster = Array(freeRoster.prefix(3))
        }
        settings.activeSpecies = settings.activeRoster.map { $0.resolvedSpecies(in: settings.customSpiders) }
        if let first = settings.activeSpecies.first {
            settings.species = first
        } else if isProSpecies(settings.species) {
            settings.species = .orbWeaver
        }
        settings.spiderCount = settings.activeRoster.count

        // 2. Collapse 2nd colony.
        settings.secondaryColony = nil

        // 3. Clamp web area to Free options (Corner / Half).
        if isProTerritory(settings.territorySpan) {
            settings.territorySpan = .halfTop
        }

        // 4. Reset premium silk styles to Natural.
        if isProSilk(settings.silkTint) {
            settings.silkTint = .natural
        }

        // 5. Reset Pro-only behavior settings.
        settings.curiosity = 0.65
        settings.stayWhereDropped = false
    }
}
