import Foundation

// Playful layer, spec 5.8 and Appendix D. Reads daily summaries only, writes an append-only ledger.

public enum LedgerKind: String, Codable, Sendable, CaseIterable {
    case focus, underBudget, stretch, block, quest, chest, purchase
    public var title: String {
        switch self {
        case .focus: "Focused time"
        case .underBudget: "Under budget"
        case .stretch: "Focus stretch"
        case .block: "Completed block"
        case .quest: "Daily quest"
        case .chest: "Chest"
        case .purchase: "Purchase"
        }
    }
}

public struct LedgerDraft: Hashable, Sendable {
    public var dayKey: String
    public var kind: LedgerKind
    public var ref: String
    public var coins: Int
    public init(dayKey: String, kind: LedgerKind, ref: String, coins: Int) {
        self.dayKey = dayKey; self.kind = kind; self.ref = ref; self.coins = coins
    }
}

public struct RewardInput: Sendable {
    public var dayKey: String
    public var productiveSec: TimeInterval
    public var distractingInScopeSec: TimeInterval
    public var budgetSec: TimeInterval
    public var stretches45: Int
    public var rewardedBlocks: Int
    public var completedQuests: [(id: String, coins: Int)]
    /// Under-budget pays once the day is over, so it cannot be lost later in the day.
    public var dayClosed: Bool
    public init(dayKey: String, productiveSec: TimeInterval, distractingInScopeSec: TimeInterval, budgetSec: TimeInterval,
                stretches45: Int, rewardedBlocks: Int, completedQuests: [(id: String, coins: Int)] = [], dayClosed: Bool) {
        self.dayKey = dayKey; self.productiveSec = productiveSec; self.distractingInScopeSec = distractingInScopeSec
        self.budgetSec = budgetSec; self.stretches45 = stretches45; self.rewardedBlocks = rewardedBlocks
        self.completedQuests = completedQuests; self.dayClosed = dayClosed
    }
}

public enum RewardsEngine {
    public static let focusCapHours = 8.0
    public static let dailyCap = 100
    public static let maxStretches = 3
    public static let maxBlocks = 2

    /// 1 coin per 10 productive minutes, stops at 8 productive hours (48 coins).
    public static func focusCoins(productiveSec: TimeInterval) -> Int {
        Int(min(productiveSec, focusCapHours * 3600) / 600)
    }

    /// Ledger entries a day is entitled to. The ref makes each entry unique, so recalculating never pays twice.
    /// `alreadyPaidToday` counts earnings already in the ledger for the day (purchases excluded) so the 100 coin cap holds.
    public static func drafts(for input: RewardInput, alreadyPaidToday: Int = 0) -> [LedgerDraft] {
        var all: [LedgerDraft] = []
        let focus = focusCoins(productiveSec: input.productiveSec)
        for n in 1...max(1, focus) where focus > 0 {
            all.append(.init(dayKey: input.dayKey, kind: .focus, ref: "focus-\(n)", coins: 1))
        }
        for n in 1...max(1, min(maxStretches, input.stretches45)) where input.stretches45 > 0 {
            all.append(.init(dayKey: input.dayKey, kind: .stretch, ref: "stretch-\(n)", coins: 5))
        }
        for n in 1...max(1, min(maxBlocks, input.rewardedBlocks)) where input.rewardedBlocks > 0 {
            all.append(.init(dayKey: input.dayKey, kind: .block, ref: "block-\(n)", coins: 5))
        }
        if input.dayClosed, input.distractingInScopeSec <= input.budgetSec, input.productiveSec >= 3600 {
            all.append(.init(dayKey: input.dayKey, kind: .underBudget, ref: "day", coins: 10))
        }
        for q in input.completedQuests.prefix(3) {
            all.append(.init(dayKey: input.dayKey, kind: .quest, ref: q.id, coins: q.coins))
        }
        // Apply the daily cap in order; entries that no longer fit are trimmed or dropped.
        var remaining = max(0, dailyCap - alreadyPaidToday)
        var out: [LedgerDraft] = []
        for var d in all {
            guard remaining > 0 else { break }
            d.coins = min(d.coins, remaining)
            remaining -= d.coins
            out.append(d)
        }
        return out
    }
}

// MARK: - Streak (G8)

public enum DayOutcome: Sendable { case balanced, off, outsideSchedule }

public struct StreakState: Codable, Equatable, Sendable {
    public var current = 0
    public var best = 0
    public var restTokens = 0
    public var balancedSinceToken = 0
    public var lastProcessedDayKey: String?
    public init() {}

    /// Balanced days extend the streak and earn a rest token every 7 (bank of 2).
    /// An off day uses a token if there is one. Days outside the tracking schedule change nothing.
    public mutating func apply(_ outcome: DayOutcome) {
        switch outcome {
        case .balanced:
            current += 1
            best = max(best, current)
            balancedSinceToken += 1
            if balancedSinceToken >= 7 {
                restTokens = min(2, restTokens + 1)
                balancedSinceToken = 0
            }
        case .off:
            if restTokens > 0 { restTokens -= 1 } else { current = 0; balancedSinceToken = 0 }
        case .outsideSchedule:
            break
        }
    }
}

