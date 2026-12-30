import Foundation

// Who says what, and how (spec 5.10). Pure rules: the app supplies the facts and carries out the answer.

// MARK: - Activities

public enum CrewActivity: String, CaseIterable, Sendable, Identifiable {
    case stretch, water, walk, task
    public var id: String { rawValue }
    /// Minutes it takes. The next task has no fixed length.
    public var minutes: Int? { switch self { case .stretch: 2; case .water: 1; case .walk: 10; case .task: nil } }
    public func label(wheelchair: Bool) -> String {
        switch self {
        case .stretch: "Stretch"
        case .water: "Water"
        case .walk: wheelchair ? "Get some air" : "Walk"
        case .task: "Next task"
        }
    }
    public var gesture: CrewGesture { switch self { case .stretch: .stretch; case .water: .drink; case .walk: .walk; case .task: .card } }
    public var symbol: String { switch self { case .stretch: "figure.flexibility"; case .water: "waterbottle"; case .walk: "figure.walk"; case .task: "checklist" } }
}

public enum ActivityPicker {
    /// Seconds at the Mac since the last pause of five minutes or more, or since the last offline block.
    public static func workedWithoutBreak(_ slices: [TimeSlice], now: Date) -> TimeInterval {
        var from = now
        for s in slices.sorted(by: { $0.start > $1.start }) {
            if s.category == .offline { if s.duration >= 60 { break } else { continue } }
            if from.timeIntervalSince(s.end) >= 300 { break }
            from = min(from, s.start)
        }
        return now.timeIntervalSince(from)
    }

    public static func fits(_ a: CrewActivity, minutesToMeeting: Double?) -> Bool {
        guard let left = minutesToMeeting, let need = a.minutes else { return true }
        return left > Double(need) + 1
    }

    /// First match wins. Nothing that would run into the next meeting is suggested.
    public static func pick(worked: TimeInterval, minutesToMeeting: Double?, hasFocusList: Bool) -> CrewActivity? {
        func fits(_ a: CrewActivity) -> Bool { Self.fits(a, minutesToMeeting: minutesToMeeting) }
        if let m = minutesToMeeting, m <= 10, fits(.water) { return .water }
        if worked >= 90 * 60, (minutesToMeeting ?? .infinity) >= 15, fits(.walk) { return .walk }
        if worked >= 45 * 60, fits(.stretch) { return .stretch }
        if worked >= 180 * 60, fits(.water) { return .water }
        return hasFocusList ? .task : nil
    }
}

/// A short guided break. Counts down by itself; pausing stops the clock.
public struct BreakSession: Equatable, Sendable {
    public struct Step: Equatable, Sendable { public var gesture: CrewGesture; public var words: String; public var seconds: Double }
    public let activity: CrewActivity
    public let steps: [Step]
    public private(set) var elapsed = 0.0
    public var paused = false

    public init(_ a: CrewActivity, wheelchair: Bool) {
        activity = a
        switch a {
        case .stretch:
            steps = [Step(gesture: .stretch, words: "Reach up, then lean each way", seconds: 40),
                     Step(gesture: .reachSide, words: "One arm over, then the other", seconds: 40),
                     Step(gesture: .stretch, words: "Once more, and breathe out slowly", seconds: 40)]
        case .water: steps = [Step(gesture: .drink, words: "A full glass, away from the screen", seconds: 60)]
        case .walk: steps = [Step(gesture: .walk, words: wheelchair ? "Anywhere but here" : "Anywhere but this chair", seconds: 600)]
        case .task: steps = []
        }
    }
    public var total: Double { steps.reduce(0) { $0 + $1.seconds } }
    public var left: Double { max(0, total - elapsed) }
    public var done: Bool { elapsed >= total }
    public var index: Int {
        var end = 0.0
        for (i, s) in steps.enumerated() { end += s.seconds; if elapsed < end { return i } }
        return max(0, steps.count - 1)
    }
    public mutating func pass(_ dt: Double) { if !paused { elapsed = min(total, elapsed + dt) } }
}

// MARK: - Messages

public enum CrewKind: Equatable, Sendable {
    case drift, cap, usedUp, meeting, task, windowEnd, threshold(Int), blockDone, breakDue, balancedDay

