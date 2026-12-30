import Foundation

// MARK: - Clock

public protocol Clock: Sendable {
    func now() -> Date
}

public struct SystemClock: Clock {
    public init() {}
    public func now() -> Date { Date() }
}

/// Real time plus a fixed offset. Used by demo mode so a recorded day can be shown "as of 15:42".
public struct OffsetClock: Clock {
    public let offset: TimeInterval
    public init(offset: TimeInterval) { self.offset = offset }
    public func now() -> Date { Date().addingTimeInterval(offset) }
}

public final class FakeClock: Clock, @unchecked Sendable {
    public var current: Date
    public init(_ date: Date) { current = date }
    public func now() -> Date { current }
    public func advance(_ seconds: TimeInterval) { current = current.addingTimeInterval(seconds) }
}

// MARK: - Categories

public enum ActivityCategory: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case productive, distracting, neutral, offline

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .productive: "Productive"
        case .distracting: "Distracting"
        case .neutral: "Neutral"
        case .offline: "Offline"
        }
    }

    /// SF Symbol that accompanies the colour beside the fill pattern (UI guideline 5.3).
    public var symbol: String {
        switch self {
        case .productive: "checkmark.circle"
        case .distracting: "arrow.triangle.branch"
        case .neutral: "minus.circle"
        case .offline: "figure.walk"
        }
    }
}

// MARK: - Slices

/// One classified stretch of time. This is the unit stored in the `activity` table.
public struct TimeSlice: Codable, Hashable, Sendable {
    public var start: Date
    public var end: Date
    public var bundleID: String
    public var host: String?
    public var category: ActivityCategory
    /// The Mac was used during a block or a meeting (spec K2, W3). Shown as "used Mac during block".
    public var flaggedMacUsed: Bool
    public var blockName: String?

    public init(start: Date, end: Date, bundleID: String, host: String? = nil,
                category: ActivityCategory, flaggedMacUsed: Bool = false, blockName: String? = nil) {
        self.start = start
        self.end = end
        self.bundleID = bundleID
        self.host = host
        self.category = category
        self.flaggedMacUsed = flaggedMacUsed
        self.blockName = blockName
    }

    public var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }

    /// Identity used by "top apps": the site host when there is one, otherwise the bundle ID.
    public var itemKey: String { host ?? bundleID }
}

public struct RawSpan: Hashable, Sendable {
    public var start: Date
    public var end: Date
    public var bundleID: String
    public var host: String?
    public init(start: Date, end: Date, bundleID: String, host: String? = nil) {
        self.start = start; self.end = end; self.bundleID = bundleID; self.host = host
    }
    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

// MARK: - Day calendar (day boundary, spec 4 and 7)

public struct DayCalendar: Sendable {
    public var calendar: Calendar
    public var startHour: Int

    public init(calendar: Calendar = .current, startHour: Int = 4) {
        self.calendar = calendar
        self.startHour = startHour
    }

    /// Start of the logical day that contains `date` (default 04:00 so late-night work counts to the previous day).
    public func dayStart(containing date: Date) -> Date {
        let shifted = calendar.date(byAdding: .hour, value: -startHour, to: date) ?? date
        let midnight = calendar.startOfDay(for: shifted)
        return calendar.date(byAdding: .hour, value: startHour, to: midnight) ?? midnight
    }

    public func dayKey(for date: Date) -> String {
        let shifted = calendar.date(byAdding: .hour, value: -startHour, to: date) ?? date
        let c = calendar.dateComponents([.year, .month, .day], from: shifted)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public func dayStart(forKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var comps = DateComponents()
        comps.year = parts[0]; comps.month = parts[1]; comps.day = parts[2]; comps.hour = startHour
        return calendar.date(from: comps)
    }

    public func interval(forKey key: String) -> DateInterval? {
        guard let s = dayStart(forKey: key) else { return nil }
        let e = calendar.date(byAdding: .day, value: 1, to: s) ?? s.addingTimeInterval(86_400)
        return DateInterval(start: s, end: e)
    }

    public func interval(containing date: Date) -> DateInterval {
        let s = dayStart(containing: date)
        let e = calendar.date(byAdding: .day, value: 1, to: s) ?? s.addingTimeInterval(86_400)
        return DateInterval(start: s, end: e)
    }

    public func key(_ key: String, offsetBy days: Int) -> String {
        guard let s = dayStart(forKey: key), let d = calendar.date(byAdding: .day, value: days, to: s) else { return key }
        return dayKey(for: d)
    }

    public func keys(from start: Date, to end: Date) -> [String] {
        var result: [String] = []
        var cursor = dayStart(containing: start)
        let last = dayStart(containing: end)
        while cursor <= last {
            result.append(dayKey(for: cursor))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return result
    }

    /// Calendar date (no day-start shift) at a clock time. Used for work hours.
    public func date(on day: Date, minuteOfDay: Int) -> Date {
        let midnight = calendar.startOfDay(for: day)
        return calendar.date(byAdding: .minute, value: minuteOfDay, to: midnight) ?? midnight
    }

    public func isWeekend(_ date: Date) -> Bool { calendar.isDateInWeekend(date) }
}

// MARK: - Formatting

public enum FBFormat {
    /// Short visual form from the UI guideline: `45 s`, `32 min`, `2 h 05 min`, and `2 h` for whole hours.
    public static func short(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded()))
        if s < 60 { return "\(s) s" }
        let totalMin = s / 60
        if totalMin < 60 { return "\(totalMin) min" }
        if totalMin % 60 == 0 { return "\(totalMin / 60) h" }
        return "\(totalMin / 60) h \(String(format: "%02d", totalMin % 60)) min"
    }

    /// Minutes-only form for budgets: `60 min`.
    public static func minutes(_ seconds: TimeInterval) -> String {
        "\(max(0, Int((seconds / 60).rounded()))) min"
    }

    /// Spoken form for VoiceOver: "2 hours 5 minutes".
    public static func spoken(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded())) / 60
        let h = total / 60, m = total % 60
        let hourPart = h == 0 ? "" : (h == 1 ? "1 hour" : "\(h) hours")
        let minPart = m == 0 ? "" : (m == 1 ? "1 minute" : "\(m) minutes")
        if hourPart.isEmpty && minPart.isEmpty { return "0 minutes" }
        return [hourPart, minPart].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// `1:47:12`, or `9:05` under an hour.
    public static func countdown(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded())), rest = String(format: "%02d", s % 60)
        return s < 3600 ? "\(s / 60):\(rest)" : "\(s / 3600):\(String(format: "%02d", s % 3600 / 60)):\(rest)"
    }

    public static func clock(_ date: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: date)
    }

    public static func hhmm(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}
