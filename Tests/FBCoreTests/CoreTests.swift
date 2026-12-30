import XCTest
@testable import FBCore

final class ClassifierTests: XCTestCase {
    func testDefaultsAndRoleTemplates() {
        XCTAssertEqual(Classifier().classify(bundleID: "com.apple.dt.Xcode", host: nil).category, .productive)
        XCTAssertEqual(Classifier().classify(bundleID: "com.valvesoftware.steam", host: nil).category, .distracting)
        XCTAssertEqual(Classifier().classify(bundleID: "com.apple.finder", host: nil).category, .neutral)
        XCTAssertEqual(Classifier(role: .generic).classify(bundleID: "com.google.Chrome", host: "youtube.com").category, .distracting)
        XCTAssertEqual(Classifier(role: .student).classify(bundleID: "com.google.Chrome", host: "youtube.com").category, .neutral)
        XCTAssertEqual(Classifier(role: .developer).classify(bundleID: "com.google.Chrome", host: "m.youtube.com").category, .distracting)
    }
    func testUserRuleBeatsDefaultAndUnknownIsNeutralUnclassified() {
        let c = Classifier(rules: [.init(kind: .host, pattern: "reddit.com", category: .productive)])
        XCTAssertEqual(c.classify(bundleID: "com.google.Chrome", host: "old.reddit.com").category, .productive)
        let u = Classifier().classify(bundleID: "com.example.unknown", host: nil)
        XCTAssertEqual(u.category, .neutral)
        XCTAssertEqual(u.source, .unclassified)
        XCTAssertEqual(Classifier().classify(bundleID: "com.google.Chrome", host: nil).source, .browserFallback)
    }
}

final class AccountantTests: XCTestCase {
    func ctx(blocks: [BlockWindow] = [], meetings: [BlockWindow] = [], pauses: [DateInterval] = [],
             overrides: [WorkOverride] = [], excluded: Set<String> = []) -> AccountingContext {
        AccountingContext(classifier: Classifier(), excludedBundleIDs: excluded, pauses: pauses, blocks: blocks,
                          meetings: meetings, overrides: overrides, dayCalendar: T.dc)
    }
    func testPlainSpanIsClassifiedOnce() {
        let s = Accountant.slices(for: RawSpan(start: T.at(9), end: T.at(10), bundleID: "com.apple.dt.Xcode"), context: ctx())
        XCTAssertEqual(s.count, 1)
        XCTAssertEqual(s[0].category, .productive)
        XCTAssertEqual(s[0].duration, 3600)
    }
    func testBlockOverridesAndFlagsMacUse() {
        let block = BlockWindow(interval: DateInterval(start: T.at(9, 30), end: T.at(10)), name: "Gym", category: .offline)
        let s = Accountant.slices(for: RawSpan(start: T.at(9), end: T.at(10), bundleID: "com.valvesoftware.steam"), context: ctx(blocks: [block]))
        XCTAssertEqual(s.map(\.category), [.distracting, .offline])
        XCTAssertEqual(s[1].flaggedMacUsed, true)
        XCTAssertEqual(s[1].blockName, "Gym")
    }
    func testPauseAndExclusionDropTime() {
        let pause = DateInterval(start: T.at(9, 10), end: T.at(9, 20))
        let s = Accountant.slices(for: RawSpan(start: T.at(9), end: T.at(9, 30), bundleID: "com.apple.dt.Xcode"), context: ctx(pauses: [pause]))
        XCTAssertEqual(s.reduce(0) { $0 + $1.duration }, 20 * 60)
        let e = Accountant.slices(for: RawSpan(start: T.at(9), end: T.at(9, 30), bundleID: "com.agilebits.onepassword7"), context: ctx(excluded: ["com.agilebits.onepassword7"]))
        XCTAssertTrue(e.isEmpty)
    }
    func testMeetingIsNeutralAndWorkOverrideIsProductive() {
        let meeting = BlockWindow(interval: DateInterval(start: T.at(14), end: T.at(15)), name: "Meeting", category: .neutral)
        let m = Accountant.slices(for: RawSpan(start: T.at(14), end: T.at(14, 30), bundleID: "com.valvesoftware.steam"), context: ctx(meetings: [meeting]))
        XCTAssertEqual(m.first?.category, .neutral)
        let ov = WorkOverride(interval: DateInterval(start: T.at(9), end: T.at(10)), itemKey: "youtube.com")
        let o = Accountant.slices(for: RawSpan(start: T.at(9), end: T.at(9, 30), bundleID: "com.google.Chrome", host: "youtube.com"), context: ctx(overrides: [ov]))
        XCTAssertEqual(o.first?.category, .productive)
    }
    func testSpanCrossingDayBoundaryIsSplit() {
        // Day starts 04:00. A span from 03:30 to 04:30 splits at 04:00.
        let s = Accountant.slices(for: RawSpan(start: T.at(3, 30), end: T.at(4, 30), bundleID: "com.apple.dt.Xcode"), context: ctx())
        XCTAssertEqual(s.count, 2)
        XCTAssertNotEqual(T.dc.dayKey(for: s[0].start), T.dc.dayKey(for: s[1].start))
    }
}