    /// Lower goes first.
    public var priority: Int {
        switch self {
        case .meeting: 1
        case .usedUp: 2
        case .drift, .cap: 3
        case .blockDone: 4
        case .task, .windowEnd: 5
        case .threshold: 6
        case .breakDue, .balancedDay: 7
        }
    }
    public var topic: CrewTopic {
        switch self {
        case .drift, .cap: .drift
        case .usedUp, .threshold: .budget
        case .meeting: .meetings
        case .task, .windowEnd: .tasks
        case .blockDone: .blocks
        case .breakDue, .balancedDay: .breaks
        }
    }
    public var gesture: CrewGesture {
        switch self {
        case .drift, .cap: .tapCapsule
        case .threshold: .holdUp
        case .usedUp: .turnOver
        case .meeting: .tapWrist
        case .task: .card
        case .windowEnd: .wave
        case .blockDone: .back
        case .breakDue: .stretch
        case .balancedDay: .stamp
        }
    }
    /// The used-up message stays until it is answered.
    public var secondsOnScreen: Double? { self == .usedUp ? nil : 8 }
    /// Meetings and the used-up budget may come sooner than ten minutes after the last errand.
    var urgent: Bool { priority <= 2 }
    /// Messages that need an answer become a card when the character cannot bring them; the rest become a notification.
    public var needsAnswer: Bool { [.drift, .cap, .usedUp, .meeting, .task].contains(self) }
}

public enum CrewAnswer: String, Sendable { case backToWork, thisIsWork, fiveMore, gotIt, startTask, notNow, fifteenMore, takeBreak, later }

public struct CrewMessage: Equatable, Sendable, Identifiable {
    public struct Button: Equatable, Sendable { public var title: String; public var answer: CrewAnswer
        public init(_ title: String, _ answer: CrewAnswer) { self.title = title; self.answer = answer } }
    public var id = UUID()
    public var kind: CrewKind
    public var lines: [String]
    public var buttons: [Button]
    public var made: Date
    public init(kind: CrewKind, lines: [String], buttons: [Button], made: Date) { self.kind = kind; self.lines = lines; self.buttons = buttons; self.made = made }
    public var text: String { lines.joined(separator: " ") }
}

/// Fixed wording (Appendix G). Temperament changes the used-up line only in tone, never in content.
public enum CrewLines {
    public static func drift(minutes: Int, app: String?, tone: TonePreset, now: Date) -> CrewMessage {
        let left = minutes == 1 ? "1 minute left." : "\(minutes) minutes left."
        let back = app.map { "Back to \($0)?" } ?? "Back to work?"
        let lines: [String] = switch tone { case .neutral: [left, back]; case .friendly: ["Still \(left)", back]; case .direct: [left, app.map { "Back to \($0)." } ?? "Back to work."] }
        return CrewMessage(kind: .drift, lines: lines, buttons: [.init("Back to work", .backToWork), .init("This is work", .thisIsWork)], made: now)
    }
    public static func cap(item: String, minutes: Int, now: Date) -> CrewMessage {
        CrewMessage(kind: .cap, lines: ["\(item) passed its \(minutes) minutes."], buttons: [.init("Back to work", .backToWork), .init("This is work", .thisIsWork)], made: now)
    }
    public static func usedUp(budget: Int, task: String?, extensions: Int, temperament: Temperament, now: Date) -> CrewMessage {
        let first = switch temperament { case .calm: "That’s today’s \(budget) minutes."; case .lively: "And that’s the \(budget)! Good run."; case .dry: "\(budget) of \(budget). Neat." }
        return CrewMessage(kind: .usedUp, lines: [first] + (task.map { ["Now: \($0)."] } ?? []),
                           buttons: [.init("Back to work", .backToWork)] + (extensions > 0 ? [.init("5 more minutes", .fiveMore)] : [.init("This is work", .thisIsWork)]), made: now)
    }
    public static func meeting(title: String, start: String, now: Date) -> CrewMessage {
        CrewMessage(kind: .meeting, lines: ["\(title) at \(start)."], buttons: [.init("Got it", .gotIt)], made: now)
    }
    public static func threshold(_ percent: Int, left: Int, now: Date) -> CrewMessage {
        CrewMessage(kind: .threshold(percent), lines: [left == 1 ? "1 minute left today." : "\(left) minutes left today."], buttons: [], made: now)
    }
    public static func task(_ title: String, until: String, now: Date) -> CrewMessage {
        CrewMessage(kind: .task, lines: ["Now: \(title).", "Free until \(until)."], buttons: [.init("Start", .startTask), .init("Not now", .notNow)], made: now)
    }
    /// Only that it ended. How much was done in it is never mentioned.
    public static func windowEnd(now: Date) -> CrewMessage {
        CrewMessage(kind: .windowEnd, lines: ["That’s the end of this focus window."], buttons: [], made: now)
    }
    public static func blockDone(_ name: String, now: Date) -> CrewMessage {
        CrewMessage(kind: .blockDone, lines: ["\(name)’s done."], buttons: [.init("Back to it", .backToWork), .init("15 more minutes", .fifteenMore)], made: now)
    }
    public static func breakDue(minutes: Int, now: Date) -> CrewMessage {
        CrewMessage(kind: .breakDue, lines: ["\(minutes) minutes straight.", "Two away from the screen?"], buttons: [.init("Stretch", .takeBreak), .init("Later", .later)], made: now)
    }
    public static func balanced(now: Date) -> CrewMessage { CrewMessage(kind: .balancedDay, lines: ["That’s a balanced day."], buttons: [], made: now) }
}

