import Foundation

/// Local rule-based insights. Never a cloud model (spec 5.6).
public enum Insights {
    public struct Insight: Identifiable, Hashable, Sendable {
        public var id: String
        public var text: String
        public var action: InsightAction?
    }
    public enum InsightAction: Hashable, Sendable { case setCap(itemKey: String, minutes: Int) }

    public static func today(slices: [TimeSlice], summary: DaySummary, calendar: Calendar = .current) -> [Insight] {
        var out: [Insight] = []

        // Biggest cluster of distraction: merge distracting slices separated by under 10 minutes.
        let dist = slices.filter { $0.category == .distracting }.sorted { $0.start < $1.start }
        var clusters: [(start: Date, end: Date, total: TimeInterval)] = []
        for s in dist {
            if var last = clusters.last, s.start.timeIntervalSince(last.end) < 10 * 60 {
                last.end = s.end; last.total += s.duration
                clusters[clusters.count - 1] = last
            } else {
                clusters.append((s.start, s.end, s.duration))
            }
        }
        if let big = clusters.max(by: { $0.total < $1.total }), big.total >= 10 * 60 {
            out.append(.init(id: "cluster",
                             text: "Most of today's distraction came between \(FBFormat.hhmm(big.start, calendar: calendar)) and \(FBFormat.hhmm(big.end, calendar: calendar)).",
                             action: nil))
        }
        if summary.longestFocus >= 15 * 60, let start = summary.longestFocusStart {
            out.append(.init(id: "stretch",
                             text: "Your longest focus stretch was \(FBFormat.short(summary.longestFocus)), starting at \(FBFormat.hhmm(start, calendar: calendar)).",
                             action: nil))
        }
        if let top = summary.topItems.filter({ $0.category == .distracting }).first, top.seconds >= 15 * 60 {
            let name = top.host ?? top.bundleID
            let minutes = Int(top.seconds / 60 / 5) * 5
            out.append(.init(id: "top-distraction",
                             text: "\(prettyName(name)) passed \(minutes) minutes today.",
                             action: .setCap(itemKey: top.key, minutes: max(5, minutes))))
        }
        if out.isEmpty {
            out.append(.init(id: "none", text: "Not enough data yet. Use your Mac for a bit and check back.", action: nil))
        }
        return out
    }

    public static func week(summaries: [DaySummary], calendar: Calendar = .current, dayCalendar: DayCalendar) -> [Insight] {
        var out: [Insight] = []
        let scored = summaries.filter { $0.focusScore != nil }
        if let worst = scored.min(by: { ($0.focusScore ?? 100) < ($1.focusScore ?? 100) }), scored.count >= 3 {
            let top = worst.topItems.filter { $0.category == .distracting }.prefix(2).map { prettyName($0.host ?? $0.bundleID) }
            let minutes = Int(worst.distracting / 60)
            let names = top.joined(separator: " and ")
            out.append(.init(id: "worst", text: names.isEmpty
                             ? "\(weekday(worst, dayCalendar)) had the lowest score."
                             : "\(weekday(worst, dayCalendar)) had the lowest score. \(minutes) minutes went to \(names).", action: nil))
        }
        return out
    }

    static func weekday(_ s: DaySummary, _ dc: DayCalendar) -> String {
        guard let d = dc.dayStart(forKey: s.dayKey) else { return s.dayKey }
        let f = DateFormatter(); f.dateFormat = "EEEE"; f.calendar = dc.calendar
        return f.string(from: d)
    }

    public static func prettyName(_ key: String) -> String {
        if key.contains(".") && !key.hasPrefix("com.") && !key.hasPrefix("org.") && !key.hasPrefix("net.") { return key }
        let tail = key.split(separator: ".").last.map(String.init) ?? key
        return tail.prefix(1).uppercased() + tail.dropFirst()
    }
}

/// The plain sentences under each chart (UI guideline 8.1). One fact each, no judgement.
public enum ChartWords {
    /// "49 minutes used. At this pace the rest lasts until about 17:25."
    public static func pace(_ b: BudgetState, first: Date?, now: Date, dayEnd: Date, calendar: Calendar = .current) -> String {
        if b.overBySec > 0 { return "\(count(b.usedMinutes)) used, \(count(Int(b.overBySec / 60))) past the budget." }
        guard b.usedSec >= 60, let first, now.timeIntervalSince(first) > 1800 else {
            return b.usedSec < 60 ? "Nothing used yet." : "\(count(b.usedMinutes)) used."
        }
        let until = now.addingTimeInterval(b.remainingSec / (b.usedSec / now.timeIntervalSince(first)))
        if until >= dayEnd { return "\(count(b.usedMinutes)) used. At this pace the rest lasts all day." }
        let five = Date(timeIntervalSinceReferenceDate: (until.timeIntervalSinceReferenceDate / 300).rounded() * 300)
        return "\(count(b.usedMinutes)) used. At this pace the rest lasts until about \(FBFormat.hhmm(five, calendar: calendar))."
    }

    public static func longest(_ s: DaySummary, calendar: Calendar = .current) -> String {
        guard s.longestFocus >= 5 * 60 else { return "No long stretch of focus yet." }
        let start = s.longestFocusStart.map { ", starting at \(FBFormat.hhmm($0, calendar: calendar))" } ?? ""
        return "Your longest stretch was \(FBFormat.short(s.longestFocus))\(start)."
    }

    /// Which half of the day the distraction came from, for a finished day.
    public static func distractionPart(_ slices: [TimeSlice], calendar: Calendar = .current) -> String? {
        var parts = [0.0, 0.0, 0.0]
        for s in slices where s.category == .distracting {
            let h = calendar.component(.hour, from: s.start)
            parts[h < 12 ? 0 : h < 17 ? 1 : 2] += s.duration
        }
        let total = parts.reduce(0, +)
        guard total >= 600, let top = parts.indices.max(by: { parts[$0] < parts[$1] }), parts[top] / total > 0.5 else { return nil }
        return "Most of the distraction came \(["before noon", "in the afternoon", "in the evening"][top])."
    }

    /// "Two", for the start of a sentence. Digits from eleven on.
    public static func word(_ n: Int) -> String {
        let words = ["None", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
        return words.indices.contains(n) ? words[n] : "\(n)"
    }

    public static func list(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    /// "19 minutes less than the week before"
    public static func change(_ now: TimeInterval, from before: TimeInterval, than: String) -> String {
        let d = now - before
        if abs(d) < 60 { return "About the same as \(than)" }
        return "\(FBFormat.spoken(abs(d))) \(d < 0 ? "less" : "more") than \(than)"
    }

    static func count(_ n: Int) -> String { n == 1 ? "1 minute" : "\(n) minutes" }
}
