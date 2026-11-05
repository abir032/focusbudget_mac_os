import Foundation

// Today plan rules, spec 5.9 and Appendix E. Pure functions of (events, work hours, settings).

public struct PlanEvent: Hashable, Sendable, Identifiable {
    public enum Availability: Sendable { case busy, free, tentative }
    public var id: String
    public var title: String            // live display only, never persisted
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var availability: Availability
    public var declined: Bool
    public var attendeeCount: Int       // other attendees
    public var hasVideoLink: Bool
    public var calendarID: String

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool = false,
                availability: Availability = .busy, declined: Bool = false, attendeeCount: Int = 0,
                hasVideoLink: Bool = false, calendarID: String = "") {
        self.id = id; self.title = title; self.start = start; self.end = end; self.isAllDay = isAllDay
        self.availability = availability; self.declined = declined; self.attendeeCount = attendeeCount
        self.hasVideoLink = hasVideoLink; self.calendarID = calendarID
    }

    public var interval: DateInterval { DateInterval(start: start, end: max(start, end)) }

    /// Meeting: at least one other attendee or a video-call link (spec section 4).
    public var isMeeting: Bool { attendeeCount >= 1 || hasVideoLink }
}

public struct FocusWindow: Hashable, Sendable, Identifiable, Codable {
    public enum State: String, Codable, Sendable { case suggested, accepted, ignored }
    public var start: Date
    public var end: Date
    public var state: State
    public var id: Date { start }
    public var interval: DateInterval { DateInterval(start: start, end: end) }
    public var length: TimeInterval { end.timeIntervalSince(start) }
    public init(start: Date, end: Date, state: State = .suggested) { self.start = start; self.end = end; self.state = state }
}

public struct PlanRules: Sendable {
    public var minLength: TimeInterval = 45 * 60
    public var buffer: TimeInterval = 5 * 60
    public var maxWindow: TimeInterval = 3 * 3600
    public var maxSuggestions = 3
    public var treatTentativeAsBusy = true
    public var allDayBusyCalendarIDs: Set<String> = []
    public init() {}
}

public enum PlanLogic {
    /// Which events count as busy (Appendix E table).
    public static func isBusy(_ e: PlanEvent, rules: PlanRules) -> Bool {
        if e.declined { return false }
        switch e.availability {
        case .free: return false
        case .tentative: if !rules.treatTentativeAsBusy { return false }
        case .busy: break
        }
        if e.isAllDay { return rules.allDayBusyCalendarIDs.contains(e.calendarID) }
        return true
    }

    /// Overlapping busy events merge into one stretch.
    public static func busyStretches(_ events: [PlanEvent], rules: PlanRules) -> [DateInterval] {
        merge(events.filter { isBusy($0, rules: rules) }.map(\.interval))
    }

    public static func merge(_ intervals: [DateInterval]) -> [DateInterval] {
        var out: [DateInterval] = []
        for i in intervals.filter({ $0.duration > 0 }).sorted(by: { $0.start < $1.start }) {
            if var last = out.last, i.start <= last.end {
                last = DateInterval(start: last.start, end: max(last.end, i.end))
                out[out.count - 1] = last
            } else {
                out.append(i)
            }
        }
        return out
    }

    /// Suggested windows: work hours minus busy stretches, 5 min buffer, 45 min or more, at most 3 h each,
    /// at most three, longest first (Appendix E, steps 1 to 5).
    public static func suggestions(events: [PlanEvent], workStart: Date, workEnd: Date, rules: PlanRules,
                                   after: Date? = nil) -> [FocusWindow] {
        guard workEnd > workStart else { return [] }
        let busy = busyStretches(events, rules: rules)
            .map { DateInterval(start: $0.start.addingTimeInterval(-rules.buffer), end: $0.end.addingTimeInterval(rules.buffer)) }
        var gaps: [DateInterval] = []
        var cursor = max(workStart, after ?? workStart)
        for b in merge(busy) {
            if b.end <= cursor { continue }
            if b.start >= workEnd { break }
            if b.start > cursor { gaps.append(DateInterval(start: cursor, end: min(b.start, workEnd))) }
            cursor = max(cursor, b.end)
        }
        if cursor < workEnd { gaps.append(DateInterval(start: cursor, end: workEnd)) }

        var windows: [FocusWindow] = []
        for g in gaps where g.duration >= rules.minLength {
            var start = g.start
            while start < g.end {
                let end = min(g.end, start.addingTimeInterval(rules.maxWindow))
                if end.timeIntervalSince(start) >= rules.minLength {
                    windows.append(FocusWindow(start: start, end: end))
                }
                start = end
            }
        }
        let longest = windows.sorted { $0.length > $1.length }.prefix(rules.maxSuggestions)
        return longest.sorted { $0.start < $1.start }
    }

