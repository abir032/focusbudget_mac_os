import SwiftUI
import AppKit
import FBCore

/// A character you can touch: click, stroke its hair, carry and drop. Only its body catches the mouse.
@MainActor
class TouchCrewView: CrewNSView {
    private var pressed: NSPoint?
    private var dragging = false
    private var path: [(t: Double, x: Double, y: Double)] = []

    func poked() {}
    func stroked(_ dx: CGFloat) {}
    /// Returns false when it cannot be picked up now.
    func lifted() -> Bool { false }
    /// `p` is on the screen.
    func carried(to p: NSPoint, dx: CGFloat) {}
    /// Speed in points a second, y pointing up.
    func dropped(_ speed: CGVector) {}

    var bodyRect: NSRect { let r = figureRect; return NSRect(x: r.midX - r.width * 0.17, y: r.minY + r.height * 0.02, width: r.width * 0.34, height: r.height * 0.94) }
    override func hitTest(_ p: NSPoint) -> NSView? { dragging || bodyRect.contains(convert(p, from: superview)) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), b = bodyRect
        if b.contains(p) { playAgain() }
        if b.contains(p), p.y < b.minY + b.height * 0.19 { stroked(e.deltaX) }
    }
    override func mouseDown(with e: NSEvent) { pressed = NSEvent.mouseLocation; dragging = false; path = [] }
    override func mouseDragged(with e: NSEvent) {
        guard let from = pressed else { return }
        let p = NSEvent.mouseLocation
        if !dragging, hypot(p.x - from.x, p.y - from.y) > 5 {
            guard lifted() else { pressed = nil; return }
            dragging = true
        }
        guard dragging else { return }
        path.append((e.timestamp, p.x, p.y)); if path.count > 12 { path.removeFirst() }
        carried(to: p, dx: e.deltaX)
    }
    override func mouseUp(with e: NSEvent) {
        defer { pressed = nil; dragging = false }
        guard dragging else { if pressed != nil { poked() }; return }
        // Held still before letting go: it just falls.
        let size = Double(figureRect.height), v = path.last.map { e.timestamp - $0.t < 0.08 } == true ? CrewPlay.throwSpeed(path, size: size) : (0, 0)
        dropped(CGVector(dx: v.0 * size, dy: v.1 * size))
    }
}

/// What it is saying inside a window.
@MainActor @Observable
final class StageWords { var line: String? }

/// The character on its pier inside a window. It stays inside its own little place, and there is water beside the pier.
@MainActor
final class StageCrewNSView: TouchCrewView {
    weak var model: AppModel?
    weak var words: StageWords?
    /// What it does when nobody plays with it.
    var wanted = CrewAct.gesture(.stand) { didSet { if reaction == nil, case .rest = mode { act = wanted } } }

    private static let all = NSHashTable<StageCrewNSView>.weakObjects()
    /// There is never more than one of it on screen, so the desktop one leaves while this is true.
    static var inFront: Bool { NSApp?.isActive == true && all.allObjects.contains { $0.window?.isKeyWindow == true && !$0.isHiddenOrHasHiddenAncestor } }

    private enum Mode { case rest, held, fall, hop(from: CGPoint, to: CGPoint, began: Double), water(since: Double) }
    private var mode = Mode.rest
    private var figure = 0.0, home = CGPoint.zero, pier: ClosedRange<Double> = 0...0
    /// Between its soles, from the top left of the view.
    private var at = CGPoint.zero
    private var pace = CGVector.zero, fellFrom = 0.0, sink = 0.0, heldSince = 0.0, saidCarry = false
    private var reaction: Task<Void, Never>?
    private let shade = CAShapeLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        shade.fillColor = CGColor(gray: 0, alpha: 0.28)
        layer?.addSublayer(shade)
        Self.all.add(self)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    func arrange(figure: Double, home: CGPoint, pier: ClosedRange<Double>) {
        guard figure != self.figure || home != self.home || pier != self.pier else { return }
        self.figure = figure; self.home = home; self.pier = pier
        mode = .rest; sink = 0; waterline = nil; airborne = false; held = false
        move(to: home)
    }

    private var floorShare: Double { CrewArt.floor / CrewArt.frame.height }
    /// The water's surface beside the pier, a little below its deck.
    private var water: Double { min(bounds.height - 4, home.y + figure * 0.12) }

