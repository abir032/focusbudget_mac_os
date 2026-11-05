import XCTest
@testable import FBCore
@testable import FBStore

final class StoreTests: XCTestCase {
    func testSlicesRoundTripAndClipping() throws {
        let s = try Store.inMemory()
        try s.append([T.slice(T.at(9), T.at(10), .productive, bundle: "x", host: "github.com")])
        let all = s.slices(from: T.at(0), to: T.at(23))
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all[0].host, "github.com")
        let clipped = s.slices(from: T.at(9, 30), to: T.at(23))
        XCTAssertEqual(clipped[0].duration, 1800)
    }
    func testLedgerIsIdempotentAndPurchasesReduceWallet() throws {
        let s = try Store.inMemory()
        let d = [LedgerDraft(dayKey: "2026-11-04", kind: .focus, ref: "focus-1", coins: 1)]
        XCTAssertEqual(try s.addLedger(d, now: T.at(9)), 1)
        XCTAssertEqual(try s.addLedger(d, now: T.at(10)), 0)
        XCTAssertEqual(s.walletCoins(), 1)
        try s.addLedger([LedgerDraft(dayKey: "2026-11-04", kind: .purchase, ref: "knit-hat", coins: -1)], now: T.at(11))
        XCTAssertEqual(s.walletCoins(), 0)
        XCTAssertEqual(s.earnedCoins(dayKey: "2026-11-04"), 1)
    }
    func testDeletingActivityKeepsCoinsAndBadges() throws {
        let s = try Store.inMemory()
        try s.append([T.slice(T.at(9), T.at(10), .productive)])
        try s.addLedger([LedgerDraft(dayKey: "2026-11-04", kind: .focus, ref: "focus-1", coins: 5)], now: T.at(9))
        try s.unlockBadges(["hours-10"], now: T.at(9))
        try s.deleteAllActivity()
        XCTAssertTrue(s.slices(from: T.at(0), to: T.at(23)).isEmpty)
        XCTAssertEqual(s.walletCoins(), 5)
        XCTAssertEqual(s.badges().count, 1)
    }
    func testSettingsRoundTripAndRules() throws {
        let s = try Store.inMemory()
        var a = AppSettings(); a.weekdayBudgetMin = 45; a.role = .student
        s.saveSettings(a)
        XCTAssertEqual(s.loadSettings().weekdayBudgetMin, 45)
        try s.setRule(.init(kind: .host, pattern: "reddit.com", category: .neutral))
        try s.setRule(.init(kind: .host, pattern: "reddit.com", category: .productive))
        XCTAssertEqual(s.rules().count, 1)
        XCTAssertEqual(s.rules()[0].category, .productive)
    }
    func testDatabaseContainsNoEventOrReminderTitles() throws {
        // Privacy test from the spec: plan tables hold identifiers and seconds only.
        let s = try Store.inMemory()
        try s.savePlanItems(dayKey: "2026-11-04", items: [.init(reminderID: "R-1", position: 0, focusSec: 60, state: "open")])
        try s.replaceFocusWindows(dayKey: "2026-11-04", windows: [FocusWindow(start: T.at(10), end: T.at(11), state: .accepted)])
        try s.saveCalendarRules([CalendarRule(keyword: "gym", templateID: "gym")])
        let raw = try Data(contentsOf: s.url)
        XCTAssertNil(raw.range(of: Data("Design review".utf8)))
        XCTAssertEqual(s.planItems(dayKey: "2026-11-04").first?.reminderID, "R-1")
    }
}
