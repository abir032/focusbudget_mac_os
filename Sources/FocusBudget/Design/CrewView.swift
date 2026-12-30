import SwiftUI
import AppKit
import FBCore

/// What the character is doing right now.
enum CrewAct: Equatable {
    case gesture(CrewGesture)
    case feeling(CrewFeeling)

    func pose(at t: Double, still: Bool) -> CrewPose {
        switch self {
        case .gesture(let g): g.pose(at: t, still: still)
        case .feeling(let f): f.pose(at: t, still: still)
        }
    }
    var keepsMoving: Bool {
        switch self {
        case .gesture(let g): g.loops || g == .bag
        case .feeling(let f): [.happy, .focused, .impatient, .sorry, .dizzy].contains(f)
        }
    }
    var watchesCursor: Bool {
        switch self {
        case .gesture(let g): ![.sleep, .stretch, .work, .tapWrist, .think, .look].contains(g)
        case .feeling(let f): ![.annoyed, .notAmused, .content, .focused, .impatient].contains(f)
        }
    }
}

/// The character inside a window. Draws only while something moves: when it settles, a slow check waits for the next blink or for the cursor.
struct CrewView: NSViewRepresentable {
    @Environment(AppModel.self) private var model
    @Environment(\.live) private var live
    var act: CrewAct = .gesture(.stand)
    var look: CrewLook?
    var level: Double?
    /// Pictures in lists do not move.
    var still = false
    var facingRight = false
    /// Wind and fish of the scene it stands in.
    var link: StageLink?
    var always = false

    func makeNSView(context: Context) -> CrewNSView { CrewNSView() }
    func updateNSView(_ v: CrewNSView, context: Context) {
        v.still = still
        v.inWindow = !always
        v.stage = link; link?.crew = v
        v.facingRight = facingRight
        v.strap = NSColor(live.mark)
        v.worn = look == nil ? model.wornItems : []
        v.speed = model.settings.temperament.speed
        v.level = level ?? max(0, 1 - model.budget.fraction)
        v.look = look ?? model.settings.crewLook
        v.act = act
    }
    static func dismantleNSView(_ v: CrewNSView, coordinator: ()) { v.stop() }
}

@MainActor
class CrewNSView: NSView {
    var look = CrewMember.mina.look { didSet { if look != oldValue { layers.forget(); wake() } } }
    var act = CrewAct.gesture(.stand) { didSet { if act != oldValue { started = CACurrentMediaTime(); swingUntil = started + 8; wake() } } }
    var level = 0.5 { didSet { if abs(level - oldValue) > 0.004 { wake() } } }
    var worn: Set<String> = [] { didSet { if worn != oldValue { layers.forget(); wake() } } }
    var strap = NSColor.red { didSet { if strap != oldValue { layers.forget(); show() } } }
    var speed = 1.0
    /// Changing this wipes the old drawing, or it would stay behind the moving layers.
    var still = false { didSet { if still != oldValue { needsDisplay = true; wake() } } }
    /// In a window the character pauses while the app is not in front. On the desktop it does not.
    var inWindow = false
    var facingRight = false { didSet { if facingRight != oldValue { show() } } }
    /// Carried by its raised hand: it swings, and its legs swing after it.
    var held = false { didSet { if held != oldValue { heldX = nil; heldSpeed = 0; wake() } } }
    /// Falling or hopping.
    var airborne = false { didSet { if airborne != oldValue { wake() } } }
    /// On an edge with its legs over it.
    var seated = false { didSet { if seated != oldValue { swingUntil = CACurrentMediaTime() + 8; wake() } } }
    /// Its legs swing for a while after it sits down or did something, not all day.
    private var swingUntil = 0.0
    /// The laptop is out. It shows on an edge, and wherever the gesture goes with it.
    var laptop = false { didSet { if laptop != oldValue { wake() } } }
    private var lapGesture: CrewGesture? { if case .gesture(let g) = act { g } else { nil } }
    private var onLap: Bool { laptop && (seated || lapGesture?.keepsLaptop == true) }
    /// Knees bent before a jump, looking where it goes: right and down are positive.
    var crouch: CGPoint? { didSet { if crouch != oldValue { wake() } } }
    /// Leaning in from the left (-1) or right (1) side of the screen.
    var tuck = 0 { didSet { if tuck != oldValue { wake() } } }
    /// Where the figure stands in this view, when that is not all of it.
    var place: CGRect? { didSet { if place != oldValue { show() } } }
    /// Nothing of it shows below this height.
    var waterline: Double? { didSet { if waterline != oldValue { show() } } }
    private var turn = 0.0, turnSpeed = 0.0, squash = 1.0, squashSpeed = 0.0
    /// Where the hand that carries it is.
    var gripX: Double?
    private var heldX: Double?, heldSpeed = 0.0