final class AggregatorTests: XCTestCase {
    func testAppendixBFocusScoreExample() {
        // Productive 4h30, Distracting 1h30 -> 75. Neutral and offline are excluded.
        XCTAssertEqual(Aggregator.focusScore(productive: 270 * 60, distracting: 90 * 60), 75)
    }
    func testNotEnoughDataBelowTenMinutes() {
        XCTAssertNil(Aggregator.focusScore(productive: 5 * 60, distracting: 4 * 60))
        XCTAssertNotNil(Aggregator.focusScore(productive: 6 * 60, distracting: 4 * 60))
    }
    func testShortGapsDoNotBreakAFocusStretch() {
        let s = [T.slice(T.at(9), T.at(9, 30), .productive),
                 T.slice(T.at(9, 30), T.at(9, 30).addingTimeInterval(45), .distracting),
                 T.slice(T.at(9, 30).addingTimeInterval(45), T.at(10, 20), .productive),
                 T.slice(T.at(10, 20), T.at(10, 25), .distracting),
                 T.slice(T.at(10, 25), T.at(10, 40), .productive)]
        let st = Aggregator.focusStretches(s)
        XCTAssertEqual(st.count, 2)
        XCTAssertEqual(st[0].duration, 80 * 60, accuracy: 1)
    }
    func testWorkHoursScopeIgnoresEveningDistraction() {
        let s = [T.slice(T.at(16, 50), T.at(17, 50), .distracting)]
        let inScope = Aggregator.distractingInScope(s, scope: .workHours, workHours: WorkHours(startMinute: 9 * 60, endMinute: 17 * 60 + 30), dayCalendar: T.dc)
        XCTAssertEqual(inScope, 40 * 60, accuracy: 1)
        XCTAssertEqual(Aggregator.distractingInScope(s, scope: .allDay, workHours: WorkHours(), dayCalendar: T.dc), 3600, accuracy: 1)
    }
    func testSummaryTopItemsAndBalancedDay() {
        let s = [T.slice(T.at(9), T.at(12), .productive, bundle: "com.apple.dt.Xcode"),
                 T.slice(T.at(12), T.at(12, 30), .distracting, bundle: "com.google.Chrome", host: "youtube.com")]
        let sum = Aggregator.summarize(dayKey: "2026-11-04", slices: s, budgetMin: 60, scope: .allDay, workHours: WorkHours(), dayCalendar: T.dc)
        XCTAssertEqual(sum.focusScore, 86)
        XCTAssertEqual(sum.topItems.first?.key, "com.apple.dt.Xcode")
        XCTAssertTrue(sum.isBalanced)
    }
}