    /// An accepted window that a new event cuts into is shortened (Appendix E, step 6).
    /// Returns nil when nothing at least one minute long is left.
    public static func clip(_ window: FocusWindow, events: [PlanEvent], rules: PlanRules) -> FocusWindow? {
        let busy = busyStretches(events, rules: rules)
            .map { DateInterval(start: $0.start.addingTimeInterval(-rules.buffer), end: $0.end.addingTimeInterval(rules.buffer)) }
        var pieces: [DateInterval] = [window.interval]
        for b in merge(busy) {
            var next: [DateInterval] = []
            for p in pieces {
                if b.end <= p.start || b.start >= p.end { next.append(p); continue }
                if b.start > p.start { next.append(DateInterval(start: p.start, end: b.start)) }
                if b.end < p.end { next.append(DateInterval(start: b.end, end: p.end)) }
            }
            pieces = next
        }
        // Prefer the piece that keeps the original start, otherwise the longest.
        let keep = pieces.first(where: { $0.start == window.start }) ?? pieces.max(by: { $0.duration < $1.duration })
        guard let k = keep, k.duration >= 60 else { return nil }
        var w = window
        w.start = k.start; w.end = k.end
        return w
    }

    /// protected = productive seconds inside accepted windows ÷ elapsed seconds of those windows.
    public static func protectedTime(windows: [FocusWindow], slices: [TimeSlice], now: Date) -> (protected: TimeInterval, elapsed: TimeInterval) {
        var prot: TimeInterval = 0, elapsed: TimeInterval = 0
        for w in windows where w.state == .accepted {
            let end = min(w.end, now)
            guard end > w.start else { continue }
            elapsed += end.timeIntervalSince(w.start)
            for s in slices where s.category == .productive {
                let a = max(s.start, w.start), b = min(s.end, end)
                if b > a { prot += b.timeIntervalSince(a) }
            }
        }
        return (prot, elapsed)
    }

    /// Productive fraction (0 to 1) inside one window up to `now`.
    public static func productiveFraction(window: FocusWindow, slices: [TimeSlice], now: Date) -> Double {
        let r = protectedTime(windows: [FocusWindow(start: window.start, end: window.end, state: .accepted)], slices: slices, now: now)
        return r.elapsed > 0 ? r.protected / r.elapsed : 0
    }

    /// The next meeting that starts within `lead` seconds (W5).
    public static func upcomingMeeting(events: [PlanEvent], now: Date, lead: TimeInterval = 600, rules: PlanRules) -> PlanEvent? {
        events.filter { isBusy($0, rules: rules) && $0.isMeeting && $0.start > now && $0.start.timeIntervalSince(now) <= lead }
            .min { $0.start < $1.start }
    }

    public static func meetingMinutes(events: [PlanEvent], workStart: Date, workEnd: Date, rules: PlanRules) -> Int {
        let work = DateInterval(start: workStart, end: max(workStart, workEnd))
        let total = busyStretches(events.filter { $0.isMeeting }, rules: rules).reduce(0.0) { acc, i in
            guard let x = i.intersection(with: work) else { return acc }
            return acc + x.duration
        }
        return Int((total / 60).rounded())
    }

    /// Event-to-block rules (W4): the first rule whose keyword appears in the live title.
    public static func matchingRule(title: String, rules: [CalendarRule]) -> CalendarRule? {
        let t = title.lowercased()
        return rules.first { !$0.keyword.isEmpty && t.contains($0.keyword.lowercased()) }
    }
}

public struct ReminderItem: Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String            // live display only
    public var listName: String
    public var due: Date?
    public var flagged: Bool
    public init(id: String, title: String, listName: String, due: Date?, flagged: Bool = false) {
        self.id = id; self.title = title; self.listName = listName; self.due = due; self.flagged = flagged
    }

    /// Suggestion order: overdue first, then due today, then flagged (spec Appendix E).
    public static func suggestions(_ items: [ReminderItem], now: Date, calendar: Calendar = .current, limit: Int = 5) -> [ReminderItem] {
        func rank(_ r: ReminderItem) -> Int? {
            if let due = r.due {
                if due < calendar.startOfDay(for: now) { return 0 }
                if calendar.isDate(due, inSameDayAs: now) { return 1 }
            }
            return r.flagged ? 2 : nil
        }
        return items.compactMap { r in rank(r).map { (r, $0) } }
            .sorted { ($0.1, $0.0.due ?? .distantFuture) < ($1.1, $1.0.due ?? .distantFuture) }
            .prefix(limit).map(\.0)
    }
}
