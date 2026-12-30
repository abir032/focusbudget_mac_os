import Foundation

public enum Role: String, Codable, CaseIterable, Sendable, Identifiable {
    case developer, designer, writer, student, generic
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .developer: "Developer"
        case .designer: "Designer"
        case .writer: "Writer"
        case .student: "Student"
        case .generic: "Something else"
        }
    }
    public var blurb: String {
        switch self {
        case .developer: "Xcode, Terminal and GitHub count as work"
        case .designer: "Figma and Sketch count as work"
        case .writer: "Pages, Word and Notion count as work"
        case .student: "YouTube counts as neutral"
        case .generic: "A balanced start"
        }
    }
}

public enum NudgeLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    case gentle, firm, strict
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
    public var blurb: String {
        switch self {
        case .gentle: "A banner and a notification. Nothing more."
        case .firm: "After the budget runs out, a card returns every 2 minutes on distracting apps."
        case .strict: "After the budget runs out, distracting apps are hidden when you open them."
        }
    }
    public var isPro: Bool { self != .gentle }
}

public enum BudgetScope: String, Codable, CaseIterable, Sendable, Identifiable {
    case workHours, allDay
    public var id: String { rawValue }
    public var label: String { self == .workHours ? "Work hours only" : "All day" }
}

public enum DisplayMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case menuBarOnly, dockOnly, both
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .menuBarOnly: "Menu bar only"
        case .dockOnly: "Dock icon only"
        case .both: "Menu bar and Dock"
        }
    }
}

public enum AppearanceChoice: String, Codable, CaseIterable, Sendable, Identifiable {
    case system, light, dark
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
}

/// The one colour that marks what is live or chosen (UI guideline 5.1). It never means good or bad.
public enum LiveColourChoice: String, Codable, CaseIterable, Sendable, Identifiable {
    case red, system, blue, purple, pink, orange, yellow, green, graphite, ink
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .red: "Red (default)"
        case .system: "System accent"
        default: rawValue.capitalized
        }
    }
}

/// What the place behind the window does (spec PL1 to PL4).
public enum SceneChoice: String, Codable, CaseIterable, Sendable, Identifiable {
    case clock, daytime, off
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .clock: "Follow the clock"
        case .daytime: "Always daytime"
        case .off: "Off"
        }
    }
}

public enum TonePreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case neutral, friendly, direct
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
}

/// How far the character may go on the desktop (spec CH2 and CH14). The screen shows it as one switch and a second choice.
public enum CrewRange: String, Codable, CaseIterable, Sendable, Identifiable {
    case errands, perch, off
    public var id: String { rawValue }
    /// "Keep on screen" is on.
    public var staysOnScreen: Bool { self == .perch }
    public var label: String {
        switch self {
        case .errands: "Only for reminders"
        case .perch: "Keep on screen"
        case .off: "Never"
        }
    }
}

/// What the character may say in person. Anything switched off still arrives as a card or a notification.
public enum CrewTopic: String, Codable, CaseIterable, Sendable, Identifiable {
    case drift, budget, meetings, tasks, blocks, breaks
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .drift: "When you drift"
        case .budget: "Budget at 50, 80 and 100 percent"
        case .meetings: "Ten minutes before a meeting"
        case .tasks: "The next task"
        case .blocks: "When a block ends"
        case .breaks: "Break suggestions"
        }
    }
}

public struct WorkHours: Codable, Hashable, Sendable {
    public var startMinute: Int
    public var endMinute: Int
    public init(startMinute: Int = 9 * 60, endMinute: Int = 17 * 60 + 30) {
        self.startMinute = startMinute
        self.endMinute = endMinute
    }
    public var lengthMinutes: Int { max(0, endMinute - startMinute) }
}

public struct AppSettings: Codable, Equatable, Sendable {
    // Onboarding
    public var onboardingDone = false
    public var role: Role = .generic

