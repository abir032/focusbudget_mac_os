import Foundation
import FBCore
import FBStore

/// `FocusBudget --selftest`: drives the model glue (spans, accounting, blocks, budget, rewards, plan list) with a fake clock and an
/// in-memory store, prints PASS or FAIL lines and exits. It exists because live tracking cannot run on a locked or idle Mac.
@MainActor
enum SelfTest {
    static func run() -> Int32 {
        var failures = 0
        func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
            print("\(ok ? "PASS" : "FAIL")  \(name)\(ok ? "" : "  \(detail())")")
            if !ok { failures += 1 }
        }
        guard let store = try? Store.inMemory() else { print("FAIL  store"); return 1 }
        let cal = Calendar.current
        let clock = FakeClock(cal.date(bySettingHour: 9, minute: 0, second: 0, of: Date())!)
        let model = AppModel(store: store, clock: clock, demo: false, purchases: SimulatedPurchaseProvider(), demoTrialStart: nil)
        func at(_ h: Int, _ m: Int) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: clock.current)! }
        model.update { $0.scope = .allDay; $0.weekdayBudgetMin = 60; $0.weekendBudgetMin = 60; $0.productiveMode = true }

        // Spans become slices, persisted and counted.
        model.spanClosed(RawSpan(start: at(9, 0), end: at(9, 40), bundleID: "com.apple.dt.Xcode"))
        model.spanClosed(RawSpan(start: at(9, 40), end: at(9, 41), bundleID: "com.google.Chrome", host: "youtube.com"))   // 1 s blip? no: 60 s
        model.spanClosed(RawSpan(start: at(9, 41), end: at(9, 52), bundleID: "com.google.Chrome", host: "youtube.com"))
        model.commitHeld()
        clock.current = at(9, 52); model.now = clock.current; model.recompute()
        check("productive time counted", Int(model.summary.productive) == 40 * 60, "\(model.summary.productive)")
        check("distracting time counted", Int(model.summary.distracting) == 12 * 60, "\(model.summary.distracting)")
        check("budget remaining", model.budget.remainingMinutes == 48, "\(model.budget.remainingMinutes)")
        check("stored on disk", store.slices(from: at(0, 0), to: at(23, 59)).count >= 2)

        // A blip under 2 s merges into the previous span.
        model.spanClosed(RawSpan(start: at(9, 52), end: at(9, 55), bundleID: "com.apple.dt.Xcode"))
        model.spanClosed(RawSpan(start: at(9, 55), end: at(9, 55).addingTimeInterval(1), bundleID: "com.apple.finder"))
        model.commitHeld()
        check("blip merged", store.slices(from: at(0, 0), to: at(23, 59)).allSatisfy { $0.bundleID != "com.apple.finder" })

        // Reclassifying with history recalculates.
        model.setRule(ClassificationRule(kind: .host, pattern: "youtube.com", category: .productive), applyToHistory: true)
        check("reclassify history", Int(model.summary.distracting) == 0, "\(model.summary.distracting)")
        model.setRule(ClassificationRule(kind: .host, pattern: "youtube.com", category: .distracting), applyToHistory: true)

        // A 60 minute block: idle time inside it is logged as offline, nudges are suppressed.
        clock.current = at(10, 0); model.now = clock.current
        model.startBlock(BlockTemplate.presets.first { $0.id == "gym" }!, minutes: 60)
        check("block active", model.activeBlock?.name == "Gym")
        clock.current = at(11, 0); model.now = clock.current
        model.tickOnce()   // planned end closes the block and fills the gap
        check("block ended at planned end", model.activeBlock == nil)
        model.fillBlocks(upTo: at(11, 0)); model.recompute()
        check("block time is offline", Int(model.summary.offline) == 3600, "\(model.summary.offline)")

        // Away labelling fills a gap retroactively.
        model.labelAway(AwayPrompt(start: at(11, 10), end: at(11, 40)), template: BlockTemplate.presets.first { $0.id == "lunch" }!, name: nil)
        clock.current = at(12, 0); model.now = clock.current; model.recompute()
        check("away label counted", Int(model.summary.offline) == 3600 + 30 * 60, "\(model.summary.offline)")

        // Pause: nothing recorded while paused.
        model.pause(minutes: 15)
        check("paused", model.isPaused)
        model.resume()

        // Rewards: caps hold and ledger never double-pays.
        model.startTrial()
        model.update { $0.playfulEnabled = true; $0.crewOn = true }
        model.reconcileRewards(); let first = store.walletCoins()
        model.reconcileRewards(); let second = store.walletCoins()
        check("rewards paid once", first == second && first > 0, "\(first) vs \(second)")
        check("daily cap", store.earnedCoins(dayKey: model.dayKey) <= 100)

        // Titles are never stored.
        model.persistSummary()
        let raw = (try? Data(contentsOf: store.url)) ?? Data()
        check("no titles in database", raw.range(of: Data("Design review".utf8)) == nil)

        // An export keeps to the chosen days and can leave out the activities.
        let today = model.dayKey, before = model.dayCal.key(today, offsetBy: -1), whole = model.dayCal.interval(containing: at(9, 0))
        check("export has the chosen day", store.exportDailyCSV(days: today...today).contains(today))
        check("export leaves out other days", !store.exportDailyCSV(days: before...before).contains(today))
        let full = String(decoding: store.exportJSON(from: whole.start, to: whole.end, days: today...today), as: UTF8.self)
        let short = String(decoding: store.exportJSON(from: whole.start, to: whole.end, days: today...today, includeActivities: false), as: UTF8.self)
        check("export can leave out activities", full.contains("com.apple.dt.Xcode") && !short.contains("com.apple.dt.Xcode"))

        // Headphones in a meeting, a bag in any other block.
        model.startBlock(BlockTemplate.presets.first { $0.id == "meeting" }!, minutes: 30)
        check("headphones in a meeting", model.inMeeting && model.wornItems.contains("headphones"))
        model.endBlock()
        model.startBlock(BlockTemplate.presets.first { $0.id == "gym" }!, minutes: 30)
        check("no headphones at the gym", !model.inMeeting && model.crewAlongside == .gesture(.bag))
        model.endBlock()

        // The end of an accepted focus window is said once.
        model.windows = [FocusWindow(start: at(11, 0), end: at(12, 0), state: .accepted)]
        clock.current = at(12, 1); model.now = clock.current
        model.crewMinute(); let said = model.windowEndSaidFor.count
        model.crewMinute()
        // Nothing is said to someone who is away, and this Mac may really be idle or locked now.
        if model.status != .tracking { print("SKIP  focus window end said once: this Mac is \(model.status)") } else { check("focus window end said once", said == 1 && model.windowEndSaidFor.count == 1, "\(said)") }

        // Entitlements: a free install has no Pro until a feature is used.
        var seen = PresenceFacts()
        check("kept on screen", PresencePolicy.stays(seen))
        seen.fullScreen = true; let away = !PresencePolicy.stays(seen); seen.overFullScreen = true
        check("full screen only when allowed", away && PresencePolicy.stays(seen))
        seen.presenting = true
        check("never over a presentation", !PresencePolicy.mayBeSeen(seen))

        // Commands typed to the character
        let facts = CommandFacts(blocks: BlockTemplate.presets + [BlockTemplate(id: "x", name: "Client calls", symbol: "phone", defaultMin: 50)], running: false, paused: false)
        func meaning(_ s: String) -> String {
            switch CommandParser.parse(s, facts).first {
            case .block(let b, let m): "\(b.name) \(m)"
            case .more(let m): "more \(m)"
            case .task(let t): "task \(t)"
            case .open(let o): "open \(o)"
            case .pause(let m): "pause \(m ?? 0)"
            case let c?: "\(c)"
            case nil: "nothing"
            }
        }
        for (text, means) in [("gym for 2 hours", "Gym 120"), ("focus 25", "Focus 25"), ("work 1.5h", "Focus 90"), ("work out", "Gym 90"), ("lunch", "Lunch 60"), ("prayer", "Prayer 15"), ("client calls 40", "Client calls 40"),
                              ("Client calls", "Client calls 50"), ("half an hour walk", "Walk 30"), ("1h 30m reading", "Reading 90"), ("stop", "stop"), ("done", "stop"), ("pause", "pause 0"), ("pause 30", "pause 30"), ("resume", "resume"),
                              ("how much is left", "left"), ("what’s next", "next"), ("add call the bank", "task call the bank"), ("Remind me to buy milk to my list", "task buy milk"), ("10 more minutes", "more 10"), ("add 10 minutes", "more 10"),
                              ("hide", "hide"), ("open week", "open week"), ("gy", "Gym 90"), ("greatest", "nothing"), ("asdf", "nothing"), ("focus 9999", "Focus 25")] {
            check("“\(text)”", meaning(text) == means, meaning(text))
        }

        // Carried out, and taken back
        clock.current = at(12, 30); model.now = clock.current; model.recompute()
        func undo(_ a: CommandAnswer) { _ = a.buttons.first?.act() }
        let offline = model.summary.offline
        check("row says until when", model.commandRows("gym for 2 hours").first.map { $0.detail == "2 hours, until 14:30" } ?? false, model.commandRows("gym for 2 hours").first?.detail ?? "")
        let gym = model.carryOut(model.commandRows("gym for 2 hours")[0].command)
        check("“gym for 2 hours” starts it", model.activeBlock?.plannedMin == 120 && gym.text == "Gym until 14:30.", gym.text)
        let lunch = model.carryOut(model.commandRows("lunch")[0].command)
        undo(lunch); check("undo goes back to the block before", model.activeBlock?.name == "Gym" && model.activeBlock?.end == nil)
        clock.current = at(12, 31); model.now = clock.current; model.fillBlocks(upTo: clock.current)
        undo(gym); model.recompute()
        check("undo leaves nothing", model.activeBlock == nil && model.summary.offline == offline, "\(model.summary.offline) vs \(offline)")
        let more = model.carryOut(.more(10))
        check("more minutes ask first", model.budgetMinToday == 60)
        let added = more.buttons[0].act(); check("more minutes, today only", model.budgetMinToday == 70 && model.settings.weekdayBudgetMin == 60, "\(model.budgetMinToday)")
        undo(added!); check("more minutes taken back", model.budgetMinToday == 60)
        model.update { $0.nudgeLevel = .strict; $0.extensionsPerDay = 1 }
        _ = model.carryOut(.more(10)).buttons[0].act()
        check("Strict keeps its daily limit", model.carryOut(.more(10)).buttons.isEmpty && model.budgetMinToday == 70)
        undo(model.carryOut(.pause(nil))); check("pause taken back", !model.isPaused)
        let stay = model.carryOut(.stay); let stopped = model.settings.crewPace == .never
        undo(stay); check("“stay there”, and taken back", stopped && model.settings.crewPace == .sometimes)
        model.update { $0.crewRange = .errands }
        _ = model.carryOut(.go(.sit)).buttons.first?.act(); check("asks before it stays on screen", model.settings.crewRange == .perch)
        model.update { $0.remindersEnabled = true }
        let task = model.carryOut(.task("call the zebra bank"))
        check("task on today’s list", model.currentTask?.title == "call the zebra bank", task.text)
        model.persistSummary()
        check("typed words are not stored", [store.url.path, store.url.path + "-wal"].allSatisfy { (FileManager.default.contents(atPath: $0) ?? Data()).range(of: Data("zebra".utf8)) == nil })
        undo(task); check("task taken off", model.focusList.isEmpty)

        check("trial started on first Pro use", { if case .trial = model.entitlements.status { true } else { false } }())

        print(failures == 0 ? "ALL CHECKS PASSED" : "\(failures) CHECK(S) FAILED")
        return failures == 0 ? 0 : 1
    }
}
