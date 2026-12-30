import Foundation

// The Crew (spec 5.10 and 5.12): looks, joints, gestures and feelings. Pure data: no drawing and no statistics.
// Joint angles come from the package's rig (04-character/parts-source). One drawing unit is 1/340 of the figure's frame.

public enum HairStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case bob, curls, bun, hijab, turban
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
    public var isHeadwear: Bool { self == .hijab || self == .turban }
}

public enum CrewMember: String, Codable, CaseIterable, Sendable, Identifiable {
    case mina, arif, noor, jo
    public var id: String { rawValue }
    public var name: String { rawValue.capitalized }
    public var character: String {
        switch self {
        case .mina: "Calm. Says it once."
        case .arif: "Dry. Means well."
        case .noor: "Lively. Glad to see you."
        case .jo: "Blunt. On your side."
        }
    }
    public var temperament: Temperament {
        switch self {
        case .mina: .calm
        case .arif, .jo: .dry
        case .noor: .lively
        }
    }
    public var look: CrewLook {
        switch self {
        case .mina: CrewLook(member: self, name: name, skin: 0xE2A983, hair: 0x2E2523, top: 0x7C9A86, bottom: 0x3C4350, shoe: 0xEFEBE2, style: .bob)
        case .arif: CrewLook(member: self, name: name, skin: 0xA96F47, hair: 0x1F1B1A, top: 0xD0983A, bottom: 0x4A4038, shoe: 0x3A3A3A, style: .curls, glasses: true, beard: true)
        case .noor: CrewLook(member: self, name: name, skin: 0xCB9067, hair: 0x5B6E8C, top: 0xB9796A, bottom: 0x2F3440, shoe: 0xEFEBE2, style: .hijab)
        case .jo: CrewLook(member: self, name: name, skin: 0xEDC3A5, hair: 0xA95533, top: 0x4F6D8F, bottom: 0x2E2E33, shoe: 0xD0983A, style: .bun)
        }
    }
}

public enum Temperament: String, Codable, CaseIterable, Sendable, Identifiable {
    case calm, lively, dry
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
    /// Gestures run a little faster or slower. How often it speaks never changes.
    public var speed: Double { switch self { case .calm: 1; case .lively: 1.2; case .dry: 0.9 } }
}

public struct CrewLook: Codable, Equatable, Sendable {
    /// Whose voice it uses.
    public var member: CrewMember
    public var name: String
    public var skin: UInt32, hair: UInt32, top: UInt32, bottom: UInt32, shoe: UInt32
    public var style: HairStyle
    public var glasses = false
    public var beard = false
    public var hearingAid = false
    public var wheelchair = false
    public var cane = false
    public var prosthesis = false

    public init(member: CrewMember, name: String, skin: UInt32, hair: UInt32, top: UInt32, bottom: UInt32, shoe: UInt32, style: HairStyle, glasses: Bool = false, beard: Bool = false) {
        self.member = member; self.name = name; self.skin = skin; self.hair = hair; self.top = top
        self.bottom = bottom; self.shoe = shoe; self.style = style; self.glasses = glasses; self.beard = beard
    }

    public static let hairColours: [UInt32] = [0x2E2523, 0x6B4630, 0xB65A32, 0x5B6E8C, 0xB5B1A6]
    public static let skins: [UInt32] = [0x754730, 0xB17848, 0xD0986C, 0xE9B18E, 0xEFC6AA]
    public static let tops: [UInt32] = [0x7C9A86, 0xDAA340, 0xB9796A, 0x4F6D8F, 0xD6CAB4]

    public static func shuffled(using g: inout some RandomNumberGenerator) -> CrewLook {
        var l = CrewMember.allCases.randomElement(using: &g)!.look
        l.style = HairStyle.allCases.randomElement(using: &g)!
        l.hair = hairColours.randomElement(using: &g)!
        l.skin = skins.randomElement(using: &g)!
        l.top = tops.randomElement(using: &g)!
        l.glasses = Int.random(in: 0..<3, using: &g) == 0
        l.beard = !l.style.isHeadwear && Int.random(in: 0..<4, using: &g) == 0
        return l
    }
}

// MARK: - Pose