    // Productive Mode and nudges
    public var productiveMode = true
    /// Turn Productive Mode on when work hours begin.
    public var modeInWorkHours = false
    public var nudgeLevel: NudgeLevel = .gentle
    public var graceDelaySec = 15
    public var tone: TonePreset = .neutral
    public var notify50 = false
    public var notify80 = true
    public var notify100 = true
    public var extensionsPerDay = 2
    public var respectDND = true
    public var presentingBundleIDs: [String] = ["com.apple.iWork.Keynote", "com.microsoft.Powerpoint"]
    public var breakReminders = true

    // Budget
    public var weekdayBudgetMin = 60
    public var weekendBudgetMin = 90
    public var scope: BudgetScope = .workHours
    public var workHours = WorkHours()
    public var appCaps: [String: Int] = [:]   // item key -> minutes per day (Pro)

    // Tracking
    public var idleThresholdMin = 3
    public var dayStartHour = 4
    public var trackingScheduleOnly = false
    public var trackingWeekdays: [Int] = [2, 3, 4, 5, 6]     // Calendar weekday numbers, Monday to Friday
    public var neverStoreHosts = false
    public var neverStoreAppDetail = false
    public var websiteTracking = false
    public var retentionDays = 90        // 0 = forever
    public var excludedBundleIDs: [String] = []
    public var excludedHosts: [String] = []
    public var countWhileIdleBundleIDs: [String] = [
        "com.apple.QuickTimePlayerX", "com.apple.TV", "org.videolan.vlc", "us.zoom.xos",
        "com.microsoft.teams2", "com.apple.FaceTime", "com.apple.iWork.Keynote", "com.microsoft.Powerpoint"
    ]
    public var awayPromptMin = 10

    // Menu bar and window
    public var menuBarShowsText = false
    public var displayMode: DisplayMode = .menuBarOnly
    public var launchAtLogin = false
    public var hotkeyLetter = "F"                            // with Control and Option (spec N1)
    public var weeklyReview = true
    public var appearance: AppearanceChoice = .system
    public var liveColour: LiveColourChoice = .red
    public var scene: SceneChoice = .clock

    // Playful layer (spec 5.8)
    public var playfulEnabled = false
    public var reducePlayful = false
    public var rewardNotifications = false
    public var rewardSounds = false

    // The Crew (spec 5.10)
    public var crewOn = false
    public var crewLook = CrewMember.mina.look
    public var crewRange: CrewRange = .errands
    /// "Moves around", while it is kept on screen.
    public var crewPace: CrewPace = .sometimes
    /// Height of the character on the desktop, in points.
    public var crewSize = 96
    public static let crewSizes = 64...200
    public var crewOverFullScreen = false
    public var commandLetter = "C"                           // with Control and Option (spec CH15)
    public var temperament: Temperament = .calm
    public var crewTopics: [CrewTopic] = CrewTopic.allCases
    public var crewSounds = false
    public var activityCorner = true

    // Today plan (spec 5.9)
    public var calendarEnabled = false
    public var remindersEnabled = false
    public var calendarIDs: [String] = []
    public var listIDs: [String] = []
    public var windowMinLenMin = 45
    public var bufferMin = 5
    public var autoProductiveMode = true
    public var meetingAwareBudget = false
    public var markDoneEnabled = false
    public var treatTentativeAsBusy = true
    public var endOfDaySummary = false
    public var allDayAsBusyCalendarIDs: [String] = []

    public init() {}

    /// Reads saved settings on top of the defaults, one key at a time. A field added or changed in a later version keeps
    /// its default instead of making every saved choice unreadable.
    public static func reading(_ data: Data) -> AppSettings {
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        guard var saved = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var merged = (try? encoder.encode(AppSettings())).flatMap({ try? JSONSerialization.jsonObject(with: $0) }) as? [String: Any]
        else { return AppSettings() }
        func read(_ object: [String: Any]) -> AppSettings? {
            (try? JSONSerialization.data(withJSONObject: object)).flatMap { try? decoder.decode(AppSettings.self, from: $0) }
        }
        // Up to 0.5 the companion was one of three animals. Whoever had one keeps company.
        if let old = saved["companion"] as? String, old != "none", saved["crewOn"] == nil { merged["crewOn"] = true }
        // Up to 0.12 strolling was a place of its own.
        if saved["crewRange"] as? String == "roam" { saved["crewRange"] = CrewRange.perch.rawValue }
        let all = merged.merging(saved.filter { merged[$0.key] != nil }) { $1 }
        if let s = read(all) { return s }
        for (key, value) in saved where merged[key] != nil {
            var next = merged
            next[key] = value
            if read(next) != nil { merged = next }
        }
        return read(merged) ?? AppSettings()
    }