    /// Moves it for one frame. Returns whether it goes on.
    func advance(_ dt: Double) -> Bool { false }
    /// One bend of the knees after a landing.
    func squashOnce() { if !reduceMotion { squashSpeed = -4.2; wake() } }
    func hangStraight() { turn = 0; turnSpeed = 0; show() }

    /// How often a looping movement plays before it rests. Nil goes on for as long as it is asked to.
    var plays: Int?
    private var playSeconds: Double? {
        guard let plays, case .gesture(let g) = act, g.loops else { return nil }
        return Double(plays) * (g == .walk ? 5 * g.duration : g.duration) / speed      // five steps make one walk
    }
    /// What it does now: after its last play it only stands and blinks.
    private var current: CrewAct { playSeconds.map { CACurrentMediaTime() - started > $0 } == true ? .gesture(.stand) : act }
    var hasPlayedOut: Bool { current != act }
    func playAgain() { if current != act { started = CACurrentMediaTime(); wake() } }

    /// The pendulum and the landing, with the prototype's springs.
    private func swing(_ dt: Double) -> Bool {
        if held {
            let x = gripX ?? NSEvent.mouseLocation.x, v = heldX.map { (x - $0) / max(dt, 0.001) } ?? 0
            turnSpeed += (-turn * 46 - turnSpeed * 4.2 - (v - heldSpeed) * 0.055) * dt - v * 0.0032 * dt * 21
            turn = max(-50, min(50, turn + turnSpeed * dt * 2.85))
            heldX = x; heldSpeed = v
        } else {
            turnSpeed += (-turn * 120 - turnSpeed * 13) * dt; turn += turnSpeed * dt
        }
        squashSpeed += ((1 - squash) * 380 - squashSpeed * 20) * dt
        squash = max(0.86, min(1.06, squash + squashSpeed * dt))
        let on = held || airborne || abs(turn) > 0.2 || abs(turnSpeed) > 1 || abs(squash - 1) > 0.002 || abs(squashSpeed) > 0.02
        if !on { turn = 0; turnSpeed = 0; squash = 1; squashSpeed = 0 }
        return on
    }
    private func shape(_ p: inout CrewPose, _ t: Double) {
        if held {
            let dizzy = act == .feeling(.dizzy), w = sin(t * 9) * (dizzy ? 16 : 5)
            if dizzy { let hang = CrewGesture.hang.pose(at: 0); for j in [Joint.ls, .le, .rs, .re, .lean] { p[j] = hang[j] }; p.rightHand = .fist; p.rightBehind = true; p[.sway] = 0 }
            for (j, v) in [(Joint.lh, 4 - turn * 0.5 + w), (.rh, -4 - turn * 0.5 - w), (.lk, 10 + turn * 0.2), (.rk, -10 + turn * 0.2), (.lf, 16), (.rf, -16)] { p[j] = v }
            p[.head] -= turn * 0.35
        } else if airborne {
            for (j, v) in [(Joint.ls, 128.0), (.le, 24), (.rs, -128), (.re, -24), (.lh, 16), (.rh, -16), (.lk, -24), (.rk, 24)] { p[j] = v }
            p.leftHand = .open; p.rightHand = .open
        } else if let c = crouch {
            for (j, v) in [(Joint.thigh, 0.82), (.drop, 11.5), (.ls, 30), (.le, 8), (.rs, -30), (.re, -8), (.lh, 8), (.rh, -8), (.lk, -10), (.rk, 10), (.browLift, -1), (.eyeX, c.x * 2.2), (.eyeY, c.y * 2.1), (.faceX, c.x * 1.8)] { p[j] = v }
            p.mouth = .flat
        } else if onLap { p.takeLaptop(during: lapGesture, at: max(0, t - started) * speed, onEdge: seated)
        } else if seated {
            p.sit()
            if !reduceMotion, t > 0, t < swingUntil {
                let a = 7 * min(1, swingUntil - t)
                p[.lk] += sin(t * 2.1) * a; p[.rk] += sin(t * 2.1 + 1.9) * a
            }
        } else if tuck != 0 { p[.lean] -= Double(tuck) * 15; p[.head] += Double(tuck) * 7 }
    }
    /// The scene around it, if there is one.
    weak var stage: StageLink?
    static var pretendInFront = false

