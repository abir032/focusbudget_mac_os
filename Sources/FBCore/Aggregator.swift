import Foundation

public struct DaySummary: Codable, Hashable, Sendable, Identifiable {
    public var dayKey: String
    public var productive: TimeInterval = 0
    public var distracting: TimeInterval = 0
    public var neutral: TimeInterval = 0
    public var offline: TimeInterval = 0
    public var distractingInScope: TimeInterval = 0
    public var budgetMin: Int = 0
    public var focusScore: Int?
    public var longestFocus: TimeInterval = 0
    public var longestFocusStart: Date?
    public var contextSwitches: Int = 0
    public var switchesPerActiveHour: Double = 0
    public var focusStretches45: Int = 0
    public var macUsedDuringBlock: TimeInterval = 0
    public var topItems: [TopItem] = []

    public var id: String { dayKey }
    public var tracked: TimeInterval { productive + distracting + neutral + offline }
    public var isEmpty: Bool { tracked < 1 }

    public init(dayKey: String) { self.dayKey = dayKey }

    public func seconds(_ category: ActivityCategory) -> TimeInterval {
        switch category {
        case .productive: productive
        case .distracting: distracting
        case .neutral: neutral
        case .offline: offline
        }
    }

    public var budgetSec: TimeInterval { Double(budgetMin) * 60 }
    public var overBudget: Bool { budgetMin > 0 && distractingInScope > budgetSec }
    /// Balanced day (spec 4): distracting in scope within budget and at least 60 minutes productive.
    public var isBalanced: Bool { distractingInScope <= budgetSec && productive >= 3600 }
}

public struct TopItem: Codable, Hashable, Sendable, Identifiable {
    public var key: String
    public var bundleID: String
    public var host: String?
    public var category: ActivityCategory
    public var seconds: TimeInterval
    public var id: String { key }
}

public struct HourBucket: Hashable, Sendable, Identifiable {
    public var hourStart: Date
    public var productive: TimeInterval = 0
    public var distracting: TimeInterval = 0
    public var neutral: TimeInterval = 0
    public var offline: TimeInterval = 0
    public var id: Date { hourStart }
}

public struct RibbonSegment: Hashable, Sendable, Identifiable {
    public var start: Date
    public var end: Date
    public var category: ActivityCategory
    public var label: String?
    public var id: Date { start }
    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

public struct FocusStretch: Hashable, Sendable {
    public var start: Date
    public var end: Date
    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

public enum Aggregator {
    public static let focusScoreMinimum: TimeInterval = 600

    public static func focusScore(productive: TimeInterval, distracting: TimeInterval) -> Int? {
        guard productive + distracting >= focusScoreMinimum else { return nil }
        return Int((100 * productive / (productive + distracting)).rounded())
    }

    /// Productive stretches. Gaps of up to 60 s (a quick look at something else) do not break one (spec 4).
    public static func focusStretches(_ slices: [TimeSlice], tolerance: TimeInterval = 60) -> [FocusStretch] {
        let productive = slices.filter { $0.category == .productive }.sorted { $0.start < $1.start }
        var result: [FocusStretch] = []
        var current: FocusStretch?
        for s in productive {
            if var c = current, s.start.timeIntervalSince(c.end) <= tolerance {
                c.end = max(c.end, s.end)
                current = c
            } else {
                if let c = current { result.append(c) }
                current = FocusStretch(start: s.start, end: s.end)
            }
        }
        if let c = current { result.append(c) }
        return result
    }

    /// Distracting seconds that fall inside the budget scope (spec B2).
    public static func distractingInScope(_ slices: [TimeSlice], scope: BudgetScope, workHours: WorkHours,
                                          dayCalendar: DayCalendar) -> TimeInterval {
        let distracting = slices.filter { $0.category == .distracting }
        if scope == .allDay { return distracting.reduce(0) { $0 + $1.duration } }
        var total: TimeInterval = 0
        let cal = dayCalendar.calendar
        for s in distracting {
            // Work hours belong to the calendar date the slice starts on; also check the previous date for spans past midnight.
            for dayOffset in [0, -1] {
                guard let day = cal.date(byAdding: .day, value: dayOffset, to: s.start) else { continue }
                let ws = dayCalendar.date(on: day, minuteOfDay: workHours.startMinute)
                let we = dayCalendar.date(on: day, minuteOfDay: workHours.endMinute)
                let a = max(ws, s.start), b = min(we, s.end)
                if b > a { total += b.timeIntervalSince(a) }
            }
        }
        return total
    }

