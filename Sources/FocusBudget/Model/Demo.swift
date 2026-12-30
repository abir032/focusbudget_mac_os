import Foundation
import FBCore
import FBStore

/// `--demo`: a recorded day for screenshots and review. Uses the numbers from the design canvas
/// (productive 4h 57m, distracting 49m, lunch block 1h 05m, neutral 36m, as of 15:42), a separate database
/// and a fixed "now", so every screen can be seen without waiting a day.
enum DemoSeeder {
    /// Every run has its own folder, so demos can run at the same time.
    static let storeURL: URL = FileManager.default.temporaryDirectory
        .appendingPathComponent("FocusBudgetDemo-\(ProcessInfo.processInfo.processIdentifier)").appendingPathComponent("demo.sqlite")

    static func prepare() throws -> (Store, OffsetClock, Date) {
        try? FileManager.default.removeItem(at: storeURL.deletingLastPathComponent())
        let store = try Store(url: storeURL)
        let real = Date()
        let cal = Calendar.current
        let target = cal.date(bySettingHour: 15, minute: 42, second: 0, of: real)!
        let clock = OffsetClock(offset: target.timeIntervalSince(real))
        let now = clock.now()
        seed(store: store, now: now, cal: cal)
        return (store, clock, now)
    }

    private static func at(_ day: Date, _ h: Int, _ m: Int, _ cal: Calendar) -> Date {
        cal.date(bySettingHour: h, minute: m, second: 0, of: day)!
    }