    private var now = CrewPose()
    private var speeds = [Double](repeating: 0, count: Joint.allCases.count)
    private var shownLevel = 0.5
    private var started = CACurrentMediaTime()
    private var last: CFTimeInterval = 0
    private var link: CADisplayLink?
    private var idle: Timer?
    private var nextBlink = CACurrentMediaTime() + 2
    private var cursor = CGPoint.zero
    private var cursorMoved = 0.0
    private var fresh = true
    private let layers = CrewLayers()

    /// Puts the current pose on screen. Pictures that never move are drawn once instead.
    private func show() {
        guard !still, bounds.width > 0 else { layers.root.isHidden = true; needsDisplay = true; return }
        if layers.clip.superlayer == nil { layer?.addSublayer(layers.clip) }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layers.clip.masksToBounds = waterline != nil
        layers.clip.frame = CGRect(x: 0, y: 0, width: bounds.width, height: waterline ?? bounds.height)
        CATransaction.commit()
        layers.root.isHidden = false
        layers.show(in: figureRect, backing: window?.backingScaleFactor ?? 2, mirrored: facingRight, turn: turn, squash: squash) {
            CrewArt.place(in: layers, look: look, pose: now, level: shownLevel, strap: strap.cgColor, worn: worn, spin: spin)
        }
    }
    private var spin: Double { (CACurrentMediaTime() * 420).truncatingRemainder(dividingBy: 360) }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        setAccessibilityElement(false)
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification, Power.changed] {
            NotificationCenter.default.addObserver(self, selector: #selector(conditionsChanged), name: name, object: nil)
        }
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private var reduceMotion: Bool { still || Power.saving || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    var mayMove: Bool { window?.isVisible == true && !reduceMotion && (!inWindow || NSApp.isActive || Self.pretendInFront) }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); window == nil ? stop() : wake() }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); show() }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); show() }
    @objc private func conditionsChanged() { wake() }

    func stop() { link?.invalidate(); link = nil; idle?.invalidate(); idle = nil; if looping { looping = false; layers.endLoop() } }

    // MARK: Gliding
    // Moving a window costs more than moving a layer, so on the desktop the window covers the whole way and the figure slides inside it.

    private struct Glide { var from: CGFloat; var to: CGFloat; var began: Double; var seconds: Double }
    private var glide: Glide?
    var gliding: Bool { glide != nil }
    /// Where the figure is now, counted from the left edge of the view.
    var glideX: CGFloat {
        guard let g = glide else { return 0 }
        return g.from + (g.to - g.from) * min(1, (CACurrentMediaTime() - g.began) / g.seconds)
    }
    /// The square the figure stands in.
    var figureRect: CGRect {
        let h = bounds.height - headroom
        return glide != nil ? CGRect(x: glideX, y: headroom, width: h, height: h) : place ?? CGRect(x: 0, y: headroom, width: bounds.width, height: h)
    }
    /// Space above the figure for a tall hat.
    var headroom: CGFloat = 0 { didSet { if headroom != oldValue { show() } } }

    func startGlide(from: CGFloat, to: CGFloat, seconds: Double) {
        glide = Glide(from: from, to: to, began: CACurrentMediaTime(), seconds: seconds)
        show()
        let a = CABasicAnimation(keyPath: "position.x"), x = layers.root.position.x
        a.fromValue = x; a.toValue = x + to - from; a.duration = seconds
        a.fillMode = .forwards; a.isRemovedOnCompletion = false
        layers.root.add(a, forKey: "glide")
    }
    func endGlide() { glide = nil; layers.root.removeAnimation(forKey: "glide"); show() }

    // MARK: Walking
    // The longest movement. Its parts never change shape, so after the first steps Core Animation plays it alone.

    private var looping = false
    private var loopStarted = 0.0
    private var loopPhase: Double { ((CACurrentMediaTime() - loopStarted) * speed / CrewGesture.walk.duration).truncatingRemainder(dividingBy: 1) }
    private func loopWalk() {
        link?.invalidate(); link = nil
        looping = true; loopStarted = started; shownLevel = level
        if let playSeconds {
            let began = started
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, playSeconds - (CACurrentMediaTime() - began)) + 0.02) { [weak self] in if let self, self.looping, self.started == began { self.wake() } }
        }
        let phase = loopPhase
        layers.loop(seconds: CrewGesture.walk.duration / speed, from: phase, frames: 24) { p in
            now = CrewGesture.walk.pose(at: p * CrewGesture.walk.duration * 0.99999)
            show()
        }
    }

    func wake() {
        guard window != nil else { return }
        idle?.invalidate(); idle = nil
        if looping {
            looping = false
            layers.endLoop()
            now = CrewGesture.walk.pose(at: loopPhase * CrewGesture.walk.duration)
        }
        guard mayMove else {
            link?.invalidate(); link = nil
            now = act.pose(at: 0, still: true); shape(&now, 0); turn = 0; squash = 1; shownLevel = level
            show()
            return
        }
        if fresh { now = act.pose(at: 0, still: false); shownLevel = level; fresh = false }
        guard link == nil else { return }
        last = 0
        let l = displayLink(target: self, selector: #selector(frameTick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30)
        l.add(to: .main, forMode: .common)
        link = l
    }

    private func rest() {
        link?.invalidate(); link = nil
        // Often enough for its eyes while the cursor is in use, every two seconds when it is not.
        let act = current
        let now = CACurrentMediaTime(), wait = act.watchesCursor && now - cursorMoved < 4 ? 0.25 : min(2, max(0.05, nextBlink - now))
        let t = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let m = NSEvent.mouseLocation
                if act.watchesCursor, hypot(m.x - self.cursor.x, m.y - self.cursor.y) > 6 { self.cursorMoved = CACurrentMediaTime(); self.wake() }
                else if CACurrentMediaTime() >= self.nextBlink { self.wake() }
                else { self.rest() }
            }
        }
        t.tolerance = wait / 5
        RunLoop.main.add(t, forMode: .common)
        idle = t
    }

    @objc private func frameTick(_ l: CADisplayLink) { tick(at: l.timestamp) }
    /// One frame. `--only=play` calls it itself, because a display that is off sends none.
    func tick(at t: Double) {
        guard mayMove else { wake(); return }
        let act = current
        let dt = last == 0 ? 1 / 30 : min(0.05, t - last)
        last = t
        let travelling = advance(dt), swinging = swing(dt) || travelling
        if act == .gesture(.walk), !held, !airborne, !swinging, t - started > 0.35, stage?.busy != true, abs(level - shownLevel) < 0.03 { loopWalk(); return }
        var target = act.pose(at: (t - started) * speed, still: false)
        shape(&target, t)

        // Pupils first, then the face, then the head.
        cursor = NSEvent.mouseLocation
        let fish = stage?.fish, wind = stage?.gust ?? 0
        if crouch == nil, act.watchesCursor || (fish != nil && act == .gesture(.walk)), let g = gaze(at: fish ?? cursor) {
            target[.eyeX] = g.x * 2.7; target[.eyeY] = g.y * 2.1
            if !target.walking { target[.faceX] = g.x * 2.3; target[.head] += g.x * 4.5 }
        }

        // A gust pushes it a little.
        target[.lean] += wind * 2.4; target[.head] += wind * 3.5

        // Two half steps keep the stiff springs steady at 30 frames a second.
        var moving = act.keepsMoving || swinging || stage?.busy == true || seated && !laptop && t < swingUntil
        // Between two bursts of typing it rests; the next blink wakes it.
        if act == .gesture(.work) || onLap && lapGesture == .stand { moving = moving || CrewGesture.types(at: (t - started) * speed) }
        for _ in 0..<2 {
            for j in Joint.allCases {
                let i = j.rawValue
                let (stiff, damp): (Double, Double) = switch j {
                case .eyeX, .eyeY: (420, 34)
                case .head, .faceX: (90, 15)
                case .lh, .lk, .lf, .rh, .rk, .rf: held || airborne ? (70, 7) : (420, 36)
                default: act.keepsMoving ? (420, 36) : (210, 22)
                }
                speeds[i] += ((target.joints[i] - now.joints[i]) * stiff - speeds[i] * damp) * dt / 2
                now.joints[i] += speeds[i] * dt / 2
                if abs(speeds[i]) > 0.6 || abs(target.joints[i] - now.joints[i]) > 0.12 { moving = true }
            }
        }
        let joints = now.joints
        now = target
        now.joints = joints
        shownLevel += (level - shownLevel) * min(1, dt * 8)

        if t > nextBlink {
            moving = true
            if t > nextBlink + 0.11 { nextBlink = t + .random(in: 1.6...5.6) } else { now[.lid] = 0.06 }
        }
        if case .gesture(let g) = act, !g.loops, t - started < g.duration { moving = true }
        show()
        if !moving { rest() }
    }

    /// Where a point of the screen is from the eyes, each way -1 to 1. Nil when it is far away.
    private func gaze(at p: CGPoint) -> CGPoint? {
        guard let window else { return nil }
        let eyes = window.convertPoint(toScreen: convert(CGPoint(x: figureRect.midX, y: figureRect.minY + figureRect.height * 0.17), to: nil))
        let dx = p.x - eyes.x, dy = eyes.y - p.y, d = hypot(dx, dy)
        guard d > 1, d < 700 else { return nil }
        let g = min(1, d / 110)
        return CGPoint(x: dx / d * g * (facingRight ? -1 : 1), y: dy / d * g)
    }

    /// The layers as one picture, and the share of pixels that clearly differ from the plain drawing. For `--only=layers`.
    func compare(_ act: CrewAct, scale: Int = 2) -> (picture: CGImage?, differs: Double) {
        self.act = act; stop()
        now = act.pose(at: 0, still: true); shownLevel = level
        show()
        let w = Int(bounds.width) * scale, h = Int(bounds.height) * scale
        func picture(_ body: (CGContext) -> Void) -> CGContext? {
            guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
            c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
            body(c)
            return c
        }
        guard let a = picture({ self.layer?.render(in: $0) }),
              let b = picture({ CrewDrawing.draw($0, in: self.bounds, look: self.look, pose: self.now, level: self.level, strap: self.strap, worn: self.worn, spin: self.spin, mirrored: self.facingRight) }),
              let x = a.data?.assumingMemoryBound(to: UInt8.self), let y = b.data?.assumingMemoryBound(to: UInt8.self) else { return (nil, 1) }
        var far = 0
        for i in stride(from: 0, to: w * h * 4, by: 4) where (0..<4).contains(where: { abs(Int(x[i + $0]) - Int(y[i + $0])) > 90 }) { far += 1 }
        return (a.makeImage(), Double(far) / Double(w * h))
    }

    override func draw(_ dirty: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        // On screen the layers show the figure. Snapshots still ask for a drawing.
        if !still, NSGraphicsContext.current?.isDrawingToScreen == true { return }
        CrewDrawing.draw(ctx, in: figureRect, look: look, pose: now, level: shownLevel, strap: strap, worn: worn, spin: spin, mirrored: facingRight)
    }
}

