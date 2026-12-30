import Foundation

// What the character does by itself between reminders (spec 0.13, "Moves around"). Pure rules: no windows, no drawing and no statistics.

/// How often it moves by itself. Free for everyone.
public enum CrewPace: String, Codable, CaseIterable, Sendable, Identifiable {
    case never, sometimes, often
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
    /// Seconds between two small gestures.
    public var gestureGap: ClosedRange<Double> { self == .often ? 30...90 : 60...180 }
    /// Seconds between two changes of place.
    public var moveGap: ClosedRange<Double> { self == .often ? 120...300 : 360...720 }
    /// Lines an hour that nobody asked for.
    public var linesPerHour: Int { switch self { case .never: 0; case .sometimes: 2; case .often: 4 } }
}

public struct RoamFacts: Sendable {
    public var now: Date
    public var pace: CrewPace
    /// Since the last key, scroll or drag. Moving the mouse does not count.
    public var secondsSinceInput: Double
    /// A meeting, a call or Do Not Disturb.
    public var quiet: Bool
    /// Low Power Mode, a battery under 20% or Reduce Motion.
    public var saving: Bool
    /// A focus session runs.
    public var focusing: Bool
    /// Sitting on the edge of a window.
    public var seated: Bool
    /// The laptop is on its knees.
    public var laptop: Bool
    public init(now: Date, pace: CrewPace, secondsSinceInput: Double, quiet: Bool = false, saving: Bool = false, focusing: Bool = false, seated: Bool = false, laptop: Bool = false) {
        self.now = now; self.pace = pace; self.secondsSinceInput = secondsSinceInput; self.quiet = quiet; self.saving = saving
        self.focusing = focusing; self.seated = seated; self.laptop = laptop
    }
}

public enum RoamStep: Equatable, Sendable {
    case gesture(CrewIdle)
    /// To another place, or along the one it is on.
    case move
    /// To a window, to sit there with the laptop. Once in a focus session.
    case settleToWork
}

/// What it can be asked to do with itself.
public enum CrewWish: Equatable, Sendable { case sit, work, come, elsewhere }

/// The small things it does where it is.
public enum CrewIdle: String, CaseIterable, Sendable {
    case think, tea, stretch, look
    public var seconds: Double { switch self { case .think: 3.8; case .tea: 6; case .stretch: 7; case .look: 3.6 } }
    public var gesture: CrewGesture { switch self { case .think: .think; case .tea: .tea; case .stretch: .stretch; case .look: .look } }
    public var moment: CrewVoice.Moment { switch self { case .think: .thinking; case .tea: .tea; case .stretch: .stretched; case .look: .looking } }
}

public struct RoamEngine: Sendable {
    public static let inputPause = 5.0

    private var nextGesture: Date?
    private var nextMove: Date?
    private var pace: CrewPace?
    private var settled = false
    private var lastIdle: CrewIdle?
    private var said: [Date] = []

    public init() {}

    public static func keepsStill(_ f: RoamFacts) -> Bool { f.pace == .never || f.secondsSinceInput < inputPause || f.quiet || f.saving }

    /// What to do now, if anything. Asked about once a second.
    public mutating func next(_ f: RoamFacts, using g: inout some RandomNumberGenerator) -> RoamStep? {
        if !f.focusing { settled = false }
        if pace != f.pace || nextGesture == nil { pace = f.pace; plan(f, using: &g) }
        guard !Self.keepsStill(f) else { return nil }
        if f.focusing, !settled { settled = true; plan(f, using: &g); return f.laptop && f.seated ? nil : .settleToWork }
        if !f.focusing, let t = nextMove, f.now >= t { plan(f, using: &g); return .move }
        guard let t = nextGesture, f.now >= t else { return nil }
        nextGesture = f.now.addingTimeInterval(.random(in: f.pace.gestureGap, using: &g))
        let idle = CrewIdle.allCases.filter { $0 != lastIdle }.randomElement(using: &g)!
        lastIdle = idle
        return .gesture(idle)
    }

    /// It was moved, spoken to or put somewhere: both waits start again.
    public mutating func plan(_ f: RoamFacts, using g: inout some RandomNumberGenerator) {
        nextGesture = f.now.addingTimeInterval(.random(in: f.pace.gestureGap, using: &g))
        nextMove = f.now.addingTimeInterval(.random(in: f.pace.moveGap, using: &g))
    }

    /// Whether it may say a line nobody asked for. Counts the line when it may.
    public mutating func maySpeak(_ f: RoamFacts) -> Bool {
        said = said.filter { f.now.timeIntervalSince($0) < 3600 }
        guard !Self.keepsStill(f), !f.focusing, said.count < f.pace.linesPerHour else { return false }
        said.append(f.now)
        return true
    }
}

/// Where it can stand and how it gets there. Plain numbers, no windows.
public enum RoamMap {
    /// The parts of an edge that nothing covers and that are wide enough to stand on.
    public static func open(_ edge: ClosedRange<Double>, covered: [ClosedRange<Double>], atLeast width: Double) -> [ClosedRange<Double>] {
        var out: [ClosedRange<Double>] = [], from = edge.lowerBound
        for c in covered.sorted(by: { $0.lowerBound < $1.lowerBound }) where c.upperBound > from && c.lowerBound < edge.upperBound {
            if c.lowerBound - from >= width { out.append(from...c.lowerBound) }
            from = max(from, c.upperBound)
        }
        if edge.upperBound - from >= width { out.append(from...edge.upperBound) }
        return out
    }
    public static func nearest(_ x: Double, in r: ClosedRange<Double>) -> Double { min(r.upperBound, max(r.lowerBound, x)) }
    /// A longer jump takes longer, within reason.
    public static func hopSeconds(heights: Double) -> Double { min(1.1, 0.55 + heights * 0.06) }
}