// MARK: - Journey (G3)

public struct JourneyRegion: Identifiable, Sendable, Hashable {
    public var id: String
    public var name: String
    public init(_ id: String, _ name: String) { self.id = id; self.name = name }
}

public struct JourneyPosition: Sendable, Equatable {
    public var regionIndex: Int
    public var hoursIntoRegion: Double
    public var totalHours: Double
    public var hoursToNextChest: Double
    public var chestsEarned: Int
}

public enum JourneyLogic {
    public static let regions: [JourneyRegion] = [
        .init("mossy", "Mossy Hills"), .init("lantern", "Lantern Valley"), .init("fern", "Fern Hollow"),
        .init("salt", "Salt Flats"), .init("pine", "Pine Ridge"), .init("harbor", "Quiet Harbour")
    ]
    public static let hoursPerRegion = 40.0
    public static let hoursPerChest = 10.0
    public static let maxHoursPerDay = 8.0

    /// 1 productive hour = 1 unit of distance, up to 8 a day.
    public static func distance(productiveSec: TimeInterval) -> Double {
        min(maxHoursPerDay, productiveSec / 3600)
    }

    public static func position(totalHours: Double) -> JourneyPosition {
        let idx = min(regions.count - 1, Int(totalHours / hoursPerRegion))
        let into = totalHours - Double(idx) * hoursPerRegion
        let toChest = hoursPerChest - totalHours.truncatingRemainder(dividingBy: hoursPerChest)
        return JourneyPosition(regionIndex: idx, hoursIntoRegion: into, totalHours: totalHours,
                               hoursToNextChest: toChest, chestsEarned: Int(totalHours / hoursPerChest))
    }
}

// MARK: - Quests (G6)

public struct QuestTemplate: Sendable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var reward: Int
    public init(_ id: String, _ title: String, reward: Int) { self.id = id; self.title = title; self.reward = reward }
}

public struct QuestProgress: Sendable, Identifiable {
    public var template: QuestTemplate
    public var done: Bool
    public var detail: String
    public var id: String { template.id }
}

public enum QuestLogic {
    public static let all: [QuestTemplate] = [
        .init("under-budget", "Stay under budget", reward: 10),
        .init("stretch-45", "One 45-minute focus stretch", reward: 20),
        .init("block", "Finish a Gym or Walk block", reward: 20),
        .init("score", "Finish above your usual score", reward: 10),
        .init("classify-3", "Classify 3 new apps", reward: 10),
        .init("early", "First 30 minutes productive before any distraction", reward: 20)
    ]

    /// Three quests a day, chosen from the day key so they stay stable across launches. No penalty for missing one.
    public static func today(dayKey: String) -> [QuestTemplate] {
        var seed = dayKey.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        var pool = all
        var picked: [QuestTemplate] = [all[0]]
        pool.removeAll { $0.id == all[0].id }
        while picked.count < 3, !pool.isEmpty {
            seed = (seed &* 1103515245 &+ 12345) & 0x7fffffff
            picked.append(pool.remove(at: seed % pool.count))
        }
        return picked
    }

    public static func progress(_ t: QuestTemplate, summary: DaySummary, usualScore: Int, rewardedBlocks: Int,
                                classifiedToday: Int, dayClosed: Bool, firstThirtyClean: Bool) -> QuestProgress {
        switch t.id {
        case "under-budget":
            let left = max(0, Int((summary.budgetSec - summary.distractingInScope) / 60))
            return .init(template: t, done: dayClosed && summary.distractingInScope <= summary.budgetSec,
                         detail: summary.distractingInScope > summary.budgetSec ? "Over budget today" : "\(left) \(left == 1 ? "minute" : "minutes") left")
        case "stretch-45":
            return .init(template: t, done: summary.focusStretches45 > 0,
                         detail: "Longest stretch so far: \(FBFormat.short(summary.longestFocus))")
        case "block":
            return .init(template: t, done: rewardedBlocks > 0, detail: rewardedBlocks > 0 ? "Done" : "Not started")
        case "score":
            let s = summary.focusScore
            return .init(template: t, done: (s ?? 0) > usualScore, detail: s.map { "Score \($0), usual \(usualScore)" } ?? "Not enough data yet")
        case "classify-3":
            return .init(template: t, done: classifiedToday >= 3, detail: "\(min(3, classifiedToday)) of 3 done")
        default:
            return .init(template: t, done: firstThirtyClean, detail: firstThirtyClean ? "Done" : "Not yet")
        }
    }
}

// MARK: - Shop and badges (G5, G9)

public enum ShopCategory: String, CaseIterable, Sendable, Identifiable {
    case outfit = "Outfits", backdrop = "Backdrops", capsuleSkin = "Capsule skins", ribbonTexture = "Day strip textures", appIcon = "App icons"
    public var id: String { rawValue }
}

