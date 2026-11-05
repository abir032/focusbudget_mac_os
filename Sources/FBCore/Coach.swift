import Foundation

public struct UpcomingMeeting: Equatable, Sendable {
    public var id: String
    public var title: String      // live only, never stored
    public var start: Date
    public init(id: String, title: String, start: Date) { self.id = id; self.title = title; self.start = start }
}

public enum NudgeKind: Equatable, Sendable {
    case drift(minutesLeft: Int)
    case meeting(title: String, minutes: Int)
    case cap(item: String, minutes: Int)
}

public enum NudgeCommand: Equatable, Sendable {
    case banner(kind: NudgeKind, itemKey: String)
    case notify(BudgetThreshold)
    case reminderCard
    case hideApp(itemKey: String)
}

public struct CoachContext: Sendable {
    public var now: Date
    public var dayKey: String
    public var productiveMode: Bool
    /// Do Not Disturb, a presenting app, an active block or a meeting (spec N6).
    public var suppressed: Bool
    public var frontKey: String?
    public var frontCategory: ActivityCategory?
    public var budget: BudgetState
    public var level: NudgeLevel
    public var graceDelay: TimeInterval
    public var enabledThresholds: Set<BudgetThreshold>
    public var upcomingMeeting: UpcomingMeeting?
    /// Minutes already spent today on the front item, and its cap in minutes if set.
    public var frontItemMinutes: Int
    public var frontItemCapMin: Int?

    public init(now: Date, dayKey: String, productiveMode: Bool, suppressed: Bool, frontKey: String?,
                frontCategory: ActivityCategory?, budget: BudgetState, level: NudgeLevel,
                graceDelay: TimeInterval = 15, enabledThresholds: Set<BudgetThreshold> = Set(BudgetThreshold.allCases),
                upcomingMeeting: UpcomingMeeting? = nil, frontItemMinutes: Int = 0, frontItemCapMin: Int? = nil) {
        self.now = now; self.dayKey = dayKey; self.productiveMode = productiveMode; self.suppressed = suppressed
        self.frontKey = frontKey; self.frontCategory = frontCategory; self.budget = budget; self.level = level
        self.graceDelay = graceDelay; self.enabledThresholds = enabledThresholds
        self.upcomingMeeting = upcomingMeeting; self.frontItemMinutes = frontItemMinutes; self.frontItemCapMin = frontItemCapMin
    }
}

/// Decides whether and how to nudge. Pure state machine (architecture section 8, Coach):
///
///     idle → watching → banner → cooldown (5 min per item)
///     budget crosses 50/80/100% → notification (100% also the reminder card)
///     Gentle stops there. Firm: the card returns every 2 min on a distracting app. Strict: hide the app on activation.
public struct Coach: Sendable {
    public static let bannerCooldown: TimeInterval = 5 * 60
    public static let firmInterval: TimeInterval = 2 * 60
    public static let strictCooldown: TimeInterval = 3 * 60
    public static let meetingLead: TimeInterval = 10 * 60

    private var dayKey = ""
    private var firedThresholds: Set<BudgetThreshold> = []
    private var watchingKey: String?
    private var watchingSince: Date?
    private var bannerShownForWatch = false
    private var lastBanner: [String: Date] = [:]
    private var snoozeUntil: Date?
    private var announcedMeetings: Set<String> = []
    private var lastCardAt: Date?
    private var cardSnoozedUntil: Date?
    private var backToWorkUntil: Date?
    private var strictHidOnWatch = false

    public init() {}

    public mutating func tick(_ c: CoachContext) -> [NudgeCommand] {
        var out: [NudgeCommand] = []

        if c.dayKey != dayKey {
            dayKey = c.dayKey
            firedThresholds = []
            lastBanner = [:]
            announcedMeetings = []
            lastCardAt = nil
            cardSnoozedUntil = nil
        }

        let active = c.productiveMode && !c.suppressed

        // Budget thresholds. Not marked as fired while suppressed so they still arrive later.
        if active {
            for t in BudgetThreshold.allCases where c.budget.fraction >= t.fraction && !firedThresholds.contains(t) {
                firedThresholds.insert(t)
                guard c.enabledThresholds.contains(t) else { continue }
                out.append(.notify(t))
                if t == .hundred, (cardSnoozedUntil ?? .distantPast) <= c.now {
                    out.append(.reminderCard)
                    lastCardAt = c.now
                }
            }
        }

        // Front app tracking.
        guard let key = c.frontKey, c.frontCategory == .distracting else {
            watchingKey = nil; watchingSince = nil; bannerShownForWatch = false; strictHidOnWatch = false
            return out
        }
        if watchingKey != key {
            watchingKey = key; watchingSince = c.now; bannerShownForWatch = false; strictHidOnWatch = false
        }
        guard active, let since = watchingSince else { return out }
        let exceeded = c.budget.level == .exceeded

        // Strict: hide on activation after the budget is gone.
        if exceeded, c.level == .strict, !strictHidOnWatch, (backToWorkUntil ?? .distantPast) <= c.now {
            strictHidOnWatch = true
            out.append(.hideApp(itemKey: key))
            return out
        }

        // Firm: the card returns every two minutes.
        if exceeded, c.level == .firm, let last = lastCardAt, c.now.timeIntervalSince(last) >= Self.firmInterval,
           (cardSnoozedUntil ?? .distantPast) <= c.now {
            lastCardAt = c.now
            out.append(.reminderCard)
        }

        // Banner after the grace delay.
        if !bannerShownForWatch, c.now.timeIntervalSince(since) >= c.graceDelay,
           (snoozeUntil ?? .distantPast) <= c.now,
           (backToWorkUntil ?? .distantPast) <= c.now,
           c.now.timeIntervalSince(lastBanner[key] ?? .distantPast) >= Self.bannerCooldown {
            bannerShownForWatch = true
            lastBanner[key] = c.now
            if let m = c.upcomingMeeting, !announcedMeetings.contains(m.id) {
                let lead = m.start.timeIntervalSince(c.now)
                if lead > 0 && lead <= Self.meetingLead {
                    announcedMeetings.insert(m.id)
                    out.append(.banner(kind: .meeting(title: m.title, minutes: max(1, Int((lead / 60).rounded(.up)))), itemKey: key))
                    return out
                }
            }
            if let cap = c.frontItemCapMin, c.frontItemMinutes >= cap {
                out.append(.banner(kind: .cap(item: key, minutes: cap), itemKey: key))
            } else {
                out.append(.banner(kind: .drift(minutesLeft: c.budget.remainingMinutes), itemKey: key))
            }
        }
        return out
    }

    // MARK: User responses

    public mutating func snooze(now: Date, minutes: Int = 10) {
        snoozeUntil = now.addingTimeInterval(Double(minutes) * 60)
    }

    /// "Back to work": starts the Strict cooldown and quiets banners for this item.
    public mutating func backToWork(now: Date) {
        backToWorkUntil = now.addingTimeInterval(Self.strictCooldown)
        watchingKey = nil
    }

    /// "5 more min": the reminder card stays away for five minutes.
    public mutating func extend(now: Date, minutes: Int = 5) {
        cardSnoozedUntil = now.addingTimeInterval(Double(minutes) * 60)
    }

    /// "I'm working" or "This is work": forget what we were watching.
    public mutating func reclassified() {
        watchingKey = nil; watchingSince = nil; bannerShownForWatch = false
    }

    public mutating func dismissCard(now: Date) {
        cardSnoozedUntil = now.addingTimeInterval(Self.firmInterval)
    }
}
