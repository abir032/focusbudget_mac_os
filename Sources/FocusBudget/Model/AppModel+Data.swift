import Foundation
import AppKit
import FBCore
import FBStore

struct DayData {
    var dayKey: String
    var interval: DateInterval
    var slices: [TimeSlice]
    var summary: DaySummary
    var ribbon: [RibbonSegment]
    var budget: BudgetState
    var isToday: Bool
}

struct WeekData {
    var interval: DateInterval
    var days: [DaySummary]
    var score: Int?
    var previousScore: Int?
    var productive: TimeInterval
    var distracting: TimeInterval
    var daysUnderBudget: Int
    var daysWithData: Int
    var bestDay: DaySummary?
    var longestStretch: TimeInterval
}

struct AppRow: Identifiable, Hashable {
    var key: String
    var bundleID: String
    var host: String?
    var name: String
    var category: ActivityCategory
    var unclassified: Bool
    var today: TimeInterval
    var average7: TimeInterval
    var capMin: Int?
    var id: String { key }
}

extension AppModel {
    // MARK: Days

    /// Summary for a finished or partial day from raw activity, falling back to the stored summary once raw data has aged out.
    func daySummary(forKey key: String) -> DaySummary? {
        if key == dayKey { return summary }
        if let s = computedSummary(forKey: key), !s.isEmpty { return s }
        return store.summaries(keys: [key])[key]
    }

    func computedSummary(forKey key: String) -> DaySummary? {
        guard let interval = dayCal.interval(forKey: key) else { return nil }
        let slices = store.slices(from: interval.start, to: interval.end)
        guard !slices.isEmpty else { return nil }
        let stored = store.summaries(keys: [key])[key]
        let date = interval.start.addingTimeInterval(12 * 3600)
        let budgetMin = stored?.budgetMin ?? settings.budgetMinutes(on: date, calendar: dayCal.calendar)
        return Aggregator.summarize(dayKey: key, slices: slices, budgetMin: budgetMin, scope: settings.scope,
                                    workHours: settings.workHours, dayCalendar: dayCal)
    }

    func dayData(for date: Date) -> DayData {
        let interval = dayCal.interval(containing: date)
        let key = dayCal.dayKey(for: date)
        if key == dayKey {
            return DayData(dayKey: key, interval: interval, slices: liveSlices, summary: summary, ribbon: Aggregator.ribbon(liveSlices),
                           budget: budget, isToday: true)
        }
        let slices = store.slices(from: interval.start, to: interval.end)
        let s = daySummary(forKey: key) ?? DaySummary(dayKey: key)
        return DayData(dayKey: key, interval: interval, slices: slices, summary: s, ribbon: Aggregator.ribbon(slices),
                       budget: BudgetEngine.state(budgetMin: s.budgetMin, usedSec: s.distractingInScope), isToday: false)
    }

    func previousScore(before date: Date) -> Int? {
        let key = dayCal.key(dayCal.dayKey(for: date), offsetBy: -1)
        return daySummary(forKey: key)?.focusScore
    }

    // MARK: Week and month

    func weekInterval(containing date: Date) -> DateInterval {
        let cal = dayCal.calendar
        let start = cal.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        let dayStart = dayCal.dayStart(containing: start.addingTimeInterval(3600 * Double(settings.dayStartHour) + 60))
        let end = cal.date(byAdding: .day, value: 7, to: dayStart) ?? dayStart.addingTimeInterval(7 * 86_400)
        return DateInterval(start: dayStart, end: end)
    }