final class BudgetTests: XCTestCase {
    func testStatesAndThresholds() {
        XCTAssertEqual(BudgetEngine.state(budgetMin: 60, usedSec: 10 * 60).level, .healthy)
        XCTAssertEqual(BudgetEngine.state(budgetMin: 60, usedSec: 49 * 60).level, .warning)
        let over = BudgetEngine.state(budgetMin: 60, usedSec: 72 * 60)
        XCTAssertEqual(over.level, .exceeded)
        XCTAssertEqual(over.remainingSec, 0)
        XCTAssertEqual(over.overBySec, 12 * 60)
        XCTAssertEqual(BudgetEngine.crossed(from: 0.45, to: 0.85), [.fifty, .eighty])
    }
    func testMeetingAwareBudgetAppendixE() {
        // base 60, 8 h work, 5 h meetings -> 22.5 -> floor 30.
        XCTAssertEqual(BudgetEngine.meetingAwareBudget(baseMin: 60, workMinutes: 480, meetingMinutes: 300), 30)
        XCTAssertEqual(BudgetEngine.meetingAwareBudget(baseMin: 60, workMinutes: 480, meetingMinutes: 60), 55)
    }
}

final class CoachTests: XCTestCase {
    func ctx(_ now: Date, front: String? = "youtube.com", cat: ActivityCategory? = .distracting, used: Double = 28 * 60,
             level: NudgeLevel = .gentle, suppressed: Bool = false, meeting: UpcomingMeeting? = nil) -> CoachContext {
        CoachContext(now: now, dayKey: "2026-11-04", productiveMode: true, suppressed: suppressed, frontKey: front, frontCategory: cat,
                     budget: BudgetEngine.state(budgetMin: 60, usedSec: used), level: level, upcomingMeeting: meeting)
    }
    func testBannerAfterGraceDelayThenCooldown() {
        var c = Coach()
        let t0 = T.at(14, 20)
        XCTAssertTrue(c.tick(ctx(t0)).isEmpty)
        XCTAssertTrue(c.tick(ctx(t0.addingTimeInterval(14))).isEmpty)
        XCTAssertEqual(c.tick(ctx(t0.addingTimeInterval(15))), [.banner(kind: .drift(minutesLeft: 32), itemKey: "youtube.com")])
        // Same watch: no second banner. Leaving and returning inside five minutes: still quiet.
        XCTAssertTrue(c.tick(ctx(t0.addingTimeInterval(40))).isEmpty)
        _ = c.tick(ctx(t0.addingTimeInterval(60), front: "xcode", cat: .productive))
        _ = c.tick(ctx(t0.addingTimeInterval(120)))
        XCTAssertTrue(c.tick(ctx(t0.addingTimeInterval(150))).isEmpty)
        // After the five-minute cooldown it can fire again.
        _ = c.tick(ctx(t0.addingTimeInterval(400), front: "xcode", cat: .productive))
        _ = c.tick(ctx(t0.addingTimeInterval(410)))
        XCTAssertFalse(c.tick(ctx(t0.addingTimeInterval(430))).isEmpty)
    }
    func testSuppressionAndProductiveModeOff() {
        var c = Coach()
        let t0 = T.at(14)
        _ = c.tick(ctx(t0, suppressed: true))
        XCTAssertTrue(c.tick(ctx(t0.addingTimeInterval(60), suppressed: true)).isEmpty)
    }
    func testThresholdNotificationsAndReminderCardOnce() {
        var c = Coach()
        let t0 = T.at(11)
        XCTAssertEqual(c.tick(ctx(t0, front: nil, cat: nil, used: 31 * 60)), [.notify(.fifty)])
        XCTAssertEqual(c.tick(ctx(t0.addingTimeInterval(1), front: nil, cat: nil, used: 49 * 60)), [.notify(.eighty)])
        XCTAssertEqual(c.tick(ctx(t0.addingTimeInterval(2), front: nil, cat: nil, used: 60 * 60)), [.notify(.hundred), .reminderCard])
        XCTAssertTrue(c.tick(ctx(t0.addingTimeInterval(3), front: nil, cat: nil, used: 61 * 60)).isEmpty)
    }
    func testFirmReturnsEveryTwoMinutesStrictHides() {
        var firm = Coach()
        let t0 = T.at(15)
        _ = firm.tick(ctx(t0, front: nil, cat: nil, used: 60 * 60, level: .firm))   // card shown
        _ = firm.tick(ctx(t0.addingTimeInterval(10), used: 61 * 60, level: .firm))
        XCTAssertTrue(firm.tick(ctx(t0.addingTimeInterval(100), used: 62 * 60, level: .firm)).contains(.reminderCard) == false)
        XCTAssertTrue(firm.tick(ctx(t0.addingTimeInterval(125), used: 62 * 60, level: .firm)).contains(.reminderCard))
        var strict = Coach()
        _ = strict.tick(ctx(t0, front: nil, cat: nil, used: 60 * 60, level: .strict))
        XCTAssertEqual(strict.tick(ctx(t0.addingTimeInterval(5), used: 61 * 60, level: .strict)), [.hideApp(itemKey: "youtube.com")])
    }
    func testMeetingHeadsUpOncePerEvent() {
        var c = Coach()
        let t0 = T.at(14, 20)
        let m = UpcomingMeeting(id: "evt1", title: "Design review", start: T.at(14, 30))
        _ = c.tick(ctx(t0, meeting: m))
        let out = c.tick(ctx(t0.addingTimeInterval(15), meeting: m))
        XCTAssertEqual(out, [.banner(kind: .meeting(title: "Design review", minutes: 10), itemKey: "youtube.com")])
        // Later watch on the same event shows the normal drift wording.
        _ = c.tick(ctx(t0.addingTimeInterval(60), front: "xcode", cat: .productive))
        _ = c.tick(ctx(t0.addingTimeInterval(400), meeting: m))
        let again = c.tick(ctx(t0.addingTimeInterval(420), meeting: m))
        XCTAssertEqual(again, [.banner(kind: .drift(minutesLeft: 32), itemKey: "youtube.com")])
    }
}