public enum Joint: Int, CaseIterable, Sendable {
    /// Arms: shoulder, elbow, wrist, upper and lower length. Legs: hip, knee, foot.
    case ls, le, lw, lsU, lsF, rs, re, rw, rsU, rsF
    case lh, lk, lf, rh, rk, rf
    /// Thigh length, body drop, lean about the hips, sway about the feet, head tilt.
    case thigh, drop, lean, sway, head
    /// Face shift, pupils, brow lift and angle, how open the eyes are.
    case faceX, eyeX, eyeY, browLift, browTurn, lid
}

public enum CrewEyes: String, Sendable { case open, happy, shut, squeeze, dizzy }
public enum CrewMouth: String, Sendable { case calm, smile, flat, smirk, pout, wavy, o, grin, grit }
public enum CrewHand: String, Sendable { case rest, fist, open }
public enum CrewProp: Sendable { case none, watch, capsule, emptyCapsule, bag, stamp, cup, mug
    /// Held in front of the face when it drinks.
    public var isCup: Bool { self == .cup || self == .mug }
}

public struct CrewPose: Equatable, Sendable {
    public var joints: [Double]
    public var eyes = CrewEyes.open
    public var mouth = CrewMouth.calm
    public var leftHand = CrewHand.rest, rightHand = CrewHand.rest
    public var leftProp = CrewProp.none, rightProp = CrewProp.none
    public var card = false, stampCard = false, laptop = false, box = false, tapMarks = false
    public var strap = true
    /// Arms drawn behind the body.
    public var leftBehind = false, rightBehind = false
    /// Both feet point left, for walking.
    public var walking = false

    public init() {
        joints = Array(repeating: 0, count: Joint.allCases.count)
        for (j, v) in [(Joint.ls, 7.0), (.le, -6), (.rs, -7), (.re, 6), (.lh, 2), (.lk, -1), (.rh, -2), (.rk, 1), (.lsU, 1), (.lsF, 1), (.rsU, 1), (.rsF, 1), (.thigh, 1), (.lid, 1)] { self[j] = v }
    }
    public subscript(_ j: Joint) -> Double {
        get { joints[j.rawValue] }
        set { joints[j.rawValue] = newValue }
    }
    func with(_ pairs: [(Joint, Double)], _ change: (inout CrewPose) -> Void = { _ in }) -> CrewPose {
        var p = self
        for (j, v) in pairs { p[j] = v }
        change(&p)
        return p
    }
    /// The capsule hangs on the chest unless a hand holds it.
    public var capsuleOnChest: Bool { strap && ![.capsule, .emptyCapsule].contains(rightProp) && leftProp != .watch && !card && !stampCard }

    /// Sits with the laptop on its knees. What the hands do depends on the gesture; nil is a feeling, which has its own.
    public mutating func takeLaptop(during g: CrewGesture?, at t: Double, onEdge: Bool) {
        let typing = CrewGesture.work.pose(at: t)
        let hands: [Joint] = switch g {
        case .think, .tea: [.ls, .le, .lsU, .lsF]
        case .look, .stand: [.ls, .le, .lsU, .lsF, .rs, .re, .rsU, .rsF]
        default: []
        }
        for j in hands { self[j] = typing[j] }
        sit(); laptop = true; box = !onEdge
    }
    public mutating func sit() { for (j, v) in [(Joint.thigh, 0.38), (.drop, 40), (.lh, 6), (.lk, -6), (.rh, -6), (.rk, 6), (.lf, 0), (.rf, 0)] { self[j] = v } }
}

// MARK: - Gestures

/// Appendix G, plus the poses the app itself needs.
public enum CrewGesture: String, CaseIterable, Sendable {
    case stand, work, tapCapsule, holdUp, turnOver, tapWrist, card, bag, back, stretch, stamp, sleep, hang
    case wave, drink, walk, sit, reachSide
    /// What it does by itself between times.
    case think, look, tea

    /// Seconds for one play, or the length of the loop.
    public var duration: Double {
        switch self {
        case .tapCapsule, .tapWrist, .stamp: 1.2
        case .holdUp, .card: 1.0
        case .turnOver: 1.6
        case .bag, .back, .sleep: 1.5
        case .stretch: 7
        case .drink, .tea: 6
        case .walk: 1.15
        case .wave: 4.5
        case .reachSide: 6
        case .think: 3.8
        case .look: 3.6
        default: 1
        }
    }
    public var loops: Bool { [.stretch, .drink, .tea, .walk, .wave, .reachSide].contains(self) }

