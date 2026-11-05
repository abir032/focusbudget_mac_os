import Foundation

/// Trial and Pro, spec 10.2. Pure logic; the sources (StoreKit, Keychain) sit behind protocols in the app target.
public struct TrialState: Codable, Equatable, Sendable {
    /// Whole seconds of trial time already used. Only ever grows by forward clock movement, so a clock set back freezes the trial.
    public var elapsed: TimeInterval = 0
    public var started: Date?
    /// Latest time we have seen. Never moves backwards.
    public var lastSeen: Date?
    public var endedNoticeShown = false
    public var lastDaysNotified: Int?
    public init() {}
}

public enum ProStatus: Equatable, Sendable {
    case free                    // never started a trial
    case trial(daysLeft: Int)
    case trialEnded
    case pro
}

public enum EntitlementLogic {
    public static let trialLength: TimeInterval = 14 * 86_400

    /// Move the trial clock forward. Going backwards changes nothing (rollback detection).
    public static func advance(_ state: TrialState, now: Date) -> TrialState {
        var s = state
        guard s.started != nil, let last = s.lastSeen else { return s }
        if now > last {
            s.elapsed += now.timeIntervalSince(last)
            s.lastSeen = now
        }
        return s
    }

    /// Starts the trial the first time a Pro feature is turned on. Idempotent.
    public static func start(_ state: TrialState, now: Date) -> TrialState {
        guard state.started == nil else { return advance(state, now: now) }
        var s = state
        s.started = now
        s.lastSeen = now
        s.elapsed = 0
        return s
    }

    public static func status(trial: TrialState, purchased: Bool) -> ProStatus {
        if purchased { return .pro }
        guard trial.started != nil else { return .free }
        let left = trialLength - trial.elapsed
        if left <= 0 { return .trialEnded }
        return .trial(daysLeft: Int((left / 86_400).rounded(.up)))
    }

    public static func isProUnlocked(trial: TrialState, purchased: Bool) -> Bool {
        switch status(trial: trial, purchased: purchased) {
        case .pro, .trial: true
        case .free, .trialEnded: false
        }
    }
}

/// Pro features. Locked features degrade; they never delete data (P5).
public enum ProFeature: String, CaseIterable, Sendable, Identifiable {
    case websiteTracking, escalation, scheduledBlocks, caps, monthView, weeklyReview, blockStats
    case todayPlan, widgets, playfulLayer
    public var id: String { rawValue }

    /// Pro features this build actually ships. Widgets, Focus Filter, Shortcuts and the weekly review are specified but not built yet,
    /// so they are not listed to people deciding whether to buy.
    public static var shipped: [ProFeature] { allCases.filter { $0 != .widgets && $0 != .weeklyReview } }

    public var title: String {
        switch self {
        case .websiteTracking: "Website tracking"
        case .escalation: "Firm and Strict nudges"
        case .scheduledBlocks: "Scheduled blocks"
        case .caps: "App caps"
        case .monthView: "Month view"
        case .weeklyReview: "Weekly review"
        case .blockStats: "Block stats"
        case .todayPlan: "Today plan"
        case .widgets: "Widgets, Focus Filter and Shortcuts"
        case .playfulLayer: "Playful layer"
        }
    }

    public var blurb: String {
        switch self {
        case .websiteTracking: "Shows which sites you spend time on."
        case .escalation: "Brings the reminder card back, or hides distracting apps, once the budget is gone."
        case .scheduledBlocks: "Starts recurring blocks such as Gym on its own."
        case .caps: "Caps a single app or site, such as Reddit at 15 minutes."
        case .monthView: "A calendar heatmap of your Focus Score."
        case .weeklyReview: "A Monday summary with one suggested change."
        case .blockStats: "Time spent in each block over a period."
        case .todayPlan: "Finds focus windows in your calendar and names the task to return to."
        case .widgets: "Today's score and budget on your desktop."
        case .playfulLayer: "A companion, coins and a journey earned from real work."
        }
    }
}