final class PlanTests: XCTestCase {
    func ev(_ id: String, _ a: Date, _ b: Date, _ av: PlanEvent.Availability = .busy, declined: Bool = false, allDay: Bool = false) -> PlanEvent {
        PlanEvent(id: id, title: id, start: a, end: b, isAllDay: allDay, availability: av, declined: declined, attendeeCount: 1)
    }
    func testFiftyMinuteWindowSuggestedAndFortyIsNot() {
        let events = [ev("a", T.at(9), T.at(10)), ev("b", T.at(11), T.at(12))]
        let w = PlanLogic.suggestions(events: events, workStart: T.at(9), workEnd: T.at(12), rules: PlanRules())
        XCTAssertEqual(w.count, 1)
        XCTAssertEqual(w[0].start, T.at(10, 5))
        XCTAssertEqual(w[0].end, T.at(10, 55))
        // A 40-minute gap (10:00 to 10:40) minus buffers is 30 minutes: no suggestion.
        let tight = [ev("a", T.at(9), T.at(10)), ev("b", T.at(10, 40), T.at(12))]
        XCTAssertTrue(PlanLogic.suggestions(events: tight, workStart: T.at(9), workEnd: T.at(12), rules: PlanRules()).isEmpty)
    }
    func testFreeDeclinedAndAllDayDoNotRemoveWindows() {
        let events = [ev("free", T.at(10), T.at(11), .free), ev("declined", T.at(11), T.at(12), declined: true),
                      ev("allday", T.at(9), T.at(17), allDay: true)]
        let w = PlanLogic.suggestions(events: events, workStart: T.at(9), workEnd: T.at(12), rules: PlanRules())
        XCTAssertEqual(w.count, 1)
        XCTAssertEqual(w[0].length, 3 * 3600)
    }
    func testLongGapSplitsAtThreeHoursAndMaxThreeShown() {
        let w = PlanLogic.suggestions(events: [], workStart: T.at(8), workEnd: T.at(20), rules: PlanRules())
        XCTAssertEqual(w.count, 3)
        XCTAssertTrue(w.allSatisfy { $0.length <= 3 * 3600 })
    }
    func testOverlappingEventsMerge() {
        let m = PlanLogic.busyStretches([ev("a", T.at(9), T.at(10, 30)), ev("b", T.at(10), T.at(11))], rules: PlanRules())
        XCTAssertEqual(m.count, 1)
        XCTAssertEqual(m[0].end, T.at(11))
    }
    func testAcceptedWindowIsShortenedWhenAnEventArrives() {
        let w = FocusWindow(start: T.at(10, 5), end: T.at(10, 55), state: .accepted)
        let clipped = PlanLogic.clip(w, events: [ev("new", T.at(10, 40), T.at(11))], rules: PlanRules())
        XCTAssertEqual(clipped?.start, T.at(10, 5))
        XCTAssertEqual(clipped?.end, T.at(10, 35))
    }
    func testProtectedTimeCountsProductiveInsideAcceptedWindowsOnly() {
        let w = [FocusWindow(start: T.at(10), end: T.at(12), state: .accepted), FocusWindow(start: T.at(13), end: T.at(14), state: .suggested)]
        let s = [T.slice(T.at(10), T.at(11), .productive), T.slice(T.at(11), T.at(11, 30), .distracting),
                 T.slice(T.at(13), T.at(14), .productive)]
        let r = PlanLogic.protectedTime(windows: w, slices: s, now: T.at(12))
        XCTAssertEqual(r.protected, 3600, accuracy: 1)
        XCTAssertEqual(r.elapsed, 7200, accuracy: 1)
    }
    func testMeetingDetectionAndKeywordRules() {
        XCTAssertTrue(PlanEvent(id: "x", title: "x", start: T.at(9), end: T.at(10), attendeeCount: 2).isMeeting)
        XCTAssertTrue(PlanEvent(id: "x", title: "x", start: T.at(9), end: T.at(10), hasVideoLink: true).isMeeting)
        XCTAssertFalse(PlanEvent(id: "x", title: "x", start: T.at(9), end: T.at(10)).isMeeting)
        let rule = PlanLogic.matchingRule(title: "Gym with Sam", rules: [CalendarRule(keyword: "gym", templateID: "gym")])
        XCTAssertEqual(rule?.templateID, "gym")
    }
    func testReminderSuggestionOrder() {
        let now = T.at(10)
        let items = [ReminderItem(id: "flag", title: "f", listName: "W", due: nil, flagged: true),
                     ReminderItem(id: "today", title: "t", listName: "W", due: T.at(15)),
                     ReminderItem(id: "over", title: "o", listName: "W", due: T.at(9, day: 2)),
                     ReminderItem(id: "none", title: "n", listName: "W", due: nil)]
        XCTAssertEqual(ReminderItem.suggestions(items, now: now, calendar: T.cal).map(\.id), ["over", "today", "flag"])
    }
}