    /// The pose at a time in seconds. `still` gives the one frame that reads best, for Reduce Motion.
    public func pose(at time: Double, still: Bool = false) -> CrewPose {
        let base = CrewPose()
        let phase = loops ? (time / duration).truncatingRemainder(dividingBy: 1) : min(1, time / duration)
        func k(_ frames: [(Double, Double)], _ stillAt: Double) -> Double { Self.key(frames, still ? stillAt : phase) }
        switch self {
        case .stand, .back: return base
        case .hang:
            return base.with([(.ls, 38), (.le, -26), (.rs, -172), (.re, 6), (.lh, 10), (.lk, 14), (.rh, -2), (.rk, 24), (.lean, 9), (.head, -6), (.browLift, 3)]) {
                $0.mouth = .o; $0.rightHand = .fist; $0.leftHand = .open; $0.rightBehind = true
            }
        case .tapCapsule:
            let tap = still ? 0 : abs(sin(phase * 3 * .pi)) * 7
            return base.with([(.rs, -34), (.re, 112 - tap), (.rsU, 0.86), (.rsF, 0.86), (.head, 2), (.eyeY, 1.6)]) { $0.rightHand = .fist; $0.tapMarks = still || tap > 3 }
        case .holdUp:
            return base.with([(.rs, -62), (.re, -92), (.head, 2), (.faceX, 1.6), (.eyeX, 1.6), (.eyeY, -0.8)]) { $0.rightHand = .fist; $0.rightProp = .capsule }
        case .turnOver:
            return base.with([(.rs, -58), (.re, -96), (.head, 4), (.faceX, 2), (.eyeX, 2)]) { $0.rightHand = .fist; $0.rightProp = .emptyCapsule; $0.mouth = .flat }
        case .tapWrist:
            let tap = still ? 0 : abs(sin(phase * 3 * .pi)) * 6
            return base.with([(.ls, 30), (.le, -112), (.lsU, 0.86), (.lsF, 0.9), (.rs, -40), (.re, 118 - tap), (.rsU, 0.86), (.rsF, 0.8), (.eyeY, 1.8), (.browLift, 2)]) {
                $0.leftHand = .fist; $0.rightHand = .fist; $0.leftProp = .watch; $0.mouth = .flat
            }
        case .card:
            let l = Self.reach(left: true, x: 58, y: 152), r = Self.reach(left: false, x: 142, y: 152)
            let up = still ? 0 : -5 * sin(phase * .pi)
            return base.with([(.ls, l.0), (.le, l.1), (.rs, r.0), (.re, r.1), (.drop, up)]) {
                $0.leftBehind = true; $0.rightBehind = true; $0.leftHand = .fist; $0.rightHand = .fist; $0.card = true; $0.mouth = .smile
            }
        case .stamp:
            let l = Self.reach(left: true, x: 62, y: 160), press = still ? 0 : -14 * max(0, sin(phase * 2 * .pi)), r = Self.reach(left: false, x: 128, y: 136 + press)
            return base.with([(.ls, l.0), (.le, l.1), (.rs, r.0), (.re, r.1), (.eyeY, 1.8)]) {
                $0.leftHand = .fist; $0.rightHand = .fist; $0.stampCard = true; $0.rightProp = .stamp; $0.mouth = .smile
            }
        case .walk, .bag:
            let p = still ? 0.02 : (self == .bag ? (time / CrewGesture.walk.duration).truncatingRemainder(dividingBy: 1) : phase)
            func w(_ f: [(Double, Double)]) -> Double { Self.key(f, p) }
            let step = abs(sin(p * 2 * .pi))
            var pose = base.with([(.lh, w([(0, 23), (0.5, -22), (1, 23)])), (.rh, w([(0, -22), (0.5, 23), (1, -22)])),
                                  (.lk, w([(0, -2), (0.25, -8), (0.5, -16), (0.76, -54), (1, -2)])), (.rk, w([(0, -16), (0.26, -54), (0.5, -2), (0.75, -8), (1, -16)])),
                                  (.lf, w([(0, -10), (0.25, 6), (0.5, 24), (0.76, 20), (1, -10)])), (.rf, w([(0, 24), (0.26, 20), (0.5, -10), (0.75, 6), (1, 24)])),
                                  (.ls, w([(0, -10), (0.5, 26), (1, -10)])), (.rs, w([(0, 6), (0.5, -28), (1, 6)])),
                                  (.le, w([(0, 14), (0.5, 34), (1, 14)])), (.re, w([(0, 34), (0.5, 14), (1, 34)])),
                                  (.drop, 4 * (1 - step)), (.lean, -3), (.faceX, -5), (.eyeX, -1.5)]) { $0.walking = true; $0.leftBehind = true }
            if self == .bag {
                pose[.ls] = 22; pose[.le] = -108; pose[.rs] = -20; pose[.re] = 8
                pose.leftBehind = false; pose.rightBehind = true; pose.leftHand = .open; pose.rightProp = .bag; pose.strap = false; pose.mouth = .smile
            }
            return pose
        case .stretch:
            let up = k([(0, 0), (0.08, 0), (0.22, 1), (0.72, 1), (0.9, 0), (1, 0)], 0.5)
            return base.with([(.ls, 7 + 159 * up), (.rs, -7 - 159 * up), (.le, -6 - 16 * up), (.re, 6 + 16 * up),
                              (.lean, k([(0, 0), (0.26, 0), (0.38, 7), (0.56, -7), (0.68, 0), (1, 0)], 0)), (.browLift, 2 * up)]) {
                $0.leftBehind = true; $0.rightBehind = true
                if up > 0.5 { $0.leftHand = .open; $0.rightHand = .open; $0.eyes = .shut; $0.mouth = .o }
            }
        case .reachSide:
            let up = k([(0, 0), (0.1, 0), (0.25, 1), (0.8, 1), (0.95, 0), (1, 0)], 0.5)
            return base.with([(.ls, 7 + 9 * up), (.le, -6 - 46 * up), (.rs, -7 - 143 * up), (.re, 6 + 40 * up), (.lean, -6 * up), (.faceX, -1.5 * up)]) {
                $0.rightBehind = true; $0.leftHand = .fist; if up > 0.5 { $0.rightHand = .open }
            }
        case .drink, .tea:
            let up = k([(0, 0), (0.12, 0), (0.32, 1), (0.64, 1), (0.84, 0), (1, 0)], 0.1)
            let tip = k([(0, 0), (0.32, 0), (0.46, 1), (0.58, 1), (0.64, 0), (1, 0)], 0)
            let s = -20 - 17 * up, e = 104 + 68 * up
            return base.with([(.rs, s), (.re, e), (.rsU, 1 - 0.35 * up), (.rsF, 1 + 0.12 * up), (.rw, -s - e - 38 * tip), (.head, -5 * tip)]) { 
                $0.rightHand = .fist; $0.rightProp = self == .tea ? .mug : .cup
                if self == .tea, tip > 0.5 { $0.eyes = .shut }
            }
        case .wave:
            return base.with([(.rs, -128), (.re, k([(0, -34), (0.3, -34), (0.38, -58), (0.46, -20), (0.54, -58), (0.62, -20), (0.7, -34), (1, -34)], 0)),
                              (.head, k([(0, 0), (0.25, 0), (0.4, 4), (0.65, 4), (0.8, 0), (1, 0)], 0.5))]) { $0.rightHand = .open; $0.rightBehind = true; $0.mouth = .smile }
        case .sit:
            var p = base.with([(.ls, 12), (.le, -22), (.lsU, 0.95), (.lsF, 0.9), (.rs, -12), (.re, 22), (.rsU, 0.95), (.rsF, 0.9)]); p.sit(); return p
        case .think:
            let on = k([(0, 0), (0.14, 1), (0.84, 1), (1, 0)], 0.5)
            return base.with([(.rs, -7 - 19 * on), (.re, 6 - 170 * on), (.head, 9 * on), (.browLift, 3 * on), (.browTurn, -4 * on), (.eyeX, -1.9 * on), (.eyeY, -2.1 * on)]) {
                if on > 0.5 { $0.rightHand = .fist }; if !still, phase > 0.76 { $0.mouth = .smile }
            }
        case .look:
            let on = k([(0, 0), (0.18, 1), (0.8, 1), (1, 0)], 0.5)
            return base.with([(.head, 7 * on), (.browLift, 2.6 * on), (.browTurn, -2 * on)]) { if on > 0.5 { $0.mouth = .smile } }
        case .work:
            // Typing comes in bursts.
            let a = !still && Self.types(at: time) ? 1.0 : 0
            var p = base.with([(.ls, 20 + sin(time * 14) * 4 * a), (.le, -58), (.lsU, 0.95), (.lsF, 0.8), (.rs, -20 + sin(time * 16 + 1) * 4 * a), (.re, 58), (.rsU, 0.95), (.rsF, 0.8), (.eyeY, 1.8)]) { $0.box = true; $0.laptop = true }
            p.sit(); return p
        case .sleep:
            var p = base.with([(.ls, 12), (.le, -22), (.lsU, 0.95), (.lsF, 0.9), (.rs, -12), (.re, 22), (.rsU, 0.95), (.rsF, 0.9), (.head, 10)]) { $0.box = true; $0.eyes = .shut; $0.mouth = .flat }
            p.sit(); return p
        }
    }

