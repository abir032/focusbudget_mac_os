import Foundation
import FBCore
import FBStore

// MARK: - Playful layer: ledger, streak, journey, quests, chests, shop (spec 5.8)

struct ChestResult { var item: ShopItem?; var coins: Int }

extension AppModel {
    var wallet: Int { coins }
    var journeyPosition: JourneyPosition { JourneyLogic.position(totalHours: journeyHours) }
    /// Starts the free trial if there is one left. False when Pro has to be bought first.
    func turnOnJourney() -> Bool {
        if !isPro {
            guard entitlements.status == .free else { return false }
            startTrial()
        }
        if settings.playfulEnabled { startPlayful() } else { update { $0.playfulEnabled = true } }
        return true
    }
    func startPlayful() {
        guard playfulOn else { return }
        loadRewards()
        reconcileRewards()
    }

    func loadRewards() {
        coins = store.walletCoins()
        coinsToday = store.earnedCoins(dayKey: dayKey)
        journeyHours = store.journeyHours()
        inventory = store.inventory()
        showDockIcon()
        badges = store.badges()
        chests = store.chests()
        streak = store.value(StreakState.self, for: "streak", table: "meta") ?? StreakState()
    }

    /// Usual score = median of the last 14 days (quests are sized to the user's own baseline).
    var usualScore: Int {
        let keys = (1...14).map { dayCal.key(dayKey, offsetBy: -$0) }
        let scores = store.summaries(keys: keys).values.compactMap(\.focusScore).sorted()
        return scores.isEmpty ? 70 : scores[scores.count / 2]
    }

    var rewardedBlocksToday: Int {
        blocksToday.filter { b in
            b.rewarded && b.effectiveEnd(now: now).timeIntervalSince(b.start) >= 30 * 60 && b.end != nil
        }.count
    }

    func computeQuests() -> [QuestProgress] {
        QuestLogic.today(dayKey: dayKey).map {
            QuestLogic.progress($0, summary: summary, usualScore: usualScore, rewardedBlocks: rewardedBlocksToday,
                                classifiedToday: classifiedToday, dayClosed: false, firstThirtyClean: firstThirtyClean)
        }
    }

    /// Pays today's entries and settles finished days. Reads summaries only; entries are unique on (day, kind, ref).
    func reconcileRewards() {
        guard playfulOn else { return }
        let nowT = now
        // Today, live (in 10-minute steps by construction).
        let completed = computeQuests().filter(\.done).map { (id: "quest-\($0.id)", coins: $0.template.reward) }
        payDay(dayKey, summary: summary, rewardedBlocks: rewardedBlocksToday, completed: completed, closed: false, at: nowT)
        try? store.recordJourney(dayKey: dayKey, hours: JourneyLogic.distance(productiveSec: summary.productive))

        // Finished days since the last settled day.
        var st = streak
        let since = st.lastProcessedDayKey ?? store.value(String.self, for: "rewardsSince", table: "meta") ?? dayCal.key(dayKey, offsetBy: -1)
        if st.lastProcessedDayKey == nil, store.value(String.self, for: "rewardsSince", table: "meta") == nil {
            try? store.setValue(dayCal.key(dayKey, offsetBy: -1), for: "rewardsSince", table: "meta")
        }
        var cursor = dayCal.key(since, offsetBy: st.lastProcessedDayKey == nil ? 0 : 1)
        var guardCount = 0
        while cursor < dayKey, guardCount < 60 {
            guardCount += 1
            if let s = daySummary(forKey: cursor) {
                let blocks = store.blocks(from: dayCal.interval(forKey: cursor)?.start ?? nowT, to: dayCal.interval(forKey: cursor)?.end ?? nowT)
                    .filter { $0.rewarded && ($0.end ?? $0.start).timeIntervalSince($0.start) >= 30 * 60 }.count
                payDay(cursor, summary: s, rewardedBlocks: blocks, completed: [], closed: true, at: nowT)
                try? store.recordJourney(dayKey: cursor, hours: JourneyLogic.distance(productiveSec: s.productive))
                if s.tracked < 600 { st.apply(.outsideSchedule) }
                else if s.isBalanced { st.apply(.balanced) }
                else if s.tracked >= 1800 { st.apply(.off) }
                else { st.apply(.outsideSchedule) }
            }
            st.lastProcessedDayKey = cursor
            cursor = dayCal.key(cursor, offsetBy: 1)
        }
        if st != streak {
            streak = st
            try? store.setValue(st, for: "streak", table: "meta")
        }
        unlockBadges()
        ensureChests()
        loadRewards()
    }

    private func payDay(_ key: String, summary s: DaySummary, rewardedBlocks: Int, completed: [(id: String, coins: Int)], closed: Bool, at t: Date) {
        let input = RewardInput(dayKey: key, productiveSec: s.productive, distractingInScopeSec: s.distractingInScope, budgetSec: s.budgetSec,
                                stretches45: s.focusStretches45, rewardedBlocks: rewardedBlocks, completedQuests: completed, dayClosed: closed)
        let drafts = RewardsEngine.drafts(for: input, alreadyPaidToday: 0)
        // The cap counts what the ledger already holds for the day, so trim after the fact in order.
        var remaining = max(0, RewardsEngine.dailyCap - store.earnedCoins(dayKey: key))
        var fresh: [LedgerDraft] = []
        let existing = Set(store.ledger(limit: 2000).filter { $0.dayKey == key }.map { "\($0.kind.rawValue)|\($0.ref)" })
        for var d in drafts where !existing.contains("\(d.kind.rawValue)|\(d.ref)") {
            guard remaining > 0 else { break }
            d.coins = min(d.coins, remaining)
            remaining -= d.coins
            fresh.append(d)
        }
        _ = try? store.addLedger(fresh, now: t)
    }

