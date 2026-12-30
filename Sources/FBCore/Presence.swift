import Foundation

// Being on screen and speaking are two decisions (spec 5.10, "What always means").
// Whether it may speak is in `CrewDirector`. Low power and a low battery are in neither: they only stop the animation.

public struct PresenceFacts: Sendable, Equatable {
    public var crewOn = true
    public var range = CrewRange.perch
    /// Sent away for an hour.
    public var hidden = false
    public var fullScreen = false
    /// "Over full-screen apps" is on.
    public var overFullScreen = false
    public var presenting = false
    public var guidedBreak = false
    /// A window of the app in front already shows the character. There is never a second one.
    public var shownInApp = false
    public init() {}
}

public enum PresencePolicy {
    /// Nothing about this moment keeps it off the screen.
    public static func mayBeSeen(_ f: PresenceFacts) -> Bool {
        f.crewOn && f.range != .off && !f.hidden && !f.presenting && !f.guidedBreak && !f.shownInApp && (!f.fullScreen || f.overFullScreen && f.range.staysOnScreen)
    }
    /// "Keep on screen" is on and nothing speaks against it. Productive Mode, pauses, blocks, meetings and power play no part.
    public static func stays(_ f: PresenceFacts) -> Bool { f.range.staysOnScreen && mayBeSeen(f) }
}