    /// About three seconds of typing, then four of reading.
    public static func types(at t: Double) -> Bool { sin(t * 0.9) > 0.2 }
    /// These go on with the laptop on its knees.
    public var keepsLaptop: Bool { [.work, .think, .look, .tea, .stretch].contains(self) }

    /// Straight lines between keyframes, eased in and out.
    static func key(_ frames: [(Double, Double)], _ p: Double) -> Double {
        guard let i = frames.lastIndex(where: { $0.0 <= p }) else { return frames[0].1 }
        guard i + 1 < frames.count else { return frames[i].1 }
        let a = frames[i], b = frames[i + 1], t = (p - a.0) / max(0.0001, b.0 - a.0)
        return a.1 + (b.1 - a.1) * (t * t * (3 - 2 * t))
    }

    /// Shoulder and elbow angles that put the wrist at a point of the drawing.
    static func reach(left: Bool, x: Double, y: Double) -> (Double, Double) {
        let u = 40.0, f = 35.0, side = left ? -1.0 : 1.0, dx = x - (100 + side * 28), dy = y - 113
        let d = max(abs(u - f) + 0.5, min(hypot(dx, dy), u + f - 0.5)), deg = 180 / Double.pi
        let base = atan2(-dx, dy) * deg, a = acos((u * u + d * d - f * f) / (2 * u * d)) * deg, b = acos((u * u + f * f - d * d) / (2 * u * f)) * deg
        return (base - side * a, side * (180 - b))
    }
}

