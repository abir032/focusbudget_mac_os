import AppKit
import FBCore

// Draws a character from its look and pose, in the 200 x 340 frame of the package's rig (04-character/parts-source/crew.py and live.py).

/// SVG path data to CGPath. Handles the commands the rig uses: M L H V C Q T Z, absolute and relative.
enum SVGPath {
    @MainActor private static var cache: [String: CGPath] = [:]

    @MainActor static func path(_ d: String) -> CGPath {
        if let p = cache[d] { return p }
        let p = parse(d)
        if cache.count > 600 { cache.removeAll() }   // moving parts can make many one-off strings
        cache[d] = p
        return p
    }

    static func parse(_ d: String) -> CGPath {
        let path = CGMutablePath(), s = Array(d.utf8)
        var i = 0, command: UInt8 = 0
        var at = CGPoint.zero, start = CGPoint.zero, control: CGPoint?

        func number() -> CGFloat? {
            while i < s.count, s[i] == 32 || s[i] == 44 { i += 1 }
            let from = i
            var dot = false
            if i < s.count, s[i] == 45 || s[i] == 43 { i += 1 }
            while i < s.count {
                if s[i] >= 48 && s[i] <= 57 { i += 1 } else if s[i] == 46 && !dot { dot = true; i += 1 } else { break }
            }
            guard i > from else { return nil }
            return Double(String(decoding: s[from..<i], as: UTF8.self)).map { CGFloat($0) }
        }
        func point(_ relative: Bool) -> CGPoint? {
            guard let x = number(), let y = number() else { return nil }
            return relative ? CGPoint(x: at.x + x, y: at.y + y) : CGPoint(x: x, y: y)
        }
        while i < s.count {
            while i < s.count, s[i] == 32 || s[i] == 44 { i += 1 }
            guard i < s.count else { break }
            if (s[i] >= 65 && s[i] <= 90) || (s[i] >= 97 && s[i] <= 122) { command = s[i]; i += 1 }
            let rel = command >= 97
            switch command & 0xDF {
            case UInt8(ascii: "M"):
                guard let p = point(rel) else { return path }
                path.move(to: p); at = p; start = p; command = rel ? UInt8(ascii: "l") : UInt8(ascii: "L"); control = nil
            case UInt8(ascii: "L"):
                guard let p = point(rel) else { return path }
                path.addLine(to: p); at = p; control = nil
            case UInt8(ascii: "H"):
                guard let x = number() else { return path }
                at.x = rel ? at.x + x : x; path.addLine(to: at); control = nil
            case UInt8(ascii: "V"):
                guard let y = number() else { return path }
                at.y = rel ? at.y + y : y; path.addLine(to: at); control = nil
            case UInt8(ascii: "C"):
                guard let a = point(rel), let b = point(rel), let p = point(rel) else { return path }
                path.addCurve(to: p, control1: a, control2: b); at = p; control = nil
            case UInt8(ascii: "Q"):
                guard let c = point(rel), let p = point(rel) else { return path }
                path.addQuadCurve(to: p, control: c); at = p; control = c
            case UInt8(ascii: "T"):
                guard let p = point(rel) else { return path }
                let c = control.map { CGPoint(x: 2 * at.x - $0.x, y: 2 * at.y - $0.y) } ?? at
                path.addQuadCurve(to: p, control: c); at = p; control = c
            case UInt8(ascii: "Z"): path.closeSubpath(); at = start; control = nil
            default: return path
            }
        }
        return path
    }
}

@MainActor
struct CrewArt {
    static let frame = CGSize(width: 200, height: 340)
    /// The soles stand here in the drawing.
    static let floor: CGFloat = 326

    var ctx: CGContext
    let look: CrewLook
    let pose: CrewPose
    /// Budget left, 0 to 1.
    let level: Double
    let strapColour: CGColor
    var worn: Set<String> = []
    var spin: Double = 0
    /// The first pass draws every shape fatter in white, which leaves the sticker edge around the figure.
    var rim = false
    /// Set when the figure is shown as layers: parts are then placed instead of drawn.
    var layers: CrewLayers?
    /// Set while a part is measured: shapes then only report their size.
    var measure: ((CGRect) -> Void)?

    init(ctx: CGContext, look: CrewLook, pose: CrewPose, level: Double, strap: CGColor, worn: Set<String> = [], spin: Double = 0) {
        self.ctx = ctx; self.look = look; self.pose = pose; self.level = level; strapColour = strap; self.worn = worn; self.spin = spin
    }

    /// Draws into the current transform: x to the right, y down, frame 200 x 340.
    static func draw(in ctx: CGContext, look: CrewLook, pose: CrewPose, level: Double, strap: CGColor, worn: Set<String> = [], spin: Double = 0, edge: Bool = true) {
        var p = pose
        if look.wheelchair { p.sitInChair() }
        var art = CrewArt(ctx: ctx, look: look, pose: p, level: level, strap: strap, worn: worn, spin: spin)
        if edge { art.rim = true; art.figure(); art.rim = false }
        art.figure()
    }

    /// A piece that keeps its shape while the figure moves. `key` names everything in the pose that changes how the piece itself looks.
    private func part(_ id: String, _ key: String = "", edge: Bool = true, _ body: (CrewArt) -> Void) {
        guard let layers else { body(self); return }
        layers.place(id, key, at: ctx.ctm, edge: edge, art: self, body)
    }
    /// Places every part in `layers` for this pose.
    static func place(in layers: CrewLayers, look: CrewLook, pose: CrewPose, level: Double, strap: CGColor, worn: Set<String>, spin: Double) {
        var p = pose
        if look.wheelchair { p.sitInChair() }
        var art = CrewArt(ctx: layers.space, look: look, pose: p, level: (level * 50).rounded() / 50, strap: strap, worn: worn, spin: spin)
        art.layers = layers
        art.figure()
    }

