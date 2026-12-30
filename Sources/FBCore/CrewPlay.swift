import Foundation

// Playing with the character (spec 5.12): what it does where it is dropped. No drawing and no windows.

public enum DropPlace: Sendable, Equatable {
    /// The pier, or the spot it was put on before.
    case home
    case window
    /// The Dock or the bottom of the screen.
    case floor
    /// The app's own numbers. It moves off by itself.
    case chart
    case water
}

public struct PlayAnswer: Sendable, Equatable {
    public var feeling: CrewFeeling
    public var line: CrewVoice.Moment?
    public var seconds: Double
    public init(_ feeling: CrewFeeling, _ line: CrewVoice.Moment?, _ seconds: Double) { self.feeling = feeling; self.line = line; self.seconds = seconds }
}

public enum CrewPlay {
    /// Heights are shares of the figure's own height, so every size falls alike.
    public static let gravity = 12.0
    public static let hardFall = 1.6
    public static let hopSeconds = 0.78
    public static let crouchSeconds = 0.26
    public static let carryLineAfter = 1.6
    /// How near to the old spot counts as the same spot, as a share of the edge.
    public static let homeWidth = 0.05

    /// What it feels and says after landing, one after the other.
    public static func landed(on place: DropPlace, fallen: Double, mood: inout MoodEngine) -> [PlayAnswer] {
        if mood.landed() { return [PlayAnswer(.dizzy, .dizzy, 2.4), PlayAnswer(.annoyed, .shake, 3.4)] }
        switch place {
        case .water:
            mood.annoy(0.45)
            return [PlayAnswer(.notAmused, .water, 3)]
        case .chart: return [PlayAnswer(.impatient, .chart, 1.3)]
        default: break
        }
        if fallen > hardFall { mood.annoy(0.15); return [PlayAnswer(.wince, .hard, 2.2)] }
        switch place {
        case .home: mood.soothe(0.3); return [PlayAnswer(.happy, .home, 2.8)]
        case .window: return [PlayAnswer(.happy, .window, 2.4)]
        default: return [PlayAnswer(.calm, .floor, 1.8)]
        }
    }

    /// Speed at the moment of letting go, from the last places of the cursor. In figure heights per second, and never wild.
    public static func throwSpeed(_ path: [(t: Double, x: Double, y: Double)], size: Double) -> (x: Double, y: Double) {
        guard let b = path.last, let a = path.first(where: { b.t - $0.t < 0.12 }), b.t > a.t, size > 0 else { return (0, 0) }
        let dt = max(0.016, b.t - a.t)
        return (max(-3.3, min(3.3, (b.x - a.x) / dt / size)), max(-3.7, min(3.7, (b.y - a.y) / dt / size)))
    }

    /// Height above the straight line during a hop, `p` from 0 to 1.
    public static func hopHeight(_ p: Double, rise: Double) -> Double { 4 * max(0.45, rise * 0.35 + 0.55) * p * (1 - p) }
}

/// The last spot it was put on: a display, an edge and a percentage, never pixels or a window's name.
public struct CrewPerch: Codable, Equatable, Sendable {
    public var onWindow: Bool
    public var share: Double
    /// The display it was put on. Missing or gone means the main one.
    public var display: String?
    /// Leaning in from the left (-1) or right (1) side of the display (CH18).
    public var tuck: Int?
    public init(onWindow: Bool, share: Double, display: String? = nil, tuck: Int? = nil) { self.tuck = tuck; self.onWindow = onWindow; self.share = max(0, min(1, share)); self.display = display }
    public func near(_ o: CrewPerch) -> Bool { onWindow == o.onWindow && tuck == nil && o.tuck == nil && (display == nil || o.display == nil || display == o.display) && abs(share - o.share) < CrewPlay.homeWidth }
}