// MARK: - Feelings

/// Reactions to how it is treated and to what the app is doing. Never to how much was worked (spec 5.12).
public enum CrewFeeling: String, CaseIterable, Sendable {
    case calm, curious, happy, proud, focused, impatient, startled, sorry, annoyed, dizzy, content, notAmused, wince

    public func pose(at t: Double = 0, still: Bool = false) -> CrewPose {
        let b = CrewPose(), wob = still ? 0 : 1.0
        func cross(_ p: CrewPose) -> CrewPose { p.with([(.ls, 15), (.le, -98), (.rs, -19), (.re, 106)]) { $0.leftHand = .fist; $0.rightHand = .fist } }
        switch self {
        case .calm: return b
        case .curious: return b.with([(.head, 9), (.browLift, 3), (.browTurn, -3), (.rs, -12), (.re, 10)])
        case .happy: return b.with([(.browLift, 3), (.head, -4), (.rs, -128), (.re, -34 + sin(t * 9) * 17 * wob)]) { $0.eyes = .happy; $0.mouth = .smile; $0.rightHand = .open }
        case .proud: return b.with([(.browLift, 4), (.rs, -150), (.re, -18), (.ls, 42), (.le, -96), (.head, -3)]) { $0.eyes = .happy; $0.mouth = .grin; $0.rightHand = .fist; $0.leftHand = .fist }
        case .focused: return b.with([(.rs, -52), (.re, -104 + sin(t * 3) * 3 * wob), (.eyeX, 2.4), (.eyeY, -1), (.head, 5), (.browLift, -1.5), (.browTurn, 8), (.lid, 0.82)]) { $0.rightHand = .fist; $0.rightProp = .capsule; $0.mouth = .flat }
        case .impatient: return cross(b).with([(.eyeY, -1.8), (.browLift, 1), (.lid, 0.62), (.head, -6), (.rf, wob * (sin(t * 13) > 0.1 ? -13 : 0))]) { $0.mouth = .smirk }
        case .wince: return b.with([(.browLift, 2), (.browTurn, -14), (.head, 8), (.ls, 30), (.le, -20), (.rs, -30), (.re, 20), (.drop, 3)]) { $0.eyes = .squeeze; $0.mouth = .grit; $0.leftHand = .open; $0.rightHand = .open }
        case .sorry: return b.with([(.ls, 26), (.le, 58), (.rs, -26), (.re, -58), (.lw, 30), (.rw, -30), (.browLift, 4), (.browTurn, -13), (.head, 7), (.sway, sin(t * 2) * 1.5 * wob)]) { $0.leftHand = .open; $0.rightHand = .open; $0.mouth = .wavy }
        case .annoyed: return cross(b).with([(.browLift, -3.6), (.browTurn, 17), (.lid, 0.62), (.head, -7), (.eyeX, -2.4), (.eyeY, 0.4)]) { $0.mouth = .pout }
        case .startled: return b.with([(.lid, 1.22), (.browLift, 6), (.browTurn, -4), (.ls, 60), (.le, 88), (.rs, -60), (.re, -88)]) { $0.mouth = .o; $0.leftHand = .open; $0.rightHand = .open }
        case .dizzy: return b.with([(.browLift, 1), (.browTurn, -10), (.head, 13 + sin(t * 3.2 + 1) * 8 * wob), (.ls, 30), (.le, -14), (.rs, -38), (.re, 24), (.sway, still ? -4 : sin(t * 3.2) * 7)]) { $0.eyes = .dizzy; $0.mouth = .wavy; $0.leftHand = .open }
        case .content: return b.with([(.browLift, 3), (.head, 6)]) { $0.eyes = .shut; $0.mouth = .smile }
        case .notAmused: return cross(b).with([(.browLift, -2.6), (.browTurn, 15), (.lid, 0.5), (.eyeY, 0.6)]) { $0.mouth = .flat }
        }
    }
    public var words: String { switch self { case .notAmused: "not amused"; case .wince: "startled"; default: rawValue } }
}