    // MARK: Ink

    private nonisolated static let ink = rgb(0x0E0E0E), white = rgb(0xFFFFFF)
    private nonisolated static func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
    }
    private func c(_ h: UInt32) -> CGColor { Self.rgb(h) }

    private func path(_ p: CGPath, fill: CGColor? = nil, stroke: CGColor? = nil, width: CGFloat = 2.6, alpha: CGFloat = 1) {
        if let measure {
            let r = p.boundingBoxOfPath
            if !r.isNull { measure(r.insetBy(dx: -(width / 2 + 5), dy: -(width / 2 + 5)).applying(ctx.ctm)) }
            return
        }
        if rim {
            guard alpha == 1 else { return }
            ctx.setLineJoin(.round); ctx.setLineCap(.round)
            ctx.setStrokeColor(Self.white); ctx.setFillColor(Self.white)
            ctx.setLineWidth((stroke == nil ? 0 : width) + 8)
            ctx.addPath(p); ctx.drawPath(using: fill == nil ? .stroke : .fillStroke)
            return
        }
        ctx.setLineJoin(.round); ctx.setLineCap(.round); ctx.setAlpha(alpha)
        if let fill { ctx.setFillColor(fill); ctx.addPath(p); ctx.fillPath() }
        if let stroke { ctx.setStrokeColor(stroke); ctx.setLineWidth(width); ctx.addPath(p); ctx.strokePath() }
        ctx.setAlpha(1)
    }
    private func d(_ s: String, fill: CGColor? = nil, line: Bool = false, width: CGFloat = 2.6, alpha: CGFloat = 1) {
        path(SVGPath.path(s), fill: fill, stroke: line ? Self.ink : nil, width: width, alpha: alpha)
    }
    private func stroke(_ s: String, _ colour: CGColor = CrewArt.ink, _ width: CGFloat = 2.6, _ alpha: CGFloat = 1) { path(SVGPath.path(s), stroke: colour, width: width, alpha: alpha) }
    private func shade(_ s: String, _ alpha: CGFloat) { d(s, fill: Self.ink, alpha: alpha) }
    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ fill: CGColor?, line: Bool = true, width: CGFloat = 2.6) {
        path(CGPath(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r), transform: nil), fill: fill, stroke: line ? Self.ink : nil, width: width)
    }
    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ fill: CGColor?, width: CGFloat = 2.6, line: Bool = true, alpha: CGFloat = 1) {
        let q = min(r, w / 2, h / 2)
        path(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: q, cornerHeight: q, transform: nil), fill: fill, stroke: line ? Self.ink : nil, width: width, alpha: alpha)
    }
    private func move(_ x: CGFloat = 0, _ y: CGFloat = 0, turn: Double = 0, scale: CGSize = CGSize(width: 1, height: 1), about: CGPoint = .zero, _ body: () -> Void) {
        ctx.saveGState()
        ctx.translateBy(x: x + about.x, y: y + about.y); ctx.rotate(by: turn * .pi / 180); ctx.scaleBy(x: scale.width, y: scale.height)
        ctx.translateBy(x: -about.x, y: -about.y)
        body()
        ctx.restoreGState()
    }
    private func f(_ v: CGFloat) -> String { String(format: "%.1f", v) }

    // MARK: Figure

    private var seated: Bool { pose[.thigh] < 0.8 }

    private func figure() {
        if look.wheelchair { part("chairBack") { $0.chairBack() } } else if pose.box { part("stool") { $0.stool() } }
        move(0, pose[.drop], turn: pose[.sway], about: CGPoint(x: 100, y: Self.floor)) {
            move(turn: pose[.lean], about: CGPoint(x: 100, y: 200)) {
                if pose.leftBehind { arm(left: true) }
                if pose.rightBehind { arm(left: false) }
                if !seated { leg(left: false); leg(left: true) }
                part("torso", "\(pose.strap) \(pose.capsuleOnChest ? level : -1)") { $0.torso() }
                if seated { leg(left: false); leg(left: true) }
                if pose.card { part("card") { a in a.move(100, 158) { a.sheet(74, 48); a.stroke("M-22 -10h34M-22 0h44M-22 10h24", Self.ink, 3) } } }
                if pose.stampCard { part("stampCard") { a in a.move(96, 168) { a.sheet(56, 34); a.circle(10, 0, 9, nil); a.stroke("M6 0l3 3 6-6"); a.stroke("M-20 -5h15M-20 5h11") } } }
                if !pose.leftBehind { arm(left: true) }
                let cup = pose.rightProp.isCup
                if !pose.rightBehind && !cup { arm(left: false) }
                move(turn: pose[.head], about: CGPoint(x: 100, y: 92)) { head() }
                if cup { arm(left: false) }
                if pose.tapMarks { part("tapMarks") { $0.stroke("M129 133l7-6"); $0.stroke("M133 142l9-2") } }
                if pose.laptop { part("laptop") { $0.laptop() } }
            }
        }
        if look.wheelchair { part("chairFront") { $0.chairFront() } }
    }

    private func sheet(_ w: CGFloat, _ h: CGFloat) { box(-w / 2, -h / 2, w, h, 3, Self.white) }

    private func laptop() {
        d("M66 154H134L138 196H62Z", fill: c(0xD8D3C8), line: true)
        d("M56 196H144L148 203H52Z", fill: c(0xA6A196), line: true)
        box(93, 171, 14, 7, 3.5, Self.ink, line: false)
    }
    private func stool() {
        d("M66 232H134V330H66Z", fill: c(0xC9B48F), line: true)
        shade("M112 232H134V330H112Z", 0.12)
        stroke("M66 246H134", Self.ink, 1.8, 0.5)
    }
    private func chairBack() {
        stroke("M70 150V240H130V150", Self.ink, 7)
        d("M73 160H127V236H73Z", fill: c(0x4A4F58), line: true)
        stroke("M63 148h10M127 148h10", Self.ink, 7)
    }
    private func chairFront() {
        stroke("M78 324H122", Self.ink, 5)
        for x in [58.0, 142.0] {
            move(x, 284) {
                let rimPath = CGPath(ellipseIn: CGRect(x: -10, y: -45, width: 20, height: 90), transform: nil)
                path(rimPath, stroke: Self.ink, width: 7)
                if !rim { path(rimPath, stroke: c(0x6B6B6B), width: 2) }
                path(CGPath(ellipseIn: CGRect(x: -3, y: -6, width: 6, height: 12), transform: nil), fill: Self.ink)
                stroke("M0 -40V40M-7 -26L7 26M7 -26L-7 26", Self.ink, 1.3)
            }
        }
    }

    /// Part of a limb along +y. Only its sides are inked, so joints read as one form.
    private func segment(_ w0: CGFloat, _ w1: CGFloat, _ length: CGFloat, _ colour: CGColor) {
        let a = w0 / 2, b = w1 / 2, m = length * 0.45
        let left = "M\(f(-a)) 0C\(f(-a - 1)) \(f(m)) \(f(-b - 1)) \(f(m)) \(f(-b)) \(f(length))"
        let right = "C\(f(b + 1)) \(f(m)) \(f(a + 1)) \(f(m)) \(f(a)) 0"
        d("\(left)L\(f(b)) \(f(length))\(right)Z", fill: colour)
        shade("M\(f(a * 0.25)) 0C\(f(a * 0.3)) \(f(m)) \(f(b * 0.3)) \(f(m)) \(f(b * 0.2)) \(f(length))L\(f(b)) \(f(length))\(right)Z", 0.13)
        stroke("\(left)M\(f(b)) \(f(length))\(right)")
    }

    private func arm(left: Bool) {
        let side: CGFloat = left ? -1 : 1, top = c(worn.contains("rain-cape") ? 0xDAA340 : look.top)
        let j = left ? (pose[.ls], pose[.le], pose[.lw], pose[.lsU], pose[.lsF]) : (pose[.rs], pose[.re], pose[.rw], pose[.rsU], pose[.rsF])
        // Half units: a limb that turns towards you changes length in steps too small to see.
        let upper = (80 * j.3).rounded() / 2, lower = (70 * j.4).rounded() / 2
        let id = left ? "left" : "right"
        move(100 + side * 28, 113, turn: j.0) {
            part(id + "Upper", "\(upper)") { a in
                a.circle(0, 0, 10.6, top)
                a.circle(0, upper, 9.2, top)
                a.segment(21, 18, upper, top)
            }
            move(0, upper, turn: j.1) {
                let prop = left ? pose.leftProp : pose.rightProp
                let kind = left ? pose.leftHand : pose.rightHand
                move(0, lower, turn: j.2) {
                    part(id + "Hand", "\(kind) \(prop) \(prop == .capsule ? level : 0)") { $0.hand(kind, side: -side); if !prop.isCup { $0.held(prop) } }
                    if left, worn.contains("paper-lantern"), prop == .none { lantern() }
                }
                part(id + "Lower", "\(lower)") { a in
                    a.segment(18, 14, lower, top)
                    a.stroke("M\(f(-5 * side)) 5q\(f(6 * side)) 2 \(f(9 * side)) -2", Self.ink, 1.6, 0.45)
                    let cuff = "M-7.5 \(f(lower - 6))h15v7h-15Z"
                    a.d(cuff, fill: top, line: true); a.shade(cuff, 0.16)
                }
                if prop.isCup { move(0, lower, turn: j.2) { part(id + "Cup", "\(prop)") { $0.cup(tea: prop == .mug) } } }
                if !left, look.cane, prop == .none, pose.rightHand == .rest { move(0, lower + 14, turn: -(j.0 + j.1)) { part("cane") { a in a.stroke("M-6 0H10", Self.ink, 6); a.stroke("M2 0V\(f(326 - 113 - 40 - 35 - 14))", Self.ink, 4.5) } } }
            }
        }
    }

    private func hand(_ kind: CrewHand, side: CGFloat) {
        let skin = c(look.skin)
        move(scale: CGSize(width: side * 0.92, height: 0.92)) {
            switch kind {
            case .fist:
                d("M-7 0C-9 6 -8 13 -3 15C3 17 8 14 8 8C8 4 7 1 6 0Z", fill: skin, line: true)
                stroke("M-3 8q5 2 10 0M-2 12q4 1.5 8 0", Self.ink, 1.5, 0.6)
            case .open:
                d("M-6 0C-8 5 -8 9 -8 13L-9 21q0 3 2.4 3t2.6-3l.6-5 .3 9q.3 2.6 2.6 2.6t2.4-2.6l.2-9 1.6 8q.7 2.4 2.8 2t1.8-2.8L7 13C11 11 14 7 15 4q.6-2.6-1.6-3.2t-3.6 1.4L6 5V0Z", fill: skin, line: true)
            case .rest:
                d("M-6 0C-8 6 -8 13 -5 19C-2 23 4 22 6 17C7 12 7 5 6 0Z", fill: skin, line: true)
                d("M6 3C10 6 11 11 8 14", fill: skin, line: true)
                stroke("M-1 13v7", Self.ink, 1.5, 0.5)
            }
        }
    }

    private func held(_ prop: CrewProp) {
        switch prop {
        case .none, .cup, .mug: break
        case .watch:
            box(-9, -12, 18, 12, 4, Self.white)
            stroke("M0 -9v3h3", Self.ink, 1.6)
        case .capsule: move(0, 9, turn: 180) { move(0, -16, scale: CGSize(width: 1.25, height: 1.25)) { capsule(level) } }
        case .emptyCapsule: move(0, 24, scale: CGSize(width: 1.2, height: 1.2)) { capsule(0) }
        case .bag:
            move(0, 18) {
                stroke("M-14 12C-14 -6 14 -6 14 12")
                box(-27, 10, 54, 32, 8, c(0xB9A98C))
                stroke("M-14 10v32M14 10v32")
            }
        case .stamp: move(0, 14, turn: -70) { stroke("M0 -4V10", Self.ink, 7); box(-11, 9, 22, 10, 2.5, Self.ink, line: false) }
        }
    }

    private func cup(tea: Bool) {
        move(-8, -6) {
            if tea {
                stroke("M-9 -9H-13C-19 -9 -19 4 -13 4H-9", Self.ink, 2.6)
                d("M-10 -14H10V5C10 8 8 10 5 10H-5C-8 10 -10 8 -10 5Z", fill: Self.white, line: true)
                stroke("M-10 -6H10", Self.ink, 1.6)
            } else {
                d("M-9 -16H9L7 10H-7Z", fill: Self.white, line: true)
                d("M-8.3 -6H8.3L7 10H-7Z", fill: c(0x8FB0BA))
                stroke("M-9 -16H9L7 10H-7Z")
            }
            d("M12 6C11 10 6 11 2 10C-2 10 -3 7 0 6.5C-4 6 -4 2.5 0 2.5C-3 1 -2 -2 1 -1.5C5 -1 10 -1 12 2Z", fill: c(look.skin), line: true)
        }
    }

    private func lantern() {
        move(0, 20, turn: -(pose[.ls] + pose[.le] + pose[.lw])) {
            part("lantern") { a in
                a.stroke("M0 0V8", Self.ink, 2)
                a.box(-11, 8, 22, 28, 7, c(0xDAA340)); a.box(-6, 5, 12, 5, 1.5, Self.ink, line: false)
                a.circle(0, 22, 5, c(0xF3F1EC), line: false)
            }
        }
    }

    private func leg(left: Bool) {
        let side: CGFloat = left ? -1 : 1, colour = c(look.bottom)
        let (hip, knee, foot) = left ? (pose[.lh], pose[.lk], pose[.lf]) : (pose[.rh], pose[.rk], pose[.rf])
        let thigh = (128 * pose[.thigh]).rounded() / 2, shin: CGFloat = 58
        let id = left ? "leftLeg" : "rightLeg", facing = pose.walking ? -1 : side, front = seated
        let blade = look.prosthesis && !left
        move(100 + side * 13, 196, turn: hip) {
            part(id + "Upper", "\(thigh)") { a in
                a.circle(0, 0, 11.5, colour)
                a.circle(0, thigh, 10.6, colour)
                a.segment(25, 21, thigh, colour)
            }
            move(0, thigh, turn: knee) {
                move(0, shin, turn: foot) { part(id + "Shoe", "\(facing) \(front)") { $0.shoe(facing, front: front) } }
                part(id + "Lower") { a in
                    a.circle(0, 0, 9.3, colour, line: false)
                    if blade {
                        a.segment(21, 20, 16, colour)
                        a.d("M-4.5 16H4.5V\(f(shin - 2))H-4.5Z", fill: c(0xB9B5AC), line: true)
                        a.stroke("M-7 17H7", Self.ink, 4)
                    } else {
                        a.segment(21, 17, shin, colour)
                        a.stroke("M-6 2q6 3 11 0", Self.white, 1.6, 0.22)
                        a.d("M-9 \(f(shin - 5))h18v6h-18Z", fill: colour, line: true)
                    }
                }
            }
        }
    }

    private func shoe(_ facing: CGFloat, front: Bool) {
        let boots = worn.contains("trail-boots"), colour = c(boots ? 0x8A6543 : look.shoe)
        move(scale: CGSize(width: facing, height: 1)) {
            if boots { box(-9, -20, 18, 16, 3, colour) }
            if front {
                d("M-9 -7C-10 0 -12 6 -11 12H11C12 6 10 0 9 -7Z", fill: colour, line: true)
                stroke("M-11.5 11.5h23", Self.ink, 4); stroke("M-5 -1h10M-5 3h10", Self.ink, 1.6, 0.7)
            } else {
                d("M-8 -7C-9 0 -10 6 -9 11H19C20 5 14 2 8 -1C7 -4 7 -6 7 -8Z", fill: colour, line: true)
                stroke("M-9.5 11h28.5", Self.ink, 4); stroke("M2 -2l5 -3M5 1l5 -3", Self.ink, 1.6, 0.7)
            }
        }
    }

    private func capsule(_ level: Double) {
        let h: CGFloat = 34, fill = max(0, min(1, level)) * (h - 6)
        stroke("M-3.5 -18h7", Self.ink, 5)
        box(-8, -h / 2, 16, h, 8, Self.white, width: 2.8)
        if level > 0.02 { box(-5, h / 2 - 3 - fill, 10, fill, 5, Self.ink, line: false) }
        stroke("M-4 -9v9", c(0x8F8A81), 1.8, 0.5)
    }

    private func torso() {
        let cape = worn.contains("rain-cape"), top = c(cape ? 0xDAA340 : look.top)
        d("M80 186H120L122 212H78Z", fill: c(look.bottom))
        stroke("M100 196V214", Self.ink, 2, 0.6)
        d("M85 101C76 103 69 107 67 116C68 132 73 146 73 160C73 172 72 182 72 192C82 198 118 198 128 192C128 182 127 172 127 160C127 146 132 132 133 116C131 107 124 103 115 101Z", fill: top, line: true)
        shade("M112 102C116 124 117 160 114 196C120 195 125 194 128 192C128 182 127 172 127 160C127 146 132 132 133 116C131 107 124 103 115 101Z", 0.13)
        stroke("M72 186C82 192 118 192 128 186", Self.ink, 2)
        for x in stride(from: 78, to: 126, by: 6) { stroke("M\(x) \(x > 85 && x < 115 ? "190.4" : "189")v4", Self.ink, 1.4, 0.4) }
        stroke("M83 180L87 163H113L117 180", Self.ink, 2, 0.7)
        stroke("M76 150q6 3 9 1M124 146q-5 4 -9 3", Self.ink, 1.6, 0.4)
        if pose.strap {
            stroke("M80 104L125 176", Self.ink, 10.5)
            if !rim { stroke("M80 104L125 176", strapColour, 5.8) }
            if pose.capsuleOnChest { move(107, 147, turn: -32, scale: CGSize(width: 0.95, height: 0.95)) { capsule(level) } }
        }
        d("M91 82V101C94 108 106 108 109 101V82Z", fill: c(look.skin), line: true)
        shade("M91 90C97 97 104 97 109 90V82H91Z", 0.2)
        if look.style != .hijab {
            let hood = "M80 104C82 96 89 95 91 97C93 107 107 107 109 97C111 95 118 96 120 104C117 114 108 119 100 119C92 119 83 114 80 104Z"
            d(hood, fill: top, line: true); shade(hood, 0.12)
            stroke("M95 117v13M105 117v11", c(0xF3F1EC), 2)
        }
        if worn.contains("wool-scarf") {
            d("M80 98C88 110 112 110 120 98L122 108C112 120 88 120 78 108Z", fill: c(0x7C9A86), line: true)
            d("M108 112L112 138H122L119 109Z", fill: c(0x7C9A86), line: true)
        }
        if worn.contains("bow-tie") { d("M100 113L87 106V121ZM100 113L113 106V121Z", fill: c(0xB9796A), line: true); circle(100, 113.5, 3.2, Self.ink, line: false) }
    }

    // MARK: Head

    private func head() {
        part("headBack") { $0.headBack() }
        move(pose[.faceX], pose[.eyeY] * 0.4) { face() }
        part("headFront") { $0.headFront() }
    }

    private func headBack() {
        let skin = c(look.skin), hair = c(look.hair)
        switch look.style {
        case .bob: d("M100 13C72 11 62 32 63 54C64 70 61 82 66 93C72 97 82 96 86 91H114C118 96 128 97 134 93C139 82 136 70 137 54C138 32 128 11 100 13Z", fill: hair, line: true)
        case .bun:
            circle(107, 10, 12, hair)
            stroke("M98 6q8-5 15 1M97 12q9 5 18 1", Self.white, 1.6, 0.25)
            d("M100 17C74 17 68 36 70 56C71 68 74 74 78 78H122C126 74 129 68 130 56C132 36 126 17 100 17Z", fill: hair, line: true)
        case .curls:
            for (x, y, r) in [(74, 38, 10), (82, 26, 11), (95, 19, 11), (109, 20, 11), (121, 28, 10), (127, 40, 9), (71, 50, 8), (130, 51, 7)] as [(CGFloat, CGFloat, CGFloat)] { circle(x, y, r, hair) }
        case .hijab:
            d("M100 12C72 12 62 34 65 58C66 76 70 90 68 104C78 116 90 122 104 121C118 120 128 112 133 104C130 90 134 76 135 58C138 34 128 12 100 12Z", fill: hair, line: true)
            stroke("M74 100C84 110 104 114 126 100M72 88C80 100 92 106 106 107", Self.ink, 1.8, 0.4)
        case .turban: break
        }
        if look.style != .hijab { d("M74 56C68 53 68 66 75 69M126 56C132 53 132 66 125 69", fill: skin, line: true) }
        let brow = look.style == .hijab ? 30 : 22
        d("M74 50C74 32 84 \(brow) 100 \(brow)C116 \(brow) 126 32 126 50C126 64 123 74 115 82C109 88 105 90 100 90C95 90 91 88 85 82C77 74 74 64 74 50Z", fill: skin, line: true)
        shade("M118 34C122 54 118 72 102 90C107 89 110 87 115 82C123 74 126 64 126 50C126 42 123 37 118 34Z", 0.1)
        if look.beard { d("M75 58C77 70 80 76 85 82C91 88 95 90 100 90C105 90 109 88 115 82C120 76 123 70 125 58C121 67 117 70 111 70C106 67 94 67 89 70C83 70 79 67 75 58Z", fill: look.style.isHeadwear ? c(0x2A1E1A) : hair) }
    }

    private func headFront() {
        let hair = c(look.hair)
        switch look.style {
        case .bob:
            d("M71 66C68 36 80 18 101 18C122 18 132 36 129 66C127 58 125 50 121 43C112 44 100 41 92 33C88 42 77 48 74 54Z", fill: hair, line: true)
            stroke("M92 33C98 27 106 25 114 27M80 34C84 27 90 23 96 22M120 40C117 34 113 30 108 28", Self.white, 1.9, 0.24)
        case .bun:
            d("M73 56C70 34 82 20 100 20C118 20 130 34 127 56C124 46 116 37 100 36C84 37 76 46 73 56Z", fill: hair, line: true)
            stroke("M82 36C88 28 94 25 98 24M118 36C113 29 108 26 103 24", Self.white, 1.9, 0.28)
        case .curls:
            for (x, y, r) in [(79, 36, 7), (89, 30, 8), (101, 28, 8), (112, 31, 8), (121, 38, 6)] as [(CGFloat, CGFloat, CGFloat)] { circle(x, y, r, hair, line: false) }
            stroke("M73 46q4 3 7-3q4 5 9-3q5 5 11-1q5 5 11 1q4 5 8 2q3 5 8 3")
            stroke("M84 25q4-4 8-2M104 20q5-1 8 3", Self.white, 1.9, 0.2)
        case .hijab: d("M74 58C71 34 84 24 100 24C116 24 129 34 126 58C125 44 117 34 100 33C83 34 75 44 74 58Z", fill: hair, line: true)
        case .turban:
            d("M70 50C64 26 78 6 101 6C124 6 136 26 130 50C122 40 112 35 100 30C88 35 78 40 70 50Z", fill: hair, line: true)
            stroke("M74 34C90 30 104 20 112 8M127 36C112 32 98 22 88 9M84 40C96 30 112 18 124 18", Self.ink, 1.8, 0.45)
        }
        if look.hearingAid { d("M127 52q7 1 6 9q-1 5-5 6q3-7-1-15Z", fill: c(0xD6CAB4), line: true, width: 2); circle(126, 64, 2.4, c(0xD6CAB4), width: 1.6) }
        // Headphones go where a hat would sit, so the hat comes off for the meeting.
        if worn.contains("headphones") {
            let top: CGFloat = look.style == .turban ? 3 : look.style == .hijab ? 9 : 14
            let band = "M69 56C65 \(f(top + 12)) 80 \(f(top)) 100 \(f(top))C120 \(f(top)) 135 \(f(top + 12)) 131 56"
            stroke(band, Self.ink, 9.5); stroke(band, c(0xD6CAB4), 4.5)
            for x in [61.5, 125.5] as [CGFloat] { box(x, 48, 13, 25, 6, c(0xD6CAB4)); box(x + (x < 100 ? 8 : 0), 51, 5, 19, 2.5, Self.ink, line: false) }
            return
        }
        if worn.contains("knit-hat") {
            circle(100, 1, 8, c(0xF3F1EC))
            d("M68 38C66 12 82 4 100 4C118 4 134 12 132 38Z", fill: c(0xB9796A), line: true)
            box(64, 32, 72, 13, 6, c(0xB9796A)); stroke("M76 35v7M88 35v7M100 35v7M112 35v7M124 35v7", Self.ink, 1.6, 0.5)
        }
        if worn.contains("sun-hat") {
            d("M74 30C74 8 84 0 100 0C116 0 126 8 126 30Z", fill: c(0xE3C58A), line: true)
            path(CGPath(ellipseIn: CGRect(x: 48, y: 22, width: 104, height: 18), transform: nil), fill: c(0xE3C58A), stroke: Self.ink)
        }
        if worn.contains("meadow-flower") {
            for a in stride(from: 0.0, to: 360, by: 72) { move(128, 30, turn: a) { circle(0, -6, 4.6, c(0xDAA340), width: 1.8) } }
            circle(128, 30, 3.4, Self.ink, line: false)
        }
    }

    private func face() {
        let eyes: [CGFloat] = [88.5, 111.5], ey: CGFloat = 55
        for x in eyes {
            switch pose.eyes {
            case .open:
                move(scale: CGSize(width: 1, height: max(0.06, pose[.lid])), about: CGPoint(x: x, y: ey)) {
                    move(x, ey) {
                        part("eyeWhite\(x)", edge: false) { $0.d("M-6 .6Q0 -6.4 6 .4Q0 5.2 -6 .6Z", fill: Self.white) }
                        move(pose[.eyeX], pose[.eyeY]) { part("pupil\(x)", edge: false) { $0.circle(0, -0.2, 3.5, c(0x2A1E1A), line: false); $0.circle(1.1, -1.5, 1.1, Self.white, line: false) } }
                        part("lid\(x)", edge: false) { $0.stroke("M-6.4 .8Q0 -6.6 6.4 .4", Self.ink, 2.3); $0.stroke("M-3 4.4q3 1 6 0", Self.ink, 1.1, 0.35) }
                    }
                }
            case .happy: move(x, ey) { part("shutEye\(x)", "happy", edge: false) { $0.stroke("M-6 2q6-7 12 0", Self.ink, 2.4) } }
            case .shut: move(x, ey) { part("shutEye\(x)", "shut", edge: false) { $0.stroke("M-6 0q6 4.5 12 0", Self.ink, 2.4) } }
            case .squeeze: move(x, ey, scale: CGSize(width: x < 100 ? 1 : -1, height: 1)) { part("shutEye\(x)", "squeeze", edge: false) { $0.stroke("M-5 -4l9 4-9 4", Self.ink, 2.4) } }
            case .dizzy:
                part("dizzyEye\(x)", edge: false) { $0.circle(x, ey, 6.3, Self.white, width: 2) }
                move(x, ey, turn: spin) { part("swirl\(x)", edge: false) { $0.stroke("M0 0c1.5-2 3.5 0 2.5 2c-1 2-4.5 2-5-.5c-.5-2.5 1.5-5.5 4.5-5", Self.ink, 1.7) } }
            }
        }
        let browColour = look.style.isHeadwear ? c(0x2A1E1A) : c(look.hair)
        for (s, x) in [(-1.0, eyes[0]), (1.0, eyes[1])] as [(CGFloat, CGFloat)] {
            move(x, ey - 10 - pose[.browLift], turn: -pose[.browTurn] * s, scale: CGSize(width: s, height: 1)) { part("brow\(x)", edge: false) { $0.stroke("M-6 1.5Q1 -2.5 7 1.8", browColour, 2.9) } }
        }
        move(100, 58, scale: CGSize(width: pose[.faceX] < -3 ? -1 : 1, height: 1)) { part("nose", edge: false) { $0.stroke("M1.5 0C3 5 5 8 3.5 10q-3 1.5 -6.5 0", Self.ink, 1.7, 0.55) } }
        part("mouth", "\(pose.mouth)", edge: false) { $0.mouth() }
        if look.glasses || worn.contains("round-glasses") {
            part("glasses", edge: false) { a in
                for x in eyes { a.box(x - 8.5, ey - 7.5, 17, 15.5, 6.5, nil, width: 2.2) }
                a.stroke("M97 54q3-2 6 0", Self.ink, 2.2)
            }
        }
    }

    private func mouth() {
        let line = look.beard ? c(0xF0D9C8) : Self.ink, dark = c(0x5B2A25)
        move(100, 76) {
            switch pose.mouth {
            case .calm: stroke("M-6 0q6 2.5 12-.4", line, 2.1)
            case .smile: stroke("M-8.5 -1.5q8.5 7 17 0", line, 2.2)
            case .flat: stroke("M-5.5 .5h11", line, 2.1)
            case .smirk: stroke("M-7 .8q8 1.5 14-3.2", line, 2.2)
            case .pout: stroke("M-7 3q7-5.5 14 0", line, 2.2)
            case .wavy: stroke("M-8.5 1q2.8-3.4 5.6 0t5.6 0 5.6 0", line, 2.1)
            case .o: path(CGPath(ellipseIn: CGRect(x: -3.8, y: -3.8, width: 7.6, height: 9.2), transform: nil), fill: dark, stroke: Self.ink, width: 1.7)
            case .grin:
                d("M-9.5 -2.5q9.5 2 19 0q-1.5 10.5-9.5 10.5t-9.5-10.5Z", fill: dark, line: true, width: 2)
                d("M-8 -1.4q8 1.7 16 0l-.7 3q-7.3 1.3-14.6 0Z", fill: Self.white)
            case .grit:
                box(-8.5, -3, 17, 7.5, 3, Self.white, width: 2)
                stroke("M-4 -3v7.5M0 -3v7.5M4 -3v7.5M-8.5 .7h17", Self.ink, 1.1)
            }
        }
    }
}