final class RewardsTests: XCTestCase {
    func input(prodH: Double, dist: Double = 0, closed: Bool = true, stretches: Int = 0, blocks: Int = 0) -> RewardInput {
        RewardInput(dayKey: "2026-11-04", productiveSec: prodH * 3600, distractingInScopeSec: dist * 60, budgetSec: 3600,
                    stretches45: stretches, rewardedBlocks: blocks, dayClosed: closed)
    }
    func testNineProductiveHoursPay48FocusCoinsNot54() {
        let d = RewardsEngine.drafts(for: input(prodH: 9, closed: false))
        XCTAssertEqual(d.filter { $0.kind == .focus }.reduce(0) { $0 + $1.coins }, 48)
    }
    func testNoUnderBudgetBonusWhenOverBudget() {
        let d = RewardsEngine.drafts(for: input(prodH: 4, dist: 70))
        XCTAssertFalse(d.contains { $0.kind == .underBudget })
        XCTAssertTrue(RewardsEngine.drafts(for: input(prodH: 4, dist: 40)).contains { $0.kind == .underBudget })
    }
    func testDailyCapOf100() {
        let d = RewardsEngine.drafts(for: input(prodH: 8, stretches: 3, blocks: 2))
        XCTAssertLessThanOrEqual(d.reduce(0) { $0 + $1.coins }, 100)
        XCTAssertEqual(RewardsEngine.drafts(for: input(prodH: 8), alreadyPaidToday: 100).count, 0)
    }
    func testNothingForOpeningTheApp() {
        XCTAssertTrue(RewardsEngine.drafts(for: input(prodH: 0, closed: false)).isEmpty)
    }
    func testRestTokenKeepsStreakOnAnOffDay() {
        var s = StreakState(); s.restTokens = 1
        for _ in 0..<3 { s.apply(.balanced) }
        s.apply(.off)
        XCTAssertEqual(s.current, 3)
        XCTAssertEqual(s.restTokens, 0)
        s.apply(.outsideSchedule)
        XCTAssertEqual(s.current, 3)
        s.apply(.off)
        XCTAssertEqual(s.current, 0)
        XCTAssertEqual(s.best, 3)
    }
    func testTokenEveryWeekCappedAtTwo() {
        var s = StreakState()
        for _ in 0..<21 { s.apply(.balanced) }
        XCTAssertEqual(s.restTokens, 2)
    }
    func testJourneyDistanceAndChests() {
        XCTAssertEqual(JourneyLogic.distance(productiveSec: 9 * 3600), 8)
        let p = JourneyLogic.position(totalHours: 58)
        XCTAssertEqual(p.regionIndex, 1)
        XCTAssertEqual(p.hoursIntoRegion, 18, accuracy: 0.001)
        XCTAssertEqual(p.hoursToNextChest, 2, accuracy: 0.001)
    }
}