    private func move(to p: CGPoint) {
        at = p
        place = CGRect(x: p.x - figure / 2, y: p.y + sink - figure * floorShare, width: figure, height: figure)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        var onPier = false
        if case .rest = mode { onPier = true }
        shade.isHidden = !onPier || still
        shade.path = CGPath(ellipseIn: CGRect(x: p.x - figure * 0.17, y: home.y - 5, width: figure * 0.34, height: 9), transform: nil)
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
        if let window { NotificationCenter.default.addObserver(self, selector: #selector(cameToFront), name: NSWindow.didBecomeKeyNotification, object: window) }
    }
    @objc private func cameToFront() { playAgain() }

    // MARK: Words and feelings

    private func say(_ m: CrewVoice.Moment?) { words?.line = m.map { CrewVoice.line($0, look.member) } }
    private func answer(_ list: [PlayAnswer]) {
        reaction?.cancel()
        reaction = Task { [weak self] in
            for a in list {
                guard let self, !Task.isCancelled else { return }
                self.act = .feeling(a.feeling); self.say(a.line)
                try? await Task.sleep(for: .seconds(a.seconds))
            }
            guard let self, !Task.isCancelled else { return }
            self.quiet()
        }
    }
    private func quiet() { reaction?.cancel(); reaction = nil; words?.line = nil; act = wanted }

    private var resting: Bool { if case .rest = mode { true } else { false } }

    override func poked() {
        guard resting, let model else { return }
        model.passMood()
        answer([model.mood.poked(at: CACurrentMediaTime())])
    }
    override func stroked(_ dx: CGFloat) {
        guard resting, let model else { return }
        model.passMood()
        let cross = model.mood.annoyance > 0.3
        if model.mood.stroke(dx: dx, at: CACurrentMediaTime()) { answer([PlayAnswer(.content, cross ? .forgiven : .pet, 2.6)]) }
    }
    override func lifted() -> Bool {
        if case .water = mode { return false }
        reaction?.cancel(); reaction = nil; words?.line = nil
        mode = .held; held = true; airborne = false; heldSince = CACurrentMediaTime(); saidCarry = false
        act = .gesture(.hang)
        return true
    }
    override func carried(to p: NSPoint, dx: CGFloat) {
        guard held, let window else { return }
        gripX = p.x
        let q = convert(window.convertPoint(fromScreen: p), from: nil)
        // The raised hand is at the cursor.
        let x = min(bounds.width - 20, max(20, q.x - figure * 0.1)), y = min(home.y, q.y + figure * (floorShare - 0.07))
        move(to: CGPoint(x: x, y: max(figure * 0.5, y)))
        if model?.mood.shake(dx: dx, at: CACurrentMediaTime()) == true { act = .feeling(.dizzy) }
        else if !saidCarry, CACurrentMediaTime() - heldSince > CrewPlay.carryLineAfter { saidCarry = true; say(.carry) }
        wake()
    }
    override func dropped(_ v: CGVector) {
        guard held else { return }
        held = false; words?.line = nil
        fellFrom = at.y; pace = CGVector(dx: v.dx, dy: -v.dy)
        guard mayMove else { mode = .rest; move(to: home); land(on: .home); return }
        mode = .fall; airborne = true; act = .feeling(.startled)
        move(to: at)
    }
    private func land(on place: DropPlace) {
        guard let model else { return }
        model.passMood()
        answer(CrewPlay.landed(on: place, fallen: (home.y - fellFrom) / max(1, figure), mood: &model.mood))
    }

    // MARK: Moving

    override func advance(_ dt: Double) -> Bool {
        switch mode {
        case .rest: return false
        case .held: return true
        case .fall:
            pace.dy += CrewPlay.gravity * figure * dt
            var p = CGPoint(x: at.x + pace.dx * dt, y: at.y + pace.dy * dt)
            if p.x < 20 || p.x > bounds.width - 20 { p.x = min(bounds.width - 20, max(20, p.x)); pace.dx *= -0.4 }
            if pier.contains(p.x), at.y <= home.y + 1, p.y >= home.y {
                mode = .rest; airborne = false
                move(to: CGPoint(x: p.x, y: home.y)); squashOnce(); land(on: .home)
            } else if p.y > water {
                mode = .water(since: CACurrentMediaTime()); airborne = false; waterline = water
                move(to: CGPoint(x: p.x, y: water))
                stage?.scene?.splash(at: CGPoint(x: p.x, y: water))
            } else { move(to: p) }
        case .water(let since):
            let t = CACurrentMediaTime() - since
            sink += (figure * 0.48 - sink) * min(1, dt * 7)
            move(to: at)
            if t > 0.7, act != .feeling(.notAmused) { act = .feeling(.notAmused); say(.water) }
            if t > 2.3 {
                words?.line = nil
                let edge = at.x < home.x ? pier.lowerBound + figure * 0.2 : pier.upperBound - figure * 0.2
                mode = .hop(from: at, to: CGPoint(x: pier.contains(edge) ? edge : home.x, y: home.y), began: CACurrentMediaTime()); airborne = true
            }
        case .hop(let from, let to, let began):
            let q = min(1, (CACurrentMediaTime() - began) / CrewPlay.hopSeconds)
            sink = max(0, sink - dt * figure * 2.2)
            if sink == 0 { waterline = nil }
            let up = CrewPlay.hopHeight(q, rise: (from.y - to.y) / figure) * figure
            if q >= 1 {
                sink = 0; waterline = nil; airborne = false
                let wet = model.map { CrewPlay.landed(on: .water, fallen: 0, mood: &$0.mood) } ?? []
                mode = .rest; move(to: to); squashOnce()
                answer(wet.map { PlayAnswer($0.feeling, nil, $0.seconds) })
            } else { move(to: CGPoint(x: from.x + (to.x - from.x) * q, y: from.y + (to.y - from.y) * q - up)) }
        }
        return true
    }

    // MARK: Keyboard

    override var acceptsFirstResponder: Bool { !still }
    override var canBecomeKeyView: Bool { super.canBecomeKeyView && NSApp.isFullKeyboardAccessEnabled }
    /// Windows hand the focus to their first control when they open. The ring only shows for people who use the keyboard to get here.
    override func becomeFirstResponder() -> Bool {
        let e = NSApp.currentEvent
        focusRingType = e?.type == .keyDown && e?.keyCode == 48 ? .default : .none
        return super.becomeFirstResponder()
    }
    override var focusRingMaskBounds: NSRect { bodyRect }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bodyRect, xRadius: 10, yRadius: 10).fill() }
    override func keyDown(with e: NSEvent) {
        if [36, 49, 76, 123, 124].contains(e.keyCode) { focusRingType = .default }
        switch e.keyCode {
        case 36, 49, 76: poked()
        case 123, 124: step(e.keyCode == 124 ? 1 : -1)
        default: super.keyDown(with: e)
        }
    }
    /// One step along the pier.
    private func step(_ way: Double) {
        guard resting else { return }
        let to = CGPoint(x: min(pier.upperBound - 10, max(pier.lowerBound + 10, at.x + way * figure * 0.35)), y: home.y)
        guard abs(to.x - at.x) > 1 else { return }
        if mayMove { move(to: to); squashOnce() } else { move(to: to); wake() }
    }
}