extension CrewPose {
    /// The same movement, seated in the wheelchair.
    mutating func sitInChair() {
        let up = self[.drop]
        for (j, v) in [(Joint.thigh, 0.38), (.lh, 6), (.lk, -6), (.rh, -6), (.rk, 6), (.lf, 0), (.rf, 0), (.lean, self[.lean] * 0.4), (.drop, 40 + (up < 30 ? min(0, up) : 0))] { self[j] = v }
        box = false
        walking = false
    }
}

// MARK: - Layers

/// The figure as a stack of small pictures that Core Animation moves. Each part is drawn once, then only its transform changes,
/// so a moving character costs almost no drawing. The white edges lie together under all the ink, as in the two passes of `CrewArt.draw`.
@MainActor
final class CrewLayers {
    let root = CALayer()
    /// Holds the figure, and hides what is under water.
    let clip = CALayer()
    /// Never drawn into. It only keeps track of nested transforms.
    let space = CrewLayers.bitmap(1, 1)!
    private let edges = CALayer(), inks = CALayer()
    private struct Picture { var box: CGRect; var ink: CGImage?; var edge: CGImage? }
    private final class Slot { let layer = CALayer(); var picture = ""; var at = CGAffineTransform.identity; var order = -1; var used = 0 }
    private var pictures: [String: Picture] = [:]
    private var slots: [String: Slot] = [:]
    private var frame = 0, count = 0, reordered = false
    private var scale: CGFloat = 0