    func weekData(containing date: Date) -> WeekData {
        let interval = weekInterval(containing: date)
        let keys = (0..<7).map { dayCal.key(dayCal.dayKey(for: interval.start), offsetBy: $0) }
        let days = keys.map { daySummary(forKey: $0) ?? DaySummary(dayKey: $0) }
        let p = days.reduce(0) { $0 + $1.productive }, d = days.reduce(0) { $0 + $1.distracting }
        let prevStart = interval.start.addingTimeInterval(-7 * 86_400 + 3600)
        let prevKeys = (0..<7).map { dayCal.key(dayCal.dayKey(for: prevStart), offsetBy: $0) }
        let prev = prevKeys.map { daySummary(forKey: $0) ?? DaySummary(dayKey: $0) }
        let pp = prev.reduce(0) { $0 + $1.productive }, pd = prev.reduce(0) { $0 + $1.distracting }
        let withData = days.filter { $0.tracked > 600 }
        return WeekData(interval: interval, days: days, score: Aggregator.focusScore(productive: p, distracting: d),
                        previousScore: Aggregator.focusScore(productive: pp, distracting: pd), productive: p, distracting: d,
                        daysUnderBudget: withData.filter { !$0.overBudget }.count, daysWithData: withData.count,
                        bestDay: days.filter { $0.focusScore != nil }.max { ($0.focusScore ?? 0) < ($1.focusScore ?? 0) },
                        longestStretch: days.map(\.longestFocus).max() ?? 0)
    }

    func monthDays(containing date: Date) -> [DaySummary?] {
        let cal = dayCal.calendar
        guard let month = cal.dateInterval(of: .month, for: date) else { return [] }
        let keys = dayCal.keys(from: month.start.addingTimeInterval(3600 * 5), to: month.end.addingTimeInterval(-3600 * 5))
        return keys.map { k in daySummary(forKey: k).flatMap { $0.isEmpty ? nil : $0 } }
    }

    func weeklyInsights(_ w: WeekData) -> [Insights.Insight] {
        Insights.week(summaries: w.days, calendar: dayCal.calendar, dayCalendar: dayCal)
    }

    // MARK: Apps and sites

    func appRows() -> [AppRow] {
        let todayStart = dayCal.interval(containing: now).start
        let weekAgo = todayStart.addingTimeInterval(-7 * 86_400)
        let past = store.slices(from: weekAgo, to: todayStart)
        var today: [String: TimeInterval] = [:], week: [String: TimeInterval] = [:]
        var ids: [String: (bundle: String, host: String?)] = [:]
        for s in liveSlices where s.category != .offline { today[s.itemKey, default: 0] += s.duration; ids[s.itemKey] = (s.bundleID, s.host) }
        for s in past where s.category != .offline { week[s.itemKey, default: 0] += s.duration; ids[s.itemKey] = (s.bundleID, s.host) }
        for r in rules where ids[r.pattern] == nil { ids[r.pattern] = r.kind == .app ? (r.pattern, nil) : ("", r.pattern) }
        return ids.map { key, v in
            let c = classifier.classify(bundleID: v.bundle, host: v.host)
            return AppRow(key: key, bundleID: v.bundle, host: v.host, name: displayName(bundleID: v.bundle, host: v.host),
                          category: c.category, unclassified: c.source == .unclassified, today: today[key] ?? 0,
                          average7: (week[key] ?? 0) / 7, capMin: settings.appCaps[key])
        }.filter { $0.bundleID != "fb.block" }.sorted { ($0.today, $0.average7) > ($1.today, $1.average7) }
    }

    func setCap(_ key: String, minutes: Int?) {
        update { s in if let minutes { s.appCaps[key] = minutes } else { s.appCaps.removeValue(forKey: key) } }
    }

    func rowForItem(_ key: String) -> AppRow? { appRows().first { $0.key == key } }

    // MARK: Block stats (S10)

    func blockTotals(days: Int) -> [(name: String, symbol: String, seconds: TimeInterval, count: Int)] {
        let end = clock.now()
        let blocks = store.blocks(from: end.addingTimeInterval(-Double(days) * 86_400), to: end.addingTimeInterval(86_400))
        var map: [String: (String, TimeInterval, Int)] = [:]
        for b in blocks {
            let d = max(0, b.effectiveEnd(now: end).timeIntervalSince(b.start))
            var e = map[b.name] ?? (b.symbol, 0, 0)
            e.1 += d; e.2 += 1
            map[b.name] = e
        }
        return map.map { ($0.key, $0.value.0, $0.value.1, $0.value.2) }.sorted { $0.2 > $1.2 }
    }

    var macUsedDuringBlockToday: TimeInterval { summary.macUsedDuringBlock }

    // MARK: Menu bar glyph (UI guideline 1A.1, 6)