    static func seed(store: Store, now: Date, cal: Calendar) {
        let dc = DayCalendar(calendar: cal, startHour: 4)
        var s = AppSettings()
        s.onboardingDone = true
        s.role = .developer
        s.playfulEnabled = true
        s.crewOn = true
        s.crewLook = CrewMember.mina.look
        s.calendarEnabled = true
        s.remindersEnabled = true
        s.calendarIDs = ["demo-work", "demo-personal"]
        s.listIDs = ["demo-list"]
        s.websiteTracking = true
        s.menuBarShowsText = true
        s.workHours = WorkHours(startMinute: 9 * 60, endMinute: 17 * 60 + 30)
        store.saveSettings(s)
        try? store.saveCalendarRules([CalendarRule(keyword: "Gym", templateID: "gym"), CalendarRule(keyword: "Lunch", templateID: "lunch")])

        // Today, from the design canvas.
        let ch = "com.google.Chrome"
        func p(_ a: (Int, Int), _ b: (Int, Int), _ bundle: String, _ host: String? = nil, _ c: ActivityCategory, block: String? = nil) -> TimeSlice {
            TimeSlice(start: at(now, a.0, a.1, cal), end: at(now, b.0, b.1, cal), bundleID: bundle, host: host, category: c, blockName: block)
        }
        let today: [TimeSlice] = [
            p((8, 12), (9, 40), "com.apple.dt.Xcode", nil, .productive),
            p((9, 40), (9, 52), "com.tinyspeck.slackmacgap", nil, .neutral),
            p((9, 52), (10, 31), "com.figma.Desktop", nil, .productive),
            p((10, 31), (10, 44), ch, "youtube.com", .distracting),
            p((10, 44), (11, 42), "com.microsoft.VSCodeInsiders", nil, .productive),
            p((11, 42), (11, 50), "notion.id", nil, .productive),
            p((11, 50), (12, 2), "com.apple.MobileSMS", nil, .neutral),
            p((12, 2), (13, 7), "fb.block", nil, .offline, block: "Lunch"),
            p((13, 10), (13, 42), "com.figma.Desktop", nil, .productive),
            p((13, 42), (14, 5), "notion.id", nil, .productive),
            p((14, 5), (14, 22), ch, "reddit.com", .distracting),
            p((14, 22), (14, 34), "com.tinyspeck.slackmacgap", nil, .neutral),
            p((14, 34), (14, 49), ch, "youtube.com", .distracting),
            p((14, 49), (14, 53), ch, "reddit.com", .distracting),
            p((14, 53), (15, 28), "com.apple.dt.Xcode", nil, .productive),
            p((15, 28), (15, 42), "notion.id", nil, .productive)
        ]
        try? store.append(today)

        // The 20 days before, shaped like the design's week: heavy Tuesday and Friday, quiet weekend.
        let pattern: [(prod: Double, dist: Int)] = [(5.2, 38), (6.1, 72), (4.4, 55), (5.8, 44), (3.9, 81), (1.2, 25), (0.4, 18)]
        for back in 1...20 {
            guard let day = cal.date(byAdding: .day, value: -back, to: now) else { continue }
            let wd = (cal.component(.weekday, from: day) + 5) % 7           // Monday = 0
            let pat = pattern[wd]
            var cursor = at(day, 8, 40, cal)
            var out: [TimeSlice] = []
            let prodTotal = pat.prod * 3600 * (1 + Double((back * 7) % 5 - 2) * 0.04)
            let apps = ["com.apple.dt.Xcode", "com.figma.Desktop", "com.microsoft.VSCodeInsiders", "notion.id"]
            var remainingProd = prodTotal, remainingDist = Double(pat.dist) * 60
            var i = 0
            while remainingProd > 60 {
                let chunk = min(remainingProd, Double(40 + (i * 13 + back * 5) % 60) * 60)
                out.append(TimeSlice(start: cursor, end: cursor.addingTimeInterval(chunk), bundleID: apps[(i + back) % 4], category: .productive))
                cursor = cursor.addingTimeInterval(chunk)
                remainingProd -= chunk
                if remainingDist > 60 {
                    let d = min(remainingDist, Double(8 + (i * 7) % 15) * 60)
                    let site = (i + back) % 3 == 0 ? "reddit.com" : "youtube.com"
                    out.append(TimeSlice(start: cursor, end: cursor.addingTimeInterval(d), bundleID: ch, host: site, category: .distracting))
                    cursor = cursor.addingTimeInterval(d)
                    remainingDist -= d
                }
                out.append(TimeSlice(start: cursor, end: cursor.addingTimeInterval(600), bundleID: "com.tinyspeck.slackmacgap", category: .neutral))
                cursor = cursor.addingTimeInterval(600)
                i += 1
            }
            if remainingDist > 60 {
                out.append(TimeSlice(start: cursor, end: cursor.addingTimeInterval(remainingDist), bundleID: ch, host: "youtube.com", category: .distracting))
            }
            if back == 1 { out.append(TimeSlice(start: at(day, 16, 0, cal), end: at(day, 16, 6, cal), bundleID: "org.example.NewTool", category: .neutral)) }
            try? store.append(out)
            let key = dc.dayKey(for: day)
            let budget = s.budgetMinutes(on: day, calendar: cal)
            try? store.upsert(Aggregator.summarize(dayKey: key, slices: out, budgetMin: budget, scope: .workHours, workHours: s.workHours, dayCalendar: dc))
        }

        // Rewards: a wallet of 412 after purchases, a streak of 4 (best 9), two items owned and one worn.
        let todayKey = dc.dayKey(for: now)
        let yesterday = dc.key(todayKey, offsetBy: -1)
        var streak = StreakState()
        streak.current = 4; streak.best = 9; streak.restTokens = 1; streak.balancedSinceToken = 4; streak.lastProcessedDayKey = yesterday
        try? store.setValue(streak, for: "streak", table: "meta")
        let spent = 120 + 90 + 100
        var entries: [LedgerDraft] = []
        let target = 412 + spent - 44
        for back in 1...14 {
            let key = dc.key(todayKey, offsetBy: -back)
            let share = target / 14 + (back <= target % 14 ? 1 : 0)
            entries.append(LedgerDraft(dayKey: key, kind: .focus, ref: "focus-seed", coins: share))
        }
        try? store.addLedger(entries, now: now)
        try? store.addLedger([
            LedgerDraft(dayKey: yesterday, kind: .purchase, ref: "knit-hat", coins: -120),
            LedgerDraft(dayKey: yesterday, kind: .purchase, ref: "round-glasses", coins: -90),
            LedgerDraft(dayKey: yesterday, kind: .purchase, ref: "bow-tie", coins: -100)
        ], now: now)
        for id in ["knit-hat", "round-glasses", "bow-tie"] { try? store.addItem(id, now: now) }
        try? store.equip("knit-hat", slot: "head")
        try? store.unlockBadges(["hours-10"], now: now.addingTimeInterval(-30 * 86_400))
        try? store.unlockBadges(["hours-50"], now: now.addingTimeInterval(-2 * 86_400))
        // Fifty-eight hours walked: five chests earned and opened, the next is two hours away.
        let finds = ["bow-tie", "round-glasses", "meadow-flower", "wool-scarf", "knit-hat"]
        for i in 1...5 { try? store.ensureChest(source: "journey-\(i)", tier: .small, now: now.addingTimeInterval(-Double(6 - i) * 5 * 86_400)) }
        for (row, item) in zip(store.chests(), finds) { try? store.openChest(id: row.id, item: item, now: now.addingTimeInterval(-Double(row.id) * 86_400)) }
        _ = try? store.insert(BlockInstance(templateID: "lunch", name: "Lunch", symbol: "fork.knife", category: .offline, rewarded: true,
                                            start: at(now, 12, 2, cal), end: at(now, 13, 7, cal), plannedMin: 65, source: "calendar"))
        try? store.recordJourney(dayKey: dc.key(todayKey, offsetBy: -30), hours: 58 - 4.95)

        // Plan: windows 1 and 3 accepted, a focus list of three.
        try? store.replaceFocusWindows(dayKey: todayKey, windows: [
            FocusWindow(start: at(now, 9, 57, cal), end: at(now, 11, 57, cal), state: .accepted),
            FocusWindow(start: at(now, 14, 39, cal), end: at(now, 15, 55, cal), state: .accepted)
        ])
        try? store.savePlanItems(dayKey: todayKey, items: [
            .init(reminderID: "demo-r1", position: 0, focusSec: 101 * 60, state: "open"),
            .init(reminderID: "demo-r2", position: 1, focusSec: 12 * 60, state: "open"),
            .init(reminderID: "demo-r3", position: 2, focusSec: 0, state: "open")
        ])
        try? store.setValue(["org.example.NewTool"], for: "newApps", table: "meta")
    }
}