public struct ShopItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var category: ShopCategory
    public var price: Int
    /// Slot on the companion so only one item per slot is worn.
    public var slot: String
    public init(_ id: String, _ name: String, _ category: ShopCategory, _ price: Int, slot: String) {
        self.id = id; self.name = name; self.category = category; self.price = price; self.slot = slot
    }
}

public enum Shop {
    /// A fixed catalogue. No rotating shelf, no countdowns (G5).
    public static let items: [ShopItem] = [
        .init("knit-hat", "Knit hat", .outfit, 120, slot: "head"),
        .init("round-glasses", "Round glasses", .outfit, 90, slot: "face"),
        .init("rain-cape", "Rain cape", .outfit, 260, slot: "body"),
        .init("paper-lantern", "Paper lantern", .outfit, 90, slot: "hand"),
        .init("wool-scarf", "Wool scarf", .outfit, 180, slot: "neck"),
        .init("bow-tie", "Bow tie", .outfit, 100, slot: "neck"),
        .init("trail-boots", "Trail boots", .outfit, 320, slot: "feet"),
        .init("meadow-flower", "Meadow flower", .outfit, 60, slot: "head"),
        .init("sun-hat", "Sun hat", .outfit, 140, slot: "head"),
        .init("dusk", "Dusk backdrop", .backdrop, 300, slot: "backdrop"),
        .init("meadow-day", "Meadow backdrop", .backdrop, 360, slot: "backdrop"),
        .init("night-sky", "Night sky backdrop", .backdrop, 480, slot: "backdrop"),
        .init("stitched", "Stitched capsule", .capsuleSkin, 600, slot: "capsule"),
        .init("dotted", "Dotted capsule", .capsuleSkin, 700, slot: "capsule"),
        .init("ribbed", "Ribbed capsule", .capsuleSkin, 800, slot: "capsule"),
        .init("ribbon-dots", "Speckled", .ribbonTexture, 600, slot: "ribbon"),
        .init("ribbon-lines", "Pinstripe", .ribbonTexture, 700, slot: "ribbon"),
        .init("ribbon-weave", "Woven", .ribbonTexture, 800, slot: "ribbon"),
        .init("icon-paper", "Paper icon", .appIcon, 600, slot: "icon"),
        .init("icon-dawn", "Dawn icon", .appIcon, 700, slot: "icon"),
        .init("icon-dusk", "Dusk icon", .appIcon, 700, slot: "icon"),
        .init("icon-night", "Night icon", .appIcon, 800, slot: "icon")
    ]

    public static func item(_ id: String) -> ShopItem? { items.first { $0.id == id } }

    /// Chest contents. Odds are shown before opening (G4).
    public static func chestOdds(tier: ChestTier) -> [(label: String, percent: Int)] {
        switch tier {
        case .small: [("Accessory", 70), ("Outfit", 25), ("Backdrop", 5)]
        case .medium: [("Accessory", 50), ("Outfit", 35), ("Backdrop", 15)]
        case .large: [("Accessory", 30), ("Outfit", 45), ("Backdrop", 25)]
        }
    }
}

public enum ChestTier: String, Sendable { case small, medium, large
    /// Weekly chest tier by balanced days that week (1 to 3 small, 4 to 5 medium, 6 to 7 large).
    public static func forBalancedDays(_ n: Int) -> ChestTier { n >= 6 ? .large : (n >= 4 ? .medium : .small) }
}

public struct BadgeDef: Identifiable, Sendable, Hashable {
    public var id: String
    public var title: String
    public var detail: String
}

public enum Badges {
    public static let all: [BadgeDef] = [
        .init(id: "hours-10", title: "10 focus hours", detail: "Ten productive hours in total"),
        .init(id: "hours-50", title: "50 focus hours", detail: "Fifty productive hours in total"),
        .init(id: "hours-100", title: "100 focus hours", detail: "A hundred productive hours in total"),
        .init(id: "hours-500", title: "500 focus hours", detail: "Five hundred productive hours in total"),
        .init(id: "hours-1000", title: "1000 focus hours", detail: "A thousand productive hours in total"),
        .init(id: "stretch-2h", title: "Two-hour stretch", detail: "Two hours without leaving your work"),
        .init(id: "early-start", title: "Early start", detail: "A productive day that began before 08:00"),
        .init(id: "balanced-week", title: "A balanced week", detail: "Seven balanced days in a row"),
        .init(id: "thirty-under", title: "30 days under budget", detail: "Thirty days within your distraction budget"),
        .init(id: "block-variety", title: "Block variety", detail: "Five different kinds of block"),
        .init(id: "comeback", title: "Comeback", detail: "A balanced day after seven off days")
    ]

    public static func hourBadges(totalHours: Double) -> [String] {
        [(10.0, "hours-10"), (50, "hours-50"), (100, "hours-100"), (500, "hours-500"), (1000, "hours-1000")]
            .filter { totalHours >= $0.0 }.map { $0.1 }
    }
}