    init() { clip.addSublayer(root); root.addSublayer(edges); root.addSublayer(inks) }

    private static func bitmap(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }

    /// Call when the look, the clothes or the strap colour change.
    func forget() { pictures = [:]; for s in slots.values { s.picture = "" } }

    /// `body` places the parts. The figure stands on the bottom edge of `place`, as in `CrewDrawing.draw`.
    /// `turn` in degrees about the raised hand, `squash` about the feet.
    func show(in place: CGRect, backing: CGFloat, mirrored: Bool, turn: Double = 0, squash: Double = 1, _ body: () -> Void) {
        let size = place.size
        let s = min(size.width / CrewArt.frame.width, size.height / CrewArt.frame.height)
        guard s > 0 else { return }
        // Twice the pixels, so that turned pictures stay sharp.
        if abs(scale - s * backing * 2) > 0.001 { scale = s * backing * 2; forget() }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        var m = CGAffineTransform(a: mirrored ? -s : s, b: 0, c: 0, d: s, tx: place.midX - (mirrored ? -1 : 1) * CrewArt.frame.width / 2 * s, ty: place.maxY - CrewArt.frame.height * s)
        if squash != 1 {
            let y = place.minY + place.height * CrewArt.floor / CrewArt.frame.height
            m = m.concatenating(CGAffineTransform(a: 1, b: 0, c: 0, d: squash, tx: 0, ty: y * (1 - squash)))
        }
        if turn != 0 {
            let hand = CGPoint(x: place.minX + place.width * 0.6, y: place.minY + place.height * 0.07)
            m = m.concatenating(CGAffineTransform(translationX: -hand.x, y: -hand.y)).concatenating(CGAffineTransform(rotationAngle: turn * .pi / 180)).concatenating(CGAffineTransform(translationX: hand.x, y: hand.y))
        }
        root.position = CGPoint(x: m.tx, y: m.ty)
        root.setAffineTransform(CGAffineTransform(a: m.a, b: m.b, c: m.c, d: m.d, tx: 0, ty: 0))
        frame += 1; count = 0
        body()
        for s in slots.values where s.layer.isHidden != (s.used != frame) { s.layer.isHidden.toggle() }
        if reordered {
            reordered = false
            for parent in [edges, inks] {
                parent.sublayers = slots.values.filter { $0.layer.superlayer === parent }.sorted { ($0.used == frame ? $0.order : 0) < ($1.used == frame ? $1.order : 0) }.map(\.layer)
            }
        }
        CATransaction.commit()
        if pictures.count > 200 { forget() }
    }