extension AppModel {
    func loadDemoPlan() {
        let cal = dayCal.calendar
        func t(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: now)! }
        events = [
            PlanEvent(id: "e1", title: "Team standup", start: t(9, 40), end: t(9, 52), attendeeCount: 5, hasVideoLink: true, calendarID: "demo-work"),
            PlanEvent(id: "e2", title: "Lunch", start: t(12, 2), end: t(13, 7), calendarID: "demo-personal"),
            PlanEvent(id: "e3", title: "Sync with Rafi", start: t(14, 22), end: t(14, 34), attendeeCount: 1, calendarID: "demo-work"),
            PlanEvent(id: "e4", title: "Design review", start: t(16, 0), end: t(17, 0), attendeeCount: 4, hasVideoLink: true, calendarID: "demo-work"),
            PlanEvent(id: "e5", title: "Gym", start: t(18, 0), end: t(19, 30), calendarID: "demo-personal"),
            PlanEvent(id: "e6", title: "Q4 launch readiness review with finance and legal", start: t(11, 0), end: t(11, 20), availability: .free, attendeeCount: 6, calendarID: "demo-work")
        ]
        demoBaseReminders = [
            ReminderItem(id: "demo-r1", title: "Draft Q4 proposal", listName: "Work", due: t(17, 0)),
            ReminderItem(id: "demo-r2", title: "Review Rafi's pull request", listName: "Work", due: t(17, 0)),
            ReminderItem(id: "demo-r3", title: "Reply to Harborline about the renewal licence terms, seat count and the invoice dates", listName: "Work",
                         due: cal.date(byAdding: .day, value: -1, to: t(9, 0))),
            ReminderItem(id: "demo-r4", title: "Book travel for the Lisbon offsite", listName: "Work", due: nil, flagged: true),
            ReminderItem(id: "demo-r5", title: "Update the onboarding checklist", listName: "Work", due: t(18, 0))
        ]
        reminders = demoBaseReminders
        planLoaded = true
        recomputePlan()
    }

    func demoReminder(_ id: String) -> ReminderItem? { (demoBaseReminders + demoExtraReminders).first { $0.id == id } }
}