// MARK: - Director

public struct CrewFacts: Sendable {
    public var now: Date
    public var dayKey: String
    public var crewOn: Bool
    public var range: CrewRange
    public var topics: Set<CrewTopic>
    /// ⌃⌥H, a full-screen app, a meeting or block, Do Not Disturb or Low Power Mode.
    public var mayAppear: Bool
    public var secondsSinceInput: Double
    public init(now: Date, dayKey: String, crewOn: Bool, range: CrewRange, topics: Set<CrewTopic>, mayAppear: Bool, secondsSinceInput: Double) {
        self.now = now; self.dayKey = dayKey; self.crewOn = crewOn; self.range = range; self.topics = topics; self.mayAppear = mayAppear; self.secondsSinceInput = secondsSinceInput
    }
}

public enum CrewDelivery: Equatable, Sendable { case inPerson(CrewMessage), card(CrewMessage), notification(CrewMessage) }

/// One queue and one messenger. Every message ends in exactly one delivery.
public struct CrewDirector: Sendable {
    public static let errandGap: TimeInterval = 600
    public static let perDay = 8
    public static let stale: TimeInterval = 60
    public static let typingPause = 2.0

    public private(set) var queue: [CrewMessage] = []
    public private(set) var current: CrewMessage?
    private var lastErrand = Date.distantPast
    private var saidToday = 0
    private var ignoredInARow = 0
    private var day = ""

    public init() {}

    /// Three messages in a row ignored: it stays quiet until tomorrow and cards take over.
    public var quietToday: Bool { ignoredInARow >= 3 }

    public mutating func add(_ m: CrewMessage) {
        queue.removeAll { $0.kind == m.kind }
        queue.append(m)
        queue.sort { ($0.kind.priority, $0.made) < ($1.kind.priority, $1.made) }
    }
    /// Drops what is no longer true.
    public mutating func drop(where gone: (CrewKind) -> Bool) { queue.removeAll { gone($0.kind) } }

    public mutating func next(_ f: CrewFacts) -> [CrewDelivery] {
        if f.dayKey != day { day = f.dayKey; saidToday = 0; ignoredInARow = 0 }
        var out: [CrewDelivery] = []
        func plain(_ m: CrewMessage) -> CrewDelivery { m.kind.needsAnswer ? .card(m) : .notification(m) }

        var waiting: [CrewMessage] = []
        for m in queue {
            let able = f.crewOn && f.range != .off && f.mayAppear && f.topics.contains(m.kind.topic) && !quietToday && saidToday < Self.perDay
            if !able { out.append(plain(m)); continue }
            if f.now.timeIntervalSince(m.made) > Self.stale { out.append(.notification(m)); continue }
            waiting.append(m)
        }
        queue = waiting
        guard current == nil, f.secondsSinceInput >= Self.typingPause,
              let m = queue.first(where: { $0.kind.urgent || f.now.timeIntervalSince(lastErrand) >= Self.errandGap }) else { return out }
        queue.removeAll { $0.id == m.id }
        // A meeting and a drift at the same moment are one errand, about the meeting.
        if m.kind == .meeting { queue.removeAll { $0.kind == .drift || $0.kind == .cap } }
        current = m; lastErrand = f.now; saidToday += 1
        out.append(.inPerson(m))
        return out
    }

    public enum Ending: String, Sendable { case answered, ignored, cancelled }
    public mutating func finished(_ e: Ending) {
        guard let m = current else { return }
        current = nil
        switch e {
        case .answered: ignoredInARow = 0
        case .ignored: if !m.buttons.isEmpty { ignoredInARow += 1 }
        case .cancelled: break
        }
    }
}