final class EntitlementTests: XCTestCase {
    func testTrialStartsOnFirstUseAndCountsDown() {
        var t = TrialState()
        XCTAssertEqual(EntitlementLogic.status(trial: t, purchased: false), .free)
        t = EntitlementLogic.start(t, now: T.at(9))
        XCTAssertEqual(EntitlementLogic.status(trial: t, purchased: false), .trial(daysLeft: 14))
        t = EntitlementLogic.advance(t, now: T.at(9, day: 9))
        XCTAssertEqual(EntitlementLogic.status(trial: t, purchased: false), .trial(daysLeft: 9))
    }
    func testClockMovedBackDoesNotAddDays() {
        var t = EntitlementLogic.start(TrialState(), now: T.at(9, day: 10))
        t = EntitlementLogic.advance(t, now: T.at(9, day: 12))
        let before = EntitlementLogic.status(trial: t, purchased: false)
        t = EntitlementLogic.advance(t, now: T.at(9, day: 4))          // clock moved back
        XCTAssertEqual(EntitlementLogic.status(trial: t, purchased: false), before)
        t = EntitlementLogic.advance(t, now: T.at(9, day: 11))         // still behind what we have seen
        XCTAssertEqual(EntitlementLogic.status(trial: t, purchased: false), before)
    }
    func testEndedTrialLocksAndPurchaseUnlocks() {
        var t = EntitlementLogic.start(TrialState(), now: T.at(9, day: 1))
        t = EntitlementLogic.advance(t, now: T.at(9, day: 1, month: 12))
        XCTAssertEqual(EntitlementLogic.status(trial: t, purchased: false), .trialEnded)
        XCTAssertFalse(EntitlementLogic.isProUnlocked(trial: t, purchased: false))
        XCTAssertTrue(EntitlementLogic.isProUnlocked(trial: t, purchased: true))
    }
}

final class FormatTests: XCTestCase {
    func testDurationFormats() {
        XCTAssertEqual(FBFormat.short(45), "45 s")
        XCTAssertEqual(FBFormat.short(32 * 60), "32 min")
        XCTAssertEqual(FBFormat.short(125 * 60), "2 h 05 min")
        XCTAssertEqual(FBFormat.spoken(125 * 60), "2 hours 5 minutes")
    }
    func testDayKeyUsesFourAmBoundary() {
        XCTAssertEqual(T.dc.dayKey(for: T.at(3, 30)), "2026-11-03")
        XCTAssertEqual(T.dc.dayKey(for: T.at(4, 0)), "2026-11-04")
        XCTAssertEqual(T.dc.key("2026-11-04", offsetBy: -1), "2026-11-03")
    }
}