    private func unlockBadges() {
        var ids = Badges.hourBadges(totalHours: store.journeyHours())
        if summary.longestFocus >= 2 * 3600 { ids.append("stretch-2h") }
        if let first = liveSlices.first(where: { $0.category == .productive }), summary.productive >= 3600,
           dayCal.calendar.component(.hour, from: first.start) < 8 { ids.append("early-start") }
        if streak.current >= 7 || streak.best >= 7 { ids.append("balanced-week") }
        let under = store.allSummaries().filter { $0.tracked > 3600 && !$0.overBudget }.count
        if under >= 30 { ids.append("thirty-under") }
        let kinds = Set(store.blocks(from: .distantPast, to: .distantFuture).compactMap(\.templateID))
        if kinds.count >= 5 { ids.append("block-variety") }
        let new = ids.filter { badges[$0] == nil }
        if !new.isEmpty { try? store.unlockBadges(new, now: now) }
    }

    private func ensureChests() {
        let pos = JourneyLogic.position(totalHours: store.journeyHours())
        for i in stride(from: 1, through: pos.chestsEarned, by: 1) {
            try? store.ensureChest(source: "journey-\(i)", tier: i % 4 == 0 ? .large : (i % 2 == 0 ? .medium : .small), now: now)
        }
        // Free weekly chest: the tier follows last week's balanced days.
        let cal = dayCal.calendar
        if let lastWeek = cal.dateInterval(of: .weekOfYear, for: now.addingTimeInterval(-7 * 86_400)) {
            let keys = dayCal.keys(from: lastWeek.start, to: lastWeek.end.addingTimeInterval(-1))
            let balanced = store.summaries(keys: keys).values.filter(\.isBalanced).count
            if balanced > 0 {
                let year = cal.component(.yearForWeekOfYear, from: lastWeek.start), week = cal.component(.weekOfYear, from: lastWeek.start)
                try? store.ensureChest(source: "week-\(year)-\(week)", tier: ChestTier.forBalancedDays(balanced), now: now)
            }
        }
    }

    // MARK: Shop and wardrobe (G5)

    func owns(_ id: String) -> Bool { inventory[id] != nil }
    func equipped(_ id: String) -> Bool { (inventory[id] ?? nil) != nil }
    func equippedItem(slot: String) -> ShopItem? {
        inventory.first { $0.value == slot }.flatMap { Shop.item($0.key) }
    }

    /// The original icon comes back when the playful layer is off.
    func showDockIcon() { DockIcon.show(playfulOn ? equippedItem(slot: "icon")?.id : nil) }

    func buy(_ item: ShopItem) -> Bool {
        guard !owns(item.id), coins >= item.price else { return false }
        _ = try? store.addLedger([LedgerDraft(dayKey: dayKey, kind: .purchase, ref: item.id, coins: -item.price)], now: now)
        try? store.addItem(item.id, now: now)
        loadRewards()
        return true
    }

    func toggleEquip(_ item: ShopItem) {
        guard owns(item.id) else { return }
        if equipped(item.id) { try? store.unequip(item.id) } else { try? store.equip(item.id, slot: item.slot) }
        loadRewards()
    }

    /// Opening a chest. Odds are shown first; nothing here costs real money (G4).
    func openChest(_ chest: Store.ChestRow) -> ChestResult {
        let odds = Shop.chestOdds(tier: chest.tier)
        var roll = Int.random(in: 0..<100)
        var bucket = odds.last!.label
        for o in odds { if roll < o.percent { bucket = o.label; break }; roll -= o.percent }
        func inBucket(_ i: ShopItem) -> Bool {
            switch bucket {
            case "Backdrop": i.category == .backdrop
            case "Outfit": i.category == .outfit && i.price > 120
            default: i.category == .outfit && i.price <= 120
            }
        }
        let pool = Shop.items.filter { inBucket($0) && !owns($0.id) }
        let fallback = Shop.items.filter { [.outfit, .backdrop].contains($0.category) && !owns($0.id) }
        if let item = (pool.isEmpty ? fallback : pool).randomElement() {
            try? store.addItem(item.id, now: now)
            try? store.openChest(id: chest.id, item: item.id, now: now)
            loadRewards()
            return ChestResult(item: item, coins: 0)
        }
        _ = try? store.addLedger([LedgerDraft(dayKey: dayKey, kind: .chest, ref: "chest-\(chest.id)", coins: 30)], now: now)
        try? store.openChest(id: chest.id, item: "coins", now: now)
        loadRewards()
        return ChestResult(item: nil, coins: 30)
    }

    var ledgerRows: [Store.LedgerRow] { store.ledger() }
    var unopenedChests: [Store.ChestRow] { chests.filter { $0.opened == nil } }
    var lastFinds: [ShopItem] {
        chests.filter { $0.opened != nil }.suffix(5).compactMap { $0.itemID.flatMap(Shop.item) }.reversed()
    }
}