    func updateMenuBar() {
        let level = budget.level
        enum Badge { case ring, triangle, filledTriangle, pause, block }
        var badge = Badge.ring
        var tint: NSColor?
        if status == .paused { badge = .pause }
        else if activeBlock != nil { badge = .block }
        else if level == .exceeded { badge = .filledTriangle; tint = NSColor(red: 0xD0/255, green: 0x3B/255, blue: 0x3B/255, alpha: 1) }
        else if frontCategory == .distracting && settings.productiveMode { badge = .triangle; tint = NSColor(red: 0xFA/255, green: 0xB2/255, blue: 0x19/255, alpha: 1) }
        else if level == .warning { badge = .triangle; tint = NSColor(red: 0xFA/255, green: 0xB2/255, blue: 0x19/255, alpha: 1) }
        let remaining = max(0, 1 - budget.fraction)
        let hasDot = !newAppKeys.isEmpty

        let size = NSSize(width: 38, height: 18)
        let img = NSImage(size: size, flipped: false) { rect in
            let ink = tint ?? NSColor.labelColor
            let trackRect = NSRect(x: 1, y: 4, width: 24, height: 10)
            let track = NSBezierPath(roundedRect: trackRect, xRadius: 5, yRadius: 5)
            ink.withAlphaComponent(0.9).setStroke()
            track.lineWidth = 1.2
            track.stroke()
            // Fill drains as the budget is used.
            let inner = trackRect.insetBy(dx: 2.2, dy: 2.2)
            let fillW = max(inner.height, inner.width * remaining)
            if remaining > 0.001 {
                let fill = NSBezierPath(roundedRect: NSRect(x: inner.minX, y: inner.minY, width: fillW, height: inner.height), xRadius: inner.height / 2, yRadius: inner.height / 2)
                ink.setFill(); fill.fill()
            }
            // State badge: shape plus colour, never colour alone (N7).
            let c = NSPoint(x: 32, y: 9)
            ink.setStroke(); ink.setFill()
            switch badge {
            case .ring:
                let p = NSBezierPath(ovalIn: NSRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)); p.lineWidth = 1.4; p.stroke()
            case .triangle, .filledTriangle:
                let p = NSBezierPath()
                p.move(to: NSPoint(x: c.x, y: c.y + 4)); p.line(to: NSPoint(x: c.x + 4, y: c.y - 3)); p.line(to: NSPoint(x: c.x - 4, y: c.y - 3)); p.close()
                p.lineWidth = 1.3; p.lineJoinStyle = .round
                if badge == .filledTriangle { p.fill() } else { p.stroke() }
            case .pause:
                NSBezierPath(roundedRect: NSRect(x: c.x - 3.5, y: c.y - 3.5, width: 2.4, height: 7), xRadius: 1, yRadius: 1).fill()
                NSBezierPath(roundedRect: NSRect(x: c.x + 1.1, y: c.y - 3.5, width: 2.4, height: 7), xRadius: 1, yRadius: 1).fill()
            case .block:
                let p = NSBezierPath(ovalIn: NSRect(x: c.x - 3.5, y: c.y - 3.5, width: 7, height: 7)); p.lineWidth = 1.4; p.stroke()
                NSBezierPath(ovalIn: NSRect(x: c.x - 1.2, y: c.y - 1.2, width: 2.4, height: 2.4)).fill()
            }
            if hasDot { NSBezierPath(ovalIn: NSRect(x: rect.maxX - 4, y: rect.maxY - 5, width: 4, height: 4)).fill() }
            return true
        }
        img.isTemplate = (tint == nil)
        img.accessibilityDescription = menuBarAccessibility
        menuBarImage = img
        menuBarText = settings.menuBarShowsText ? menuBarLabelText : nil
    }

    var menuBarLabelText: String {
        if status == .paused { return "Paused" }
        if budget.level == .exceeded { return "Over by \(FBFormat.short(budget.overBySec))" }
        return "\(FBFormat.short(budget.remainingSec)) left"
    }

    var menuBarAccessibility: String {
        if status == .paused { return "Focus Budget, paused" }
        if let b = activeBlock { return "Focus Budget, \(b.name) block running" }
        if budget.level == .exceeded { return "Focus Budget, over budget by \(FBFormat.spoken(budget.overBySec))" }
        return "Focus Budget, \(FBFormat.spoken(budget.remainingSec)) left of \(budget.budgetMinutes) minutes"
    }
}
