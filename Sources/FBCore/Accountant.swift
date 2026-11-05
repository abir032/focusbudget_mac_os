import Foundation

/// A window of time that overrides classification: a running block, a meeting, a pause.
public struct BlockWindow: Hashable, Sendable {
    public var interval: DateInterval
    public var name: String
    public var category: ActivityCategory
    public init(interval: DateInterval, name: String, category: ActivityCategory) {
        self.interval = interval; self.name = name; self.category = category
    }
}

/// "This is work" override (spec C4): treat an app or host as Productive for a while.
public struct WorkOverride: Hashable, Sendable {
    public var interval: DateInterval
    public var itemKey: String
    public init(interval: DateInterval, itemKey: String) { self.interval = interval; self.itemKey = itemKey }
}

public struct AccountingContext: Sendable {
    public var classifier: Classifier
    public var excludedBundleIDs: Set<String>
    public var excludedHosts: Set<String>
    public var pauses: [DateInterval]
    public var blocks: [BlockWindow]
    public var meetings: [BlockWindow]
    public var overrides: [WorkOverride]
    public var dayCalendar: DayCalendar
    public var neverStoreHosts: Bool

    public init(classifier: Classifier, excludedBundleIDs: Set<String> = [], excludedHosts: Set<String> = [],
                pauses: [DateInterval] = [], blocks: [BlockWindow] = [], meetings: [BlockWindow] = [],
                overrides: [WorkOverride] = [], dayCalendar: DayCalendar = DayCalendar(), neverStoreHosts: Bool = false) {
        self.classifier = classifier
        self.excludedBundleIDs = excludedBundleIDs
        self.excludedHosts = excludedHosts
        self.pauses = pauses
        self.blocks = blocks
        self.meetings = meetings
        self.overrides = overrides
        self.dayCalendar = dayCalendar
        self.neverStoreHosts = neverStoreHosts
    }
}

/// Cuts a raw span at every boundary and classifies each piece once.
/// Order from architecture section 5: pause, exclusion, block, meeting, "this is work" override, category.
/// Sleep, lock and idle are handled earlier, by closing the span.
public enum Accountant {
    public static func slices(for span: RawSpan, context: AccountingContext) -> [TimeSlice] {
        guard span.end > span.start else { return [] }

        // Boundary points inside the span.
        var points: Set<TimeInterval> = [span.start.timeIntervalSinceReferenceDate, span.end.timeIntervalSinceReferenceDate]
        func addBoundaries(_ interval: DateInterval) {
            for d in [interval.start, interval.end] where d > span.start && d < span.end {
                points.insert(d.timeIntervalSinceReferenceDate)
            }
        }
        context.pauses.forEach(addBoundaries)
        context.blocks.forEach { addBoundaries($0.interval) }
        context.meetings.forEach { addBoundaries($0.interval) }
        context.overrides.forEach { addBoundaries($0.interval) }
        // Day boundaries.
        var cursor = context.dayCalendar.dayStart(containing: span.start)
        while let next = context.dayCalendar.calendar.date(byAdding: .day, value: 1, to: cursor), next < span.end {
            if next > span.start { points.insert(next.timeIntervalSinceReferenceDate) }
            cursor = next
        }

        let sorted = points.sorted().map { Date(timeIntervalSinceReferenceDate: $0) }
        let itemKey = span.host ?? span.bundleID
        let excluded = context.excludedBundleIDs.contains(span.bundleID)
            || (span.host.map { context.excludedHosts.contains($0) } ?? false)
        let storedHost = context.neverStoreHosts ? nil : span.host
        let base = context.classifier.classify(bundleID: span.bundleID, host: span.host).category

        var out: [TimeSlice] = []
        for i in 0..<(sorted.count - 1) {
            let a = sorted[i], b = sorted[i + 1]
            guard b > a else { continue }
            let mid = a.addingTimeInterval(b.timeIntervalSince(a) / 2)

            if context.pauses.contains(where: { $0.contains(mid) }) { continue }
            if excluded { continue }

            var category = base
            var flagged = false
            var blockName: String?

            if let block = context.blocks.first(where: { $0.interval.contains(mid) }) {
                category = block.category
                flagged = true
                blockName = block.name
            } else if let meeting = context.meetings.first(where: { $0.interval.contains(mid) }) {
                category = meeting.category
                flagged = true
                blockName = meeting.name
            } else if context.overrides.contains(where: { $0.itemKey == itemKey && $0.interval.contains(mid) }) {
                category = .productive
            }

            let slice = TimeSlice(start: a, end: b, bundleID: span.bundleID, host: storedHost,
                                  category: category, flaggedMacUsed: flagged, blockName: blockName)
            // Merge with the previous piece when nothing differs (keeps rows few).
            if var last = out.last, last.category == slice.category, last.flaggedMacUsed == slice.flaggedMacUsed,
               last.blockName == slice.blockName, last.end == slice.start,
               context.dayCalendar.dayKey(for: last.start) == context.dayCalendar.dayKey(for: slice.start) {
                last.end = slice.end
                out[out.count - 1] = last
            } else {
                out.append(slice)
            }
        }
        return out
    }
}
