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
        case .generic: "Generic"
        }
    }
    public var blurb: String {
        switch self {
        case .developer: "Code editors and terminals count as work. Video sites count as distraction."
        case .designer: "Design tools count as work. Inspiration sites count as work too."
        case .writer: "Editors, notes and reference sites count as work."
        case .student: "Study tools count as work. YouTube is neutral because lectures live there."
        case .generic: "A balanced starting point you can adjust."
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

public enum AccentChoice: String, Codable, CaseIterable, Sendable, Identifiable {
    case system, blue, purple, pink, red, orange, yellow, green, graphite
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
}

public enum TonePreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case neutral, friendly, direct
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
}

public enum CompanionCharacter: String, Codable, CaseIterable, Sendable, Identifiable {
    case pip, moss, dot, none
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .pip: "Pip"
        case .moss: "Moss"
        case .dot: "Dot"
        case .none: "No companion"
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
    public var nudgeLevel: NudgeLevel = .gentle
    public var graceDelaySec = 15
    public var tone: TonePreset = .neutral
    public var notify50 = true
    public var notify80 = true
    public var notify100 = true
    public var extensionsPerDay = 2
    public var respectDND = true
    public var presentingBundleIDs: [String] = ["com.apple.iWork.Keynote", "com.microsoft.Powerpoint"]
    public var breakReminders = false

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
    public var accent: AccentChoice = .system

    // Playful layer (spec 5.8)
    public var playfulEnabled = false
    public var reducePlayful = false
    public var rewardNotifications = false
    public var rewardSounds = false
    public var companion: CompanionCharacter = .none
    public var companionName = "Pip"
    public var companionVoice = false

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
        .init(id: "gym", name: "Gym", symbol: "dumbbell", defaultMin: 120, rewarded: true),
        .init(id: "walk", name: "Walk", symbol: "figure.walk", defaultMin: 30, rewarded: true),
        .init(id: "lunch", name: "Lunch", symbol: "fork.knife", defaultMin: 60, rewarded: true),
        .init(id: "meeting", name: "Meeting", symbol: "person.2", defaultMin: 30, category: .neutral),
        .init(id: "call", name: "Call", symbol: "phone", defaultMin: 20, category: .neutral),
        .init(id: "reading", name: "Reading", symbol: "book", defaultMin: 45),
        .init(id: "study", name: "Study", symbol: "graduationcap", defaultMin: 60, category: .productive),
        .init(id: "break", name: "Break", symbol: "cup.and.saucer", defaultMin: 10)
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