/// How it is treated. Annoyance fades within about 20 seconds, is never saved, and never delays a reminder.
public struct MoodEngine: Sendable {
    public private(set) var annoyance = 0.0
    private var pokes: [Double] = []
    private var strokes: [Double] = []
    private var strokeSide = 0.0
    private var turns: [Double] = []
    private var turnSide = 0.0
    public private(set) var dizzy = false
    public init() {}

    public mutating func pass(_ dt: Double) { annoyance = max(0, annoyance - 0.045 * dt) }

    public enum PokeAnswer: Sendable { case yes, again, cross, ignore }
    public mutating func poke(at t: Double) -> PokeAnswer {
        pokes = pokes.filter { t - $0 < 5 } + [t]
        if annoyance < 0.5, pokes.count <= 3 { return pokes.count == 1 ? .yes : .again }
        annoyance = min(1, annoyance + 0.3)
        return pokes.count < 6 ? .cross : .ignore
    }

    /// Small moves left and right over the hair. Returns true when it notices; that also forgives everything.
    public mutating func stroke(dx: Double, at t: Double) -> Bool {
        guard abs(dx) > 1 else { return false }
        let side = dx > 0 ? 1.0 : -1.0
        if side != strokeSide { strokeSide = side; strokes.append(t) }
        strokes = strokes.filter { t - $0 < 1.4 }
        guard strokes.count >= 4 else { return false }
        strokes = []; annoyance = 0
        return true
    }

    /// Fast turns while it is carried. Six in 1.3 seconds make it dizzy.
    public mutating func shake(dx: Double, at t: Double) -> Bool {
        guard abs(dx) > 5, !dizzy else { return false }
        let side = dx > 0 ? 1.0 : -1.0
        if side != turnSide { turnSide = side; turns.append(t) }
        turns = turns.filter { t - $0 < 1.3 }
        if turns.count >= 6 { dizzy = true; turns = [] }
        return dizzy
    }
    /// Called when it lands. Returns true if it was dizzy.
    public mutating func landed() -> Bool {
        defer { dizzy = false }
        if dizzy { annoyance = min(1, annoyance + 0.5) }
        return dizzy
    }
    public mutating func poked(at t: Double) -> PlayAnswer {
        switch poke(at: t) {
        case .yes: PlayAnswer(.curious, .yes, 2.6)
        case .again: PlayAnswer(.happy, .again, 2.6)
        case .cross: PlayAnswer(.annoyed, .cross, 3.2)
        case .ignore: PlayAnswer(.notAmused, .ignore, 4)
        }
    }
    public mutating func annoy(_ amount: Double) { annoyance = min(1, annoyance + amount) }
    public mutating func soothe(_ amount: Double) { annoyance = max(0, annoyance - amount) }
}