@MainActor
enum CrewDrawing {
    /// Fits the 200 x 340 frame into a rectangle, standing on its bottom edge. The rig walks to the left; `mirrored` turns it round.
    static func draw(_ ctx: CGContext, in r: CGRect, look: CrewLook, pose: CrewPose, level: Double, strap: NSColor, worn: Set<String>, spin: Double = 0, mirrored: Bool = false) {
        let s = min(r.width / CrewArt.frame.width, r.height / CrewArt.frame.height)
        ctx.saveGState()
        ctx.translateBy(x: r.midX, y: r.maxY - CrewArt.frame.height * s)
        ctx.scaleBy(x: mirrored ? -s : s, y: s)
        ctx.translateBy(x: -CrewArt.frame.width / 2, y: 0)
        CrewArt.draw(in: ctx, look: look, pose: pose, level: level, strap: strap.cgColor, worn: worn, spin: spin)
        ctx.restoreGState()
    }
}

extension AppModel {
    /// Bought items it wears. Only while the playful layer is on.
    var wornItems: Set<String> {
        let own = playfulOn ? Set(Shop.items.filter { equipped($0.id) }.map(\.id)) : []
        return inMeeting ? own.union(["headphones"]) : own
    }
}

/// The wooden pier. Night has its own planks.
struct Pier: View {
    var night = false
    var planks = 7
    /// A straight walkway across the frame instead of a stage.
    var flat = false
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height - 16, top = h * 0.52, inset = flat ? 0 : w * 0.1
            let (a, b, c) = night ? (0x5B5650, 0x4A4641, 0x34322F) : (0xC8B08A, 0xB39A74, 0x8B7657) as (UInt32, UInt32, UInt32)
            let ink = GraphicsContext.Shading.color(Color(hex: 0x0E0E0E))
            func x(_ f: CGFloat, _ y: CGFloat) -> CGFloat { let i = inset * (1 - y / top); return i + f * (w - 2 * i) }
            for f in [0.12, 0.86] {
                let leg = Path(CGRect(x: f * w, y: h - 4, width: 9, height: 20))
                ctx.fill(leg, with: .color(Color(hex: c))); ctx.stroke(leg, with: ink, lineWidth: 1.6)
            }
            var deck = Path(); deck.addLines([CGPoint(x: inset, y: 0.8), CGPoint(x: w - inset, y: 0.8), CGPoint(x: w, y: top), CGPoint(x: 0, y: top)]); deck.closeSubpath()
            let front = Path(CGRect(x: 0, y: top, width: w, height: h - 3 - top))
            for (p, colour) in [(deck, a), (front, b)] { ctx.fill(p, with: .color(Color(hex: colour))); ctx.stroke(p, with: ink, lineWidth: 1.6) }
            for i in 1..<planks {
                let f = CGFloat(i) / CGFloat(planks)
                var p = Path(); p.move(to: CGPoint(x: x(f, 0), y: 0)); p.addLine(to: CGPoint(x: x(f, top), y: top)); p.addLine(to: CGPoint(x: x(f, top), y: h - 3))
                ctx.stroke(p, with: .color(Color(hex: 0x0E0E0E, opacity: 0.45)), lineWidth: 1.1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The character on its pier in a small window onto the place (spec PL3). Moves only while the app is in front.
struct CrewStage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    var act: CrewAct
    var look: CrewLook?
    var figure: CGFloat = 186
    /// Where the character stands, as a share of the width.
    var x: CGFloat = 0.5
    var pierWidth: CGFloat = 140
    var pierHeight: CGFloat = 50
    /// How much of the pier shows above the bottom edge.
    var pierShows: CGFloat = 36
    var radius: CGFloat = FB.Radius.scene
    var focus = CGPoint(x: 0.62, y: 0.5)
    /// Set for scenes that should stay plain water, such as the popover.
    var calm = false
    /// How often a movement plays before the character rests.
    var plays: Int?
    var showsCrew = true
    /// Keeps moving while its window is behind another app.
    var always = false
    /// Where its words start, from the top.
    var wordsTop: CGFloat = 10
    @State private var link = StageLink()
    @State private var words = StageWords()

    var body: some View {
        let mood = model.sceneMood(dark: scheme == .dark)
        GeometryReader { g in
            ZStack(alignment: .bottomLeading) {
                if let mood { SceneView(mood: mood, productiveMode: calm || model.settings.productiveMode, focus: focus, zones: [.init(x: 0.05...0.3, y: 0.76...0.86), .init(x: 0.74...0.95, y: 0.76...0.86)], link: link, always: always) }
                else { FB.Ink.paperSunk }
                Pier(night: mood == .night).frame(width: pierWidth, height: pierHeight).offset(x: g.size.width * x - pierWidth / 2, y: pierHeight - pierShows)
                if showsCrew {
                    let feet = pierShows - pierHeight * 0.3
                    let home = CGPoint(x: g.size.width * x, y: g.size.height - feet)
                    StageCrew(act: act, look: look, link: link, words: words, always: always, plays: plays, figure: figure, home: home, pier: home.x - pierWidth / 2...home.x + pierWidth / 2)
                    if let line = words.line ?? model.jobLine {
                        Text(line).font(.system(size: 12, weight: .medium)).foregroundStyle(FB.Ink.ink).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(FB.Ink.paperRaised))
                            .frame(maxWidth: min(170, g.size.width - 16))
                            .position(x: min(g.size.width - min(85, g.size.width / 2 - 8) - 8, max(min(85, g.size.width / 2 - 8) + 8, home.x)), y: wordsTop + 16)
                            .allowsHitTesting(false).transition(.opacity)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showsCrew ? "\((look ?? model.settings.crewLook).name), on the pier" : "The pier")
    }
}