struct StageCrew: NSViewRepresentable {
    @Environment(AppModel.self) private var model
    @Environment(\.live) private var live
    var act: CrewAct
    var look: CrewLook?
    var link: StageLink
    var words: StageWords
    var always = false
    var plays: Int?
    var figure: CGFloat
    var home: CGPoint
    var pier: ClosedRange<Double>

    func makeNSView(context: Context) -> StageCrewNSView { StageCrewNSView(frame: .zero) }
    func updateNSView(_ v: StageCrewNSView, context: Context) {
        v.inWindow = !always; v.plays = plays
        v.model = model; v.words = words
        v.stage = link; link.crew = v
        v.strap = NSColor(live.mark)
        v.worn = look == nil ? model.wornItems : []
        v.speed = model.settings.temperament.speed
        v.level = max(0, 1 - model.budget.fraction)
        v.look = look ?? model.settings.crewLook
        v.wanted = model.jobAct ?? act
        v.arrange(figure: figure, home: home, pier: pier)
    }
    static func dismantleNSView(_ v: StageCrewNSView, coordinator: ()) { v.stop() }
}

extension AppModel {
    /// Being cross fades with time, wherever it is.
    func passMood() { let t = CACurrentMediaTime(); mood.pass(max(0, t - moodAt)); moodAt = t }

    /// A job of the app's own. It only shows on the character when it takes longer than 0.8 seconds (FE5).
    func runJob(_ work: @escaping @Sendable () throws -> Void) async throws {
        let slow = Task {
            try await Task.sleep(for: .seconds(0.8)); job = .working
            try await Task.sleep(for: .seconds(1.7)); job = .waiting
        }
        let result = await Task.detached { Result { try work() } }.value
        slow.cancel()
        if job != nil {
            let ok = (try? result.get()) != nil
            Task {
                job = ok ? .done : .failed
                try? await Task.sleep(for: .seconds(ok ? 2.6 : 1))
                if !ok { job = .sorry; try? await Task.sleep(for: .seconds(3.4)) }
                job = nil
            }
        }
        try result.get()
    }
    var jobAct: CrewAct? {
        switch job {
        case nil: nil
        case .working: .feeling(.focused)
        case .waiting: .feeling(.impatient)
        case .done: .feeling(.proud)
        case .failed: .feeling(.wince)
        case .sorry: .feeling(.sorry)
        }
    }
    var jobLine: String? {
        let who = settings.crewLook.member
        return switch job { case .waiting: CrewVoice.line(.wait, who); case .done: CrewVoice.line(.exported, who); case .sorry: CrewVoice.line(.sorry, who); default: nil }
    }
}
enum JobStage { case working, waiting, done, failed, sorry }