    /// Hands a repeating movement to Core Animation, which then plays it without this app. Only for movements whose parts keep their shape.
    func loop(seconds: Double, from phase: Double, frames: Int, _ show: (Double) -> Void) {
        var path: [String: [(CGPoint, CATransform3D)]] = [:]
        for i in 0...frames {
            show(Double(i) / Double(frames))
            for (id, s) in slots where s.used == frame { path[id, default: []].append((s.layer.position, s.layer.transform)) }
        }
        let began = CACurrentMediaTime() - phase * seconds
        for (id, steps) in path where steps.count == frames + 1 {
            guard let l = slots[id]?.layer else { continue }
            let place = CAKeyframeAnimation(keyPath: "position"), turn = CAKeyframeAnimation(keyPath: "transform")
            place.values = steps.map { NSValue(point: $0.0) }; turn.values = steps.map { NSValue(caTransform3D: $0.1) }
            for a in [place, turn] {
                a.duration = seconds; a.repeatCount = .infinity; a.beginTime = l.convertTime(began, from: nil)
                l.add(a, forKey: a.keyPath)
            }
        }
    }
    func endLoop() { for s in slots.values { s.layer.removeAllAnimations() } }

    func place(_ id: String, _ key: String, at: CGAffineTransform, edge: Bool, art: CrewArt, _ body: (CrewArt) -> Void) {
        count += 1
        let name = id + " " + key
        let p = pictures[name] ?? draw(art, edge: edge, body)
        pictures[name] = p
        put(id, name, p.box, p.ink, at, in: inks)
        if edge { put("edge " + id, name, p.box, p.edge, at, in: edges) }
    }