/// What it says when it is touched (spec 5.12). Never about how the time was spent.
public enum CrewVoice {
    public enum Moment: String, Sendable { case hello, yes, again, cross, ignore, pet, forgiven, carry, dizzy, shake, chart, bin, window, home, floor, water, wait, sorry, hard, exported, tucked
        /// By itself, or because it was asked to move. About itself or the place, never about the work.
        case thinking, tea, stretched, looking, jumped, sat, laptop, here, noWindow }
    public static func line(_ m: Moment, _ who: CrewMember) -> String {
        func p(_ mina: String, _ arif: String, _ noor: String, _ jo: String) -> String { switch who { case .mina: mina; case .arif: arif; case .noor: noor; case .jo: jo } }
        return switch m {
        case .hello: p("Hello.", "You called.", "Hi! There you are.", "Right. I’m here.")
        case .tucked: p("I’ll wait here.", "Good spot. I’ll wait.", "I’ll be right here!", "I’m around the corner.")
        case .yes: p("Yes?", "Mm?", "Hi! Yes?", "What’s up?")
        case .again: p("Still here.", "Still me.", "Still listening!", "Yep. Still here.")
        case .cross: p("I felt the first one.", "Three clicks. Noted.", "Okay, that’s plenty.", "Easy with the clicking.")
        case .ignore: p("I’ll wait.", "I’m not a button.", "I’m going to look over there.", "Not answering that.")
        case .pet: p("That’s nice.", "Fine. Carry on.", "Oh, lovely.", "All right, that’s good.")
        case .forgiven: p("All right. We’re fine.", "Forgiven. Mostly.", "Okay, friends again.", "Fair enough. We’re good.")
        case .carry: p("Where are we going?", "I do have legs.", "Ooh, a lift!", "Put me somewhere sensible.")
        case .dizzy: p("One moment.", "The room is moving.", "Whoa, everything’s spinning.", "Give me a second.")
        case .shake: p("Please don’t shake me.", "Let’s not do that again.", "Once was enough!", "Never do that again.")
        case .chart: p("I’d be standing on your numbers.", "These are your numbers. I’ll move.", "Oops, I’m on your chart.", "Can’t stand here. Numbers.")
        case .bin: p("That’s the bin.", "The bin. Subtle.", "Hey, that’s the bin!", "Not the bin.")
        case .window: p("Good view.", "Better seat than mine.", "I can see everything!", "This’ll do.")
        case .home: p("My favourite spot.", "Ah. The usual.", "My favourite spot, yes.", "There we go. My spot.")
        case .floor: p("Here is fine.", "The floor. Classic.", "Here works too.", "Here’s fine.")
        case .water: p("That was cold.", "I’m told it’s refreshing.", "Cold, cold, cold.", "Right. Very funny.")
        case .hard: "Softer next time."
        case .thinking: p("One idea at a time.", "Hmm. No.", "Ooh, wait. No, gone.", "Let me think.")
        case .tea: p("Tea. That’s better.", "Tea. Very important.", "Tea time!", "Needed that.")
        case .stretched: p("That’s better.", "My back says thanks.", "Your turn?", "Right. Loosened up.")
        case .looking: p("Nice light today.", "Still here.", "Hi!", "All good here.")
        case .jumped: p("Better view.", "Made it. Barely.", "Hup! Made it!", "This is a good spot.")
        case .sat: p("I’ll sit here a while.", "A window seat.", "Comfy up here!", "I’ll sit here.")
        case .laptop: p("I’ll work too.", "Typing. Very busy.", "Let’s both type!", "Laptop’s out.")
        case .here: p("Here.", "You called.", "Here I am!", "Here. What’s up?")
        case .noWindow: p("There’s no window to sit on.", "No window to sit on.", "I need a window to sit on!", "No free window. I’ll stand.")
        case .exported: p("Done. It’s all in the folder.", "Exported. All of it.", "Done! It’s all there.", "Sorted. It’s in the folder.")
        case .wait: p("Any minute now.", "Take your time, disk.", "Come on, nearly there.", "It’s thinking about it.")
        case .sorry: p("It didn’t save. Nothing is lost.", "Didn’t save. Nothing lost.", "It didn’t work, but nothing is lost.", "Didn’t save. You’ve lost nothing.")
        }
    }
    public static func backedUp(_ days: Int, _ who: CrewMember) -> String {
        switch who {
        case .mina: "Done. All \(days) days."
        case .arif: "\(days) days. All of them."
        case .noor: "All \(days) days are safe!"
        case .jo: "Sorted. \(days) days."
        }
    }
}