    public static func summarize(dayKey: String, slices: [TimeSlice], budgetMin: Int, scope: BudgetScope,
                                 workHours: WorkHours, dayCalendar: DayCalendar, topLimit: Int = 12) -> DaySummary {
        var s = DaySummary(dayKey: dayKey)
        s.budgetMin = budgetMin
        for slice in slices {
            switch slice.category {
            case .productive: s.productive += slice.duration
            case .distracting: s.distracting += slice.duration
            case .neutral: s.neutral += slice.duration
            case .offline: s.offline += slice.duration
            }
            if slice.flaggedMacUsed && slice.blockName != nil { s.macUsedDuringBlock += slice.duration }
        }
        s.distractingInScope = distractingInScope(slices, scope: scope, workHours: workHours, dayCalendar: dayCalendar)
        s.focusScore = focusScore(productive: s.productive, distracting: s.distracting)

        let stretches = focusStretches(slices)
        if let longest = stretches.max(by: { $0.duration < $1.duration }) {
            s.longestFocus = longest.duration
            s.longestFocusStart = longest.start
        }
        s.focusStretches45 = stretches.filter { $0.duration >= 45 * 60 }.count

        // Context switches per active hour.
        let active = slices.filter { $0.category != .offline }.sorted { $0.start < $1.start }
        var switches = 0
        var previousKey: String?
        for a in active {
            if let p = previousKey, p != a.itemKey { switches += 1 }
            previousKey = a.itemKey
        }
        s.contextSwitches = switches
        let activeSeconds = active.reduce(0) { $0 + $1.duration }
        s.switchesPerActiveHour = activeSeconds > 600 ? Double(switches) / (activeSeconds / 3600) : 0

        s.topItems = topItems(slices, limit: topLimit)
        return s
    }

    public static func topItems(_ slices: [TimeSlice], limit: Int = 12, category: ActivityCategory? = nil) -> [TopItem] {
        var totals: [String: (bundle: String, host: String?, perCategory: [ActivityCategory: TimeInterval])] = [:]
        for s in slices where s.category != .offline {
            if let category, s.category != category { continue }
            var entry = totals[s.itemKey] ?? (s.bundleID, s.host, [:])
            entry.perCategory[s.category, default: 0] += s.duration
            totals[s.itemKey] = entry
        }
        let items = totals.map { key, v -> TopItem in
            let best = v.perCategory.max(by: { $0.value < $1.value })!
            return TopItem(key: key, bundleID: v.bundle, host: v.host, category: best.key,
                           seconds: v.perCategory.values.reduce(0, +))
        }
        return Array(items.sorted { $0.seconds > $1.seconds }.prefix(limit))
    }

    public static func hourBuckets(_ slices: [TimeSlice], calendar: Calendar = .current) -> [HourBucket] {
        var buckets: [Date: HourBucket] = [:]
        for s in slices {
            var cursor = s.start
            while cursor < s.end {
                let hourStart = calendar.dateInterval(of: .hour, for: cursor)?.start ?? cursor
                let hourEnd = calendar.date(byAdding: .hour, value: 1, to: hourStart) ?? hourStart.addingTimeInterval(3600)
                let chunkEnd = min(hourEnd, s.end)
                let d = chunkEnd.timeIntervalSince(cursor)
                var b = buckets[hourStart] ?? HourBucket(hourStart: hourStart)
                switch s.category {
                case .productive: b.productive += d
                case .distracting: b.distracting += d
                case .neutral: b.neutral += d
                case .offline: b.offline += d
                }
                buckets[hourStart] = b
                cursor = chunkEnd
            }
        }
        return buckets.values.sorted { $0.hourStart < $1.hourStart }
    }

    /// Continuous coloured segments for the day ribbon. Gaps stay gaps (away, paused, asleep).
    public static func ribbon(_ slices: [TimeSlice], mergeGap: TimeInterval = 5) -> [RibbonSegment] {
        var out: [RibbonSegment] = []
        for s in slices.sorted(by: { $0.start < $1.start }) {
            if var last = out.last, last.category == s.category, s.start.timeIntervalSince(last.end) <= mergeGap,
               last.label == s.blockName {
                last.end = max(last.end, s.end)
                out[out.count - 1] = last
            } else {
                out.append(RibbonSegment(start: s.start, end: s.end, category: s.category, label: s.blockName))
            }
        }
        return out
    }

    /// Gaps longer than `minimum` between segments, for the "Tracking was off" and "Gaps are time away" notes.
    public static func gaps(_ segments: [RibbonSegment], minimum: TimeInterval = 60) -> [DateInterval] {
        var out: [DateInterval] = []
        for (a, b) in zip(segments, segments.dropFirst()) where b.start.timeIntervalSince(a.end) >= minimum {
            out.append(DateInterval(start: a.end, end: b.start))
        }
        return out
    }
}