    private func put(_ id: String, _ name: String, _ box: CGRect, _ image: CGImage?, _ at: CGAffineTransform, in parent: CALayer) {
        let s = slots[id] ?? Slot()
        if slots[id] == nil { slots[id] = s; s.layer.anchorPoint = .zero; parent.addSublayer(s.layer) }
        s.used = frame
        if s.order != count { s.order = count; reordered = true }
        let fresh = s.picture != name
        if fresh { s.picture = name; s.layer.contents = image; s.layer.bounds = CGRect(origin: .zero, size: box.size) }
        guard fresh || !near(s.at, at) else { return }
        s.at = at
        s.layer.position = box.origin.applying(at)
        s.layer.setAffineTransform(CGAffineTransform(a: at.a, b: at.b, c: at.c, d: at.d, tx: 0, ty: 0))
    }
    private func near(_ x: CGAffineTransform, _ y: CGAffineTransform) -> Bool {
        abs(x.a - y.a) + abs(x.b - y.b) + abs(x.c - y.c) + abs(x.d - y.d) < 0.0005 && abs(x.tx - y.tx) + abs(x.ty - y.ty) < 0.02
    }

    private func draw(_ art: CrewArt, edge: Bool, _ body: (CrewArt) -> Void) -> Picture {
        var a = art, box = CGRect.null
        a.layers = nil
        a.ctx = Self.bitmap(1, 1)!
        a.measure = { box = box.union($0) }
        body(a)
        a.measure = nil
        guard !box.isNull else { return Picture(box: .zero) }
        box = box.integral
        func image(rim: Bool) -> CGImage? {
            guard let c = Self.bitmap(Int((box.width * scale).rounded(.up)), Int((box.height * scale).rounded(.up))) else { return nil }
            c.translateBy(x: 0, y: CGFloat(c.height))
            c.scaleBy(x: CGFloat(c.width) / box.width, y: -CGFloat(c.height) / box.height)
            c.translateBy(x: -box.minX, y: -box.minY)
            a.ctx = c; a.rim = rim
            body(a)
            return c.makeImage()
        }
        return Picture(box: box, ink: image(rim: false), edge: edge ? image(rim: true) : nil)
    }
}