    public func budgetMinutes(on date: Date, calendar: Calendar = .current) -> Int {
        calendar.isDateInWeekend(date) ? weekendBudgetMin : weekdayBudgetMin
    }
}

// MARK: - Blocks (spec 5.5)

public struct BlockTemplate: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var symbol: String
    public var defaultMin: Int
    /// Category the block logs: offline, or productive for "Study".
    public var category: ActivityCategory
    /// Completing 30+ minutes of this block earns coins (Gym, Walk, Lunch).
    public var rewarded: Bool

    public init(id: String, name: String, symbol: String, defaultMin: Int, category: ActivityCategory = .offline, rewarded: Bool = false) {
        self.id = id; self.name = name; self.symbol = symbol
        self.defaultMin = defaultMin; self.category = category; self.rewarded = rewarded
    }

    public static let presets: [BlockTemplate] = [
        .init(id: "gym", name: "Gym", symbol: "dumbbell", defaultMin: 90, rewarded: true),
        .init(id: "walk", name: "Walk", symbol: "figure.walk", defaultMin: 30, rewarded: true),
        .init(id: "lunch", name: "Lunch", symbol: "fork.knife", defaultMin: 60, rewarded: true),
        .init(id: "break", name: "Break", symbol: "cup.and.saucer", defaultMin: 15),
        .init(id: "meeting", name: "Meeting", symbol: "video", defaultMin: 30, category: .neutral),
        .init(id: "call", name: "Call", symbol: "phone", defaultMin: 20, category: .neutral),
        .init(id: "reading", name: "Reading", symbol: "book", defaultMin: 45),
        .init(id: "study", name: "Study", symbol: "graduationcap", defaultMin: 60, category: .productive)
    ]
}

public struct BlockInstance: Codable, Hashable, Sendable, Identifiable {
    public var id: Int64
    public var templateID: String?
    public var name: String
    public var symbol: String
    public var category: ActivityCategory
    public var rewarded: Bool
    public var start: Date
    public var end: Date?
    public var plannedMin: Int?     // nil means "until I stop"
    public var source: String       // manual | calendar | schedule

    public init(id: Int64 = 0, templateID: String?, name: String, symbol: String, category: ActivityCategory,
                rewarded: Bool, start: Date, end: Date? = nil, plannedMin: Int?, source: String = "manual") {
        self.id = id; self.templateID = templateID; self.name = name; self.symbol = symbol
        self.category = category; self.rewarded = rewarded; self.start = start; self.end = end
        self.plannedMin = plannedMin; self.source = source
    }

    public func effectiveEnd(now: Date) -> Date {
        if let end { return end }
        if let plannedMin { return min(now, start.addingTimeInterval(Double(plannedMin) * 60)) }
        return now
    }

    public var plannedEnd: Date? { plannedMin.map { start.addingTimeInterval(Double($0) * 60) } }
}

public struct ScheduledBlock: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var templateID: String
    public var weekdays: [Int]      // 1 = Sunday ... 7 = Saturday (Calendar weekday)
    public var startMinute: Int
    public var durationMin: Int
    public init(id: String = UUID().uuidString, templateID: String, weekdays: [Int], startMinute: Int, durationMin: Int) {
        self.id = id; self.templateID = templateID; self.weekdays = weekdays
        self.startMinute = startMinute; self.durationMin = durationMin
    }
}

public struct CalendarRule: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var keyword: String
    public var templateID: String
    public init(id: String = UUID().uuidString, keyword: String, templateID: String) {
        self.id = id; self.keyword = keyword; self.templateID = templateID
    }
}
