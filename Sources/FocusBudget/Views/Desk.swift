import SwiftUI
import AppKit
import FBCore

// The character on the desktop, its paper tag, the plain reminder card and the guided break.
// No purchase or trial text ever appears here (P1). Panels never take keyboard focus.

// MARK: - Where it can stand

/// Window frames only: bounds and owner. Titles and contents are never read.
@MainActor
enum DeskSurfaces {
    struct Surface { var id: CGWindowID; var pid: pid_t; var frame: NSRect }

    static func windows() -> [Surface] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let top = NSScreen.screens.first?.frame.height else { return [] }
        return list.compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == 0, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
                  let id = w[kCGWindowNumber as String] as? CGWindowID, let pid = w[kCGWindowOwnerPID as String] as? pid_t,
                  let b = (w[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }),
                  b.width > 220, b.height > 120 else { return nil }
            return Surface(id: id, pid: pid, frame: NSRect(x: b.minX, y: top - b.maxY, width: b.width, height: b.height))
        }
    }
    static var front: Surface? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        return windows().first { $0.pid == pid }
    }
    static var fullScreenAppInFront: Bool {
        guard let f = front?.frame else { return false }
        return NSScreen.screens.contains { $0.frame.width == f.width && $0.frame.height == f.height }
    }
}

extension NSScreen {
    /// The same after a restart, unlike the display number.
    var name: String? {
        guard let id = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID, let u = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, u) as String
    }
}

// MARK: - Tag and card

struct PaperTag: View {
    var message: CrewMessage?
    var line: String?
    var pointsLeft: Bool
    /// Things to do when it has nothing to say itself.
    var choices: [(title: String, act: () -> Void)] = []
    /// Of two choices the first is the main one.
    private var asks: Bool { choices.count > 1 }
    /// Said in advance, or the window is measured for a single line.
    private var wraps: Bool { (message?.lines ?? [line ?? ""]).contains { ($0 as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium)]).width > 241 } }
    var answer: (CrewAnswer) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(message?.lines ?? [line ?? ""], id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
            if let m = message, !m.buttons.isEmpty {
                HStack(spacing: 13) {
                    ForEach(Array(m.buttons.enumerated()), id: \.offset) { i, b in
                        if i == 0 { Button(b.title) { answer(b.answer) }.buttonStyle(.ink(height: 26)) }
                        else { Button(b.title) { answer(b.answer) }.buttonStyle(.plain).frame(height: 26).contentShape(Rectangle()) }
                    }
                }
                .font(.system(size: 12, weight: .medium)).fixedSize().padding(.top, 9)
            }
            if !choices.isEmpty {
                HStack(spacing: 13) {
                    ForEach(choices.indices, id: \.self) { i in
                        if asks, i == 0 { Button(choices[i].title) { choices[i].act() }.buttonStyle(.ink(height: 26)) }
                        else { Button(choices[i].title) { choices[i].act() }.buttonStyle(.plain).underline(!asks).frame(height: 24).contentShape(Rectangle()) }
                    }
                }
                .font(.system(size: 12, weight: .medium)).fixedSize().padding(.top, asks ? 9 : 5)
            }
        }
        .font(.system(size: 13, weight: .medium)).foregroundStyle(FB.Ink.ink)
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(minWidth: message == nil ? 0 : 150, idealWidth: wraps ? 270 : nil, maxWidth: 270, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: FB.Radius.tag, style: .continuous).fill(FB.Ink.paperRaised))
        .overlay(alignment: pointsLeft ? .topLeading : .topTrailing) {
            Path { p in p.move(to: CGPoint(x: 8, y: 0)); p.addLine(to: CGPoint(x: 0, y: 8)); p.addLine(to: CGPoint(x: 8, y: 16)); p.closeSubpath() }
                .fill(FB.Ink.paperRaised).frame(width: 8, height: 16).scaleEffect(x: pointsLeft ? 1 : -1).offset(x: pointsLeft ? -7.5 : 7.5, y: 12)
        }
        .padding(.horizontal, 8).padding(6)
        .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
        .fixedSize()
    }
}

/// The same message with the character off.
struct PlainCard: View {
    let message: CrewMessage
    var answer: (CrewAnswer) -> Void
    var close: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text(message.text).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).frame(width: 24, height: 24).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss")
            }
            HStack(spacing: 8) {
                ForEach(Array(message.buttons.enumerated()), id: \.offset) { i, b in
                    if i == 0 { Button(b.title) { answer(b.answer) }.buttonStyle(.ink(height: 30)) }
                    else { Button(b.title) { answer(b.answer) }.buttonStyle(.plain).padding(.horizontal, 13).frame(height: 30).background(Capsule().fill(FB.Ink.press)) }
                }
            }
        }
        .font(.system(size: 13)).foregroundStyle(FB.Ink.ink)
        .padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 14)
        .frame(width: 340, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}

// MARK: - Guided break

struct BreakView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let s = model.breakSession {
            let step = s.steps[s.index], left = Int(s.left.rounded(.up)), long = s.total > 180
            VStack(spacing: 0) {
                HStack {
                    Text(title(s.activity)).font(.system(size: 15, weight: .semibold))
                    Spacer()
                    if s.steps.count > 1 { Text("\(s.index + 1) of \(s.steps.count)") }
                }
                .padding(24)
                Spacer()
                VStack(alignment: .leading, spacing: 14) {
                    Hero(number: "\(long ? Int((s.left / 60).rounded(.up)) : left)", title: long ? "minutes left" : "seconds left", detail: step.words, size: 72)
                    Tape(value: long ? s.elapsed / 60 : s.elapsed, scale: long ? TapeScale(minutes: s.total / 60) : TapeScale(max: s.total, minor: 10, major: 30), label: "\(left) seconds left")
                    HStack(spacing: 10) {
                        Button(s.paused ? "Carry on" : "Pause") { model.breakSession?.paused.toggle() }.buttonStyle(.raised(height: 38, wide: true))
                        Button("Back to work") { model.endBreak() }.buttonStyle(.raised(height: 38, wide: true)).keyboardShortcut(.cancelAction)
                    }
                }
                .padding(20).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FB.Ink.paper)).padding(8)
            }
            .background {
                CrewStage(act: .gesture(s.paused ? .stand : step.gesture), figure: 288, x: 0.5, pierWidth: 260, pierHeight: 72, pierShows: 270, radius: 0, focus: CGPoint(x: 0.6, y: 0.5), showsCrew: model.settings.crewOn, always: true)
            }
            .frame(width: 400, height: 600).font(.system(size: 13)).foregroundStyle(FB.Ink.ink)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }
    private func title(_ a: CrewActivity) -> String {
        let l = model.settings.crewLook, with = model.settings.crewOn ? " with \(l.name)" : ""
        return switch a { case .stretch: "Stretch" + with; case .water: "Water" + with; case .walk: (l.wheelchair ? "Air" : "Walk") + with; case .task: "" }
    }
}

// MARK: - Controller

@MainActor
final class CrewController: NSObject, CrewPresenter {
    private unowned let model: AppModel
    private var figure: NSPanel?
    private var crew: CrewNSView?
    private var tag: NSPanel?
    private var tagFrom = NSPoint.zero
    private var card: NSPanel?
    private var cardMessage: CrewMessage?
    private var breakPanel: NSPanel?
    private var breakTimer: Timer?
    private var blockPanel: NSPanel?
    private var errand: Task<Void, Never>?
    private var chat: Task<Void, Never>?
    /// The window it stands on, and where on it. Nil means the bottom of the screen.
    private var perchedOn: (id: CGWindowID, dx: CGFloat)?
    private var carrying = false
    /// It was picked up with a reminder already told.
    private var toldBefore = false
    private var carriedSince = 0.0, saidCarry = false
    /// While it is carried or in the air its window is larger, so that it can swing.
    private var roomy = false
    private var showing: CrewMessage?
    /// It only came by, and leaves when nobody plays with it any more.
    private var visiting = false
    private var roam = RoamEngine()
    private var dice = SystemRandomNumberGenerator()
    /// On its way by itself or because it was asked.
    private var trip: UUID?
    /// A small gesture plays until then.
    private var idleUntil = Date.distantPast
    /// It took its laptop out. Gone as soon as it goes somewhere.
    private var lap = false
    private var walkedFrom: CGFloat = 0
    private var commands: KeyPanel?
    /// On screen, and not just fading away.
    private var present: Bool { figure.map { $0.isVisible && !leaving.contains(ObjectIdentifier($0)) } ?? false }
    private var leaving: Set<ObjectIdentifier> = []
    private var clicksElsewhere: Any?
    private var label: NSPanel?, labelOnLeft = false
    /// Leaning in from the left (-1) or right (1) side of the screen.
    private var tucked = 0 { didSet { crew?.tuck = tucked } }

    /// Demo runs keep off the desktop, except for `--only=play`.
    static var testing = false
    init(model: AppModel) { self.model = model }

    private var size: CGFloat { CGFloat(model.settings.crewSize) }
    /// Saving power stops every movement too, but it stays and still takes commands.
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || Power.saving }
    /// A hat stands taller than the figure's frame.
    private var headroom: CGFloat { (size * 0.09).rounded(.up) }
    private var stays: Bool { model.settings.crewRange.staysOnScreen }
    /// Soles above the panel's bottom edge.
    private var sole: CGFloat { size * (1 - CrewArt.floor / CrewArt.frame.height) }

    // MARK: Panels

    private func panel(_ view: NSView, size: NSSize, level: NSWindow.Level = .statusBar) -> NSPanel {
        view.frame = NSRect(origin: .zero, size: size)
        let p = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = view
        p.isFloatingPanel = true; p.level = level; p.hidesOnDeactivate = false
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.becomesKeyOnlyIfNeeded = true; p.isReleasedWhenClosed = false
        p.collectionBehavior = spaces
        return p
    }
    /// It joins full-screen spaces only when that was asked for.
    private var spaces: NSWindow.CollectionBehavior { model.settings.crewOverFullScreen && stays ? [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle] : [.canJoinAllSpaces, .ignoresCycle] }
    private func host<V: View>(_ v: V, level: NSWindow.Level = .statusBar) -> NSPanel {
        let h = NSHostingView(rootView: v.environment(model).themed(model))
        return panel(h, size: h.fittingSize, level: level)
    }
    private func fade(_ p: NSPanel, in show: Bool) {
        // Brought back while it was still fading: the end of that fade must not hide it.
        let id = ObjectIdentifier(p)
        if show { leaving.remove(id); p.alphaValue = 0; p.orderFrontRegardless() } else { leaving.insert(id) }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; p.animator().alphaValue = show ? 1 : 0 }, completionHandler: { [weak self] in MainActor.assumeIsolated { if !show, self?.leaving.remove(id) != nil { p.orderOut(nil) } } })
    }

    private func dress() {
        guard let c = crew else { return }
        c.look = model.settings.crewLook
        if let f = figure, f.collectionBehavior != spaces { f.collectionBehavior = spaces }
        c.level = max(0, 1 - model.budget.fraction)
        c.worn = model.wornItems
        c.speed = model.settings.temperament.speed
        c.strap = NSColor(LiveColour(model.settings.liveColour).mark)
        if let f = figure, !c.gliding, !roomy, abs(f.frame.width - size) > 1 {
            // It grows and shrinks from where it stands or sits.
            let smaller = f.frame.width - size, below = (sole + (c.seated ? seat : 0)) / size
            together {
                c.headroom = headroom
                f.setFrame(NSRect(x: f.frame.minX + smaller / 2, y: f.frame.minY + smaller * below, width: size, height: size + headroom), display: true)
                // Frames are rounded to whole pixels. Without this it would sink a little with every step of the slider.
                if perchedOn == nil, tucked == 0, onSurface { put(origin(x: at.x + size / 2, y: surface(under: at, DeskSurfaces.windows()).y)) }
            }
        }
    }

    private func bringFigure(at p: NSPoint) {
        if figure == nil {
            let v = DeskCrewView(frame: .zero)
            v.owner = self
            crew = v
            v.headroom = headroom
            figure = panel(v, size: NSSize(width: size, height: size + headroom))
            figure?.setAccessibilityLabel("\(model.settings.crewLook.name), Focus Budget")
        }
        dress()
        guard let f = figure else { return }
        makeRoom(false); tucked = 0; crew?.seated = false; crew?.held = false; crew?.airborne = false
        f.setFrameOrigin(p)
        if !present || f.alphaValue < 1 { fade(f, in: true) }
        crew?.wake()
    }
    private func sendAway() {
        perchedOn = nil; visiting = false; tucked = 0; hideLabel()
        guard let f = figure, present else { return }
        fade(f, in: false)
    }

    // MARK: Places

    private var screen: NSScreen { figure.flatMap { $0.isVisible ? $0.screen : nil } ?? NSScreen.main ?? NSScreen.screens[0] }

    /// Panel origin for standing at `x` (its centre) on a surface whose top is `y`.
    private func origin(x: CGFloat, y: CGFloat) -> NSPoint { NSPoint(x: x - size / 2, y: y - sole) }

    /// The spot for an errand: the top edge of the window in front if there is room above it, or the bottom of the screen.
    private func spot() -> (point: NSPoint, on: (id: CGWindowID, dx: CGFloat)?) {
        let s = NSScreen.main ?? NSScreen.screens[0], v = s.visibleFrame
        if let w = DeskSurfaces.front, w.frame.maxY + size < v.maxY, w.frame.maxY > v.minY + 40 {
            let x = min(w.frame.maxX - size, max(w.frame.minX + size, w.frame.minX + w.frame.width * 0.68))
            return (origin(x: x, y: w.frame.maxY), (w.id, x - w.frame.minX))
        }
        return (origin(x: v.maxX - v.width * 0.2, y: v.minY), nil)
    }

    /// The highest surface under a point that nothing covers.
    private func surface(under p: NSPoint, _ list: [DeskSurfaces.Surface]) -> (y: CGFloat, on: (id: CGWindowID, dx: CGFloat)?) {
        let feet = p.y + sole + 2, x = p.x + size / 2
        var best: (CGFloat, (CGWindowID, CGFloat)?) = (screen.visibleFrame.minY, nil)
        for (i, w) in list.enumerated() where x > w.frame.minX && x < w.frame.maxX && w.frame.maxY <= feet && w.frame.maxY > best.0 {
            if !list[..<i].contains(where: { $0.frame.contains(NSPoint(x: x, y: w.frame.maxY + 1)) }) { best = (w.frame.maxY, (w.id, x - w.frame.minX)) }
        }
        return best
    }

    /// The figure's own square, wherever its window is.
    private var at: NSPoint {
        guard let f = figure?.frame else { return .zero }
        return roomy ? NSPoint(x: f.minX + size * 0.6, y: f.minY + size * 0.42) : NSPoint(x: f.minX + (crew?.glideX ?? 0), y: f.minY)
    }
    private func put(_ o: NSPoint) { figure?.setFrameOrigin(roomy ? NSPoint(x: o.x - size * 0.6, y: o.y - size * 0.42) : o) }
    private func makeRoom(_ on: Bool) {
        guard on != roomy, let f = figure, let c = crew else { return }
        let o = at
        together {
            roomy = on
            if on {
                f.setFrame(NSRect(x: o.x - size * 0.6, y: o.y - size * 0.42, width: size * 2.2, height: size * 1.55), display: false)
                c.place = CGRect(x: size * 0.6, y: size * 0.13, width: size, height: size)
            } else {
                f.setFrame(NSRect(x: o.x, y: o.y, width: size, height: size + headroom), display: false)
                c.place = nil; c.hangStraight()
            }
        }
    }

    // MARK: Sitting on an edge

    private var seat: CGFloat { size * 38 / CrewArt.frame.height }
    /// On a window's edge it sits when it has nothing else to do.
    private func sitOrStand() {
        guard let c = crew, !roomy, !carrying else { return }
        let sits: Bool = switch c.act { case .gesture(let g): g == .stand || g.keepsLaptop; case .feeling(let f): f != .proud && f != .startled && f != .wince }
        c.laptop = showing == nil && resting == .gesture(.work)
        setSeated(perchedOn != nil && showing == nil && sits)
    }
    private func setSeated(_ on: Bool) {
        guard let c = crew, let f = figure, c.seated != on else { return }
        together { c.seated = on; f.setFrameOrigin(NSPoint(x: f.frame.minX, y: f.frame.minY + (on ? -seat : seat))) }
    }

    // MARK: Moving

    /// Walks along one surface, for eight seconds at most.
    private func walk(to x: CGFloat) async {
        guard let f = figure, let c = crew, !reduceMotion else {
            if let f = figure {
                if let on = perchedOn { perchedOn = (on.id, on.dx + x - f.frame.minX) }
                f.setFrameOrigin(NSPoint(x: x, y: f.frame.minY))
            }
            return
        }
        settle(); setSeated(false)
        walkedFrom = f.frame.minX
        let from = f.frame.minX, distance = abs(x - from)
        guard distance > 4 else { return }
        let seconds = min(8, Double(distance / (size * 0.95))), ends = CACurrentMediaTime() + seconds, left = min(x, from)
        c.facingRight = x > from
        c.act = .gesture(.walk)
        together {
            f.setFrame(NSRect(x: left, y: f.frame.minY, width: distance + f.frame.width, height: f.frame.height), display: false)
            c.startGlide(from: from - left, to: x - left, seconds: seconds)
        }
        while !Task.isCancelled, !carrying, c.gliding, CACurrentMediaTime() < ends {
            try? await Task.sleep(for: .seconds(min(0.1, max(0.005, ends - CACurrentMediaTime()))))
        }
        settle()
        c.facingRight = false
        if c.act == .gesture(.walk) { c.act = .gesture(.stand) }
    }
    /// Ends a walk where the figure is now: the window goes back to the figure's own size.
    private func settle() {
        guard let f = figure, let c = crew, c.gliding else { return }
        let x = f.frame.minX + c.glideX
        // Its place on the window goes along, also when the walk is cut short.
        if let on = perchedOn { perchedOn = (on.id, on.dx + x - walkedFrom) }
        together {
            f.setFrame(NSRect(x: x, y: f.frame.minY, width: size, height: size + headroom), display: false)
            c.endGlide()
        }
    }
    /// The window and the figure inside it must change in the same frame.
    private func together(_ change: () -> Void) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    /// Falls to the nearest surface below, with the speed it was let go at. Returns how far, in figure heights.
    @discardableResult
    private func fall(_ thrown: CGVector = .zero) async -> Double {
        guard figure != nil, let c = crew else { return 0 }
        lap = false; setSeated(false)
        let list = DeskSurfaces.windows()
        var o = at, vx = thrown.dx, vy = thrown.dy
        // Let go just below an edge: it meant the edge.
        let near = surface(under: NSPoint(x: o.x, y: o.y + 30), list)
        if near.on != nil, near.y - sole > o.y { o.y = near.y - sole }
        let top = o.y
        var land = surface(under: o, list)
        if !reduceMotion {
            makeRoom(true)
            c.act = .feeling(.startled); c.airborne = true
            var last = CACurrentMediaTime()
            while !carrying, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let t = CACurrentMediaTime(), dt = min(0.04, t - last); last = t
                vy -= CrewPlay.gravity * size * dt
                let edge = screen.visibleFrame
                var next = NSPoint(x: o.x + vx * dt, y: o.y + vy * dt)
                if next.x + size / 2 < edge.minX + size * 0.2 || next.x + size / 2 > edge.maxX - size * 0.2 {
                    next.x = min(edge.maxX - size * 0.7, max(edge.minX - size * 0.3, next.x)); vx *= -0.4
                }
                land = surface(under: NSPoint(x: next.x, y: max(o.y, next.y)), list)
                o = next
                if vy < 0, o.y <= land.y - sole { break }
                put(o)
            }
        }
        guard !carrying, !Task.isCancelled else { return 0 }
        c.airborne = false
        put(NSPoint(x: o.x, y: land.y - sole))
        makeRoom(false)
        perchedOn = land.on
        c.squashOnce()
        return (top - (land.y - sole)) / size
    }

    /// An arc to a place on a surface. `y` is the surface.
    private func hop(toX x: CGFloat, y: CGFloat, on: (id: CGWindowID, dx: CGFloat)?, seconds: Double = CrewPlay.hopSeconds) async {
        guard let c = crew else { return }
        setSeated(false)
        let from = at, to = origin(x: x, y: y), began = CACurrentMediaTime()
        if !reduceMotion {
            makeRoom(true); c.airborne = true
            while !carrying, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let q = min(1, (CACurrentMediaTime() - began) / seconds)
                if q >= 1 { break }
                put(NSPoint(x: from.x + (to.x - from.x) * q, y: from.y + (to.y - from.y) * q + CrewPlay.hopHeight(q, rise: (to.y - from.y) / size) * size))
            }
        }
        guard !carrying, !Task.isCancelled else { return }
        c.airborne = false
        put(to); makeRoom(false)
        perchedOn = on
        c.squashOnce()
    }

    /// Edge and percentage of where it is now.
    private func perch() -> CrewPerch? {
        let x = at.x + size / 2
        if tucked != 0 { return CrewPerch(onWindow: false, share: tucked < 0 ? 0 : 1, display: screen.name, tuck: tucked) }
        if let on = perchedOn { return DeskSurfaces.windows().first { $0.id == on.id }.map { CrewPerch(onWindow: true, share: on.dx / $0.frame.width, display: screen.name) } }
        let v = screen.visibleFrame
        return CrewPerch(onWindow: false, share: (x - v.minX) / v.width, display: screen.name)
    }

    // MARK: Messages

    func say(_ m: CrewMessage) {
        // Someone is typing to it: the reminder must not close the field.
        if commands != nil { showCard(m); model.crewFinished(m, .cancelled); return }
        chat?.cancel(); hideTag(); closeCommands(); errand?.cancel()
        carrying = false; crew?.held = false; crew?.airborne = false; crew?.laptop = false; makeRoom(false)
        lap = false; setSeated(false)
        showing = m; visiting = false; toldBefore = false
        errand = Task { [weak self] in await self?.run(m) }
    }

    private func run(_ m: CrewMessage) async {
        if stays {
            if !present { takePlace() } else if !onSurface { await fall() }
            guard !Task.isCancelled, !carrying else { return }
            announce(m.text)
            await tell(m)
            return
        }
        let s = spot(), v = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        if present, abs(figure!.frame.minY - s.point.y) < 2 { await walk(to: s.point.x) }
        else {
            // It comes in along the edge from the nearer side, never from further than an eight-second walk.
            let right = s.point.x > v.midX, start = reduceMotion ? s.point.x : s.point.x + (right ? 1 : -1) * min(size * 2.5, right ? v.maxX - s.point.x : s.point.x - v.minX)
            bringFigure(at: NSPoint(x: start, y: s.point.y))
            await walk(to: s.point.x)
        }
        guard !Task.isCancelled else { return }
        perchedOn = s.on
        announce(m.text)
        await tell(m)
    }

    /// Says it where the character stands now, and waits for an answer.
    private func tell(_ m: CrewMessage) async {
        crew?.act = .gesture(m.kind.gesture)
        showTag(message: m, line: nil)
        model.answerKey.action = { [weak self] in if let a = m.buttons.first?.answer { self?.model.answer(m, a) } }
        if !m.buttons.isEmpty { model.answerKey.register(letter: "\r") }
        guard let seconds = m.kind.secondsOnScreen else { return }
        try? await Task.sleep(for: .seconds(seconds))
        guard !Task.isCancelled else { return }
        showing = nil
        model.crewFinished(m, .ignored)
        await leave()
    }

    /// After a click on its way in, or after it was carried: the reminder still arrives, in the same words.
    private func tellHere(_ m: CrewMessage, thrown: CGVector = .zero) {
        errand?.cancel()
        let first = tag == nil && !toldBefore
        settle(); hideTag()
        errand = Task { [weak self] in
            await self?.fall(thrown)
            guard let self, !Task.isCancelled, !self.carrying, self.showing?.id == m.id else { return }
            if first { self.announce(m.text) }
            await self.tell(m)
        }
    }

    private func leave() async {
        model.answerKey.unregister()
        hideTag()
        crew?.act = .gesture(.stand)
        if stays { refresh(); return }
        visiting = true
        if let f = figure, !reduceMotion {
            let v = screen.visibleFrame, right = f.frame.midX > v.midX
            await walk(to: f.frame.minX + (right ? 1 : -1) * size * 1.2)
        }
        guard !Task.isCancelled else { return }
        sendAway()
    }

    func hideAll() {
        if let c = card { card = nil; cardMessage = nil; fade(c, in: false) }
        guard let m = showing else { return }
        showing = nil
        errand?.cancel()
        model.crewFinished(m, .cancelled)   // does nothing when it was already answered
        // Still in someone's hand: it leaves after it is put down.
        if carrying { model.answerKey.unregister(); hideTag(); visiting = !stays; return }
        errand = Task { [weak self] in await self?.leave() }
    }

    func showCard(_ m: CrewMessage) {
        if let c = card { c.orderOut(nil) }
        let p = host(PlainCard(message: m, answer: { [weak self] in self?.model.answer(m, $0) }, close: { [weak self] in self?.model.dismiss(m) }))
        let v = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        p.setFrameOrigin(NSPoint(x: v.maxX - p.frame.width - 12, y: v.maxY - p.frame.height - 8))
        card = p; cardMessage = m
        fade(p, in: true)
        announce(m.text)
        if let s = m.kind.secondsOnScreen {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(s))
                guard let self, self.cardMessage?.id == m.id, let c = self.card else { return }
                self.card = nil; self.cardMessage = nil; self.fade(c, in: false)
            }
        }
    }

    private func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    private func showTag(message: CrewMessage?, line: String?, choices: [(title: String, act: () -> Void)] = []) {
        hideTag()
        settle()
        let r = body, v = screen.visibleFrame, leftSide = r.maxX + 280 > v.maxX, into = size * (tucked != 0 ? 0 : 0.18)
        let p = host(PaperTag(message: message, line: line, pointsLeft: !leftSide, choices: choices) { [weak self] a in if let m = message { self?.model.answer(m, a) } })
        let y = min(v.maxY - p.frame.height, r.maxY - size * 0.02 - p.frame.height + 6)
        p.setFrameOrigin(NSPoint(x: leftSide ? r.minX + into - p.frame.width : r.maxX - into, y: y))
        tag = p
        tagFrom = NSPoint(x: p.frame.minX - r.minX, y: p.frame.minY - r.minY)
        fade(p, in: true)
        placeLabel()
    }
    /// Its words go along while it is carried.
    private func followTag() { if let t = tag { t.setFrameOrigin(NSPoint(x: at.x + tagFrom.x, y: at.y + tagFrom.y)) } }
    private func hideTag() { if let t = tag { tag = nil; fade(t, in: false) } }

    // MARK: Staying on the desktop

    /// Its soles are on an edge, not in the air.
    private var onSurface: Bool { abs(at.y - (surface(under: at, DeskSurfaces.windows()).y - sole)) < 3 }

    /// Back to where it was put last: a display, an edge and a percentage.
    private func takePlace() {
        let saved = model.store.value(CrewPerch.self, for: "crewPerch", table: "meta") ?? CrewPerch(onWindow: false, share: 0.86)
        let screen = NSScreen.screens.first { $0.name == saved.display } ?? NSScreen.screens[0], v = screen.visibleFrame
        if let side = saved.tuck, side != 0 { bringFigure(at: tuckedAt(side, screen)); perchedOn = nil; tucked = side }
        else if saved.onWindow, let w = DeskSurfaces.front, w.frame.maxY + size < v.maxY, v.intersects(w.frame) {
            bringFigure(at: origin(x: w.frame.minX + w.frame.width * saved.share, y: w.frame.maxY)); perchedOn = (w.id, w.frame.width * saved.share)
        } else { bringFigure(at: origin(x: v.minX + v.width * (saved.onWindow ? 0.86 : saved.share), y: v.minY)); perchedOn = nil }
        lap = false; roam.plan(roamFacts, using: &dice)
    }
    /// Goes along with its window. False when that window is gone.
    private func keepToWindow() -> Bool {
        guard let on = perchedOn, let f = figure else { return true }
        guard let w = DeskSurfaces.windows().first(where: { $0.id == on.id }), on.dx < w.frame.width, w.frame.maxY + size < screen.frame.maxY else { return false }
        let o = origin(x: w.frame.minX + on.dx, y: w.frame.maxY)
        f.setFrameOrigin(NSPoint(x: o.x, y: o.y - (crew?.seated == true ? seat : 0)))
        return true
    }
    /// It must not be seen now, for example because a presentation started. What it was saying goes on as a card.
    private func vanish(_ why: PresenceFacts) {
        let m = showing
        showing = nil
        errand?.cancel(); chat?.cancel(); hideTag(); closeCommands(); model.answerKey.unregister(); sendAway()
        guard let m else { return }
        model.crewFinished(m, .cancelled)
        if m.kind.needsAnswer, !why.presenting { showCard(m) }
    }

    /// Called every second. Keeps to its window, and leaves when it must not be seen.
    func refresh() {
        model.passMood()
        defer { placeLabel() }
        guard !carrying else { return }
        let s = model.settings, facts = model.presenceFacts, seen = PresencePolicy.mayBeSeen(facts) || Self.testing && s.crewOn && s.crewRange != .off
        if showing != nil {
            if !seen { vanish(facts) } else if stays, tag != nil, !roomy, keepToWindow() { followTag() }
            return
        }
        guard seen, stays, s.onboardingDone, !model.demo || Self.testing else {
            if visiting, seen { return }
            if present { vanish(facts) }
            return
        }
        visiting = false
        if !present || figure?.screen == nil { takePlace() }
        dress()
        guard tag == nil, commands == nil, !roomy, trip == nil, errand == nil || errand?.isCancelled == true || crew?.act != .gesture(.walk), let f = figure else { return }
        settle()
        if tucked != 0 { f.setFrameOrigin(tuckedAt(tucked, screen)) }
        // Its window closed, or the Dock or the display changed: it lands on whatever is below.
        if !keepToWindow() || perchedOn == nil && !onSurface { perchedOn = nil; errand = Task { [weak self] in await self?.fall() }; return }
        guard Date() >= idleUntil else { return }
        crew?.act = resting
        sitOrStand()
        if let line = model.jobLine { showTag(message: nil, line: line); Task { [weak self] in try? await Task.sleep(for: .seconds(2.4)); self?.hideTag() } }
        guard tag == nil, tucked == 0, model.jobAct == nil, crew?.act != .gesture(.sleep), let step = roam.next(roamFacts, using: &dice) else { return }
        switch step {
        case .gesture(let i): play(i)
        case .move: setOff(.elsewhere, asked: false)
        case .settleToWork: setOff(.work, asked: false)
        }
    }

    // MARK: Moving around by itself (spec 0.13)

    private var roamFacts: RoamFacts { model.roamFacts(seated: crew?.seated == true, laptop: crew?.laptop == true, still: reduceMotion) }
    /// Now and then a line that nobody asked for. Nil most of the time.
    private func chatter(_ m: CrewVoice.Moment) -> String? {
        guard Bool.random(), roam.maySpeak(roamFacts) else { return nil }
        return CrewVoice.line(m, model.settings.crewLook.member)
    }

    /// One small gesture where it is.
    func play(_ i: CrewIdle) {
        guard present, showing == nil, !carrying, !roomy, trip == nil, commands == nil else { return }
        chat?.cancel()
        let seconds = i.seconds / model.settings.temperament.speed, line = chatter(i.moment)
        idleUntil = Date().addingTimeInterval(seconds)
        crew?.act = .gesture(i.gesture); sitOrStand()
        chat = Task { [weak self] in
            if let line {
                try? await Task.sleep(for: .seconds(0.7))
                guard let self, !Task.isCancelled else { return }
                self.showTag(message: nil, line: line)
                try? await Task.sleep(for: .seconds(2.6))
                guard !Task.isCancelled else { return }
                self.hideTag()
            }
            try? await Task.sleep(for: .seconds(line == nil ? seconds : max(0, seconds - 3.3)))
            guard let self, !Task.isCancelled else { return }
            self.idleUntil = .distantPast
            self.quiet()
        }
    }

    /// A stretch of the bottom of the screen or of a window's edge that nothing covers. `span` is where its middle may be.
    private struct Place: Equatable { var window: CGWindowID?; var left: CGFloat; var y: CGFloat; var span: ClosedRange<Double> }
    private func places(on s: NSScreen) -> [Place] {
        let v = s.visibleFrame, list = DeskSurfaces.windows()
        var out = [Place(window: nil, left: v.minX, y: v.minY, span: v.minX + size / 2...max(v.minX + size / 2, v.maxX - size / 2))]
        for (i, w) in list.enumerated() where w.frame.maxY + size < v.maxY && w.frame.maxY > v.minY + size * 0.4 {
            let from = max(w.frame.minX + size * 0.3, v.minX + size / 2), to = min(w.frame.maxX - size * 0.3, v.maxX - size / 2)
            guard to > from else { continue }
            let above = list[..<i].filter { $0.frame.minY <= w.frame.maxY + 1 && $0.frame.maxY > w.frame.maxY + 1 }.map { Double($0.frame.minX)...Double($0.frame.maxX) }
            out += RoamMap.open(from...to, covered: above, atLeast: size * 0.5).map { Place(window: w.id, left: w.frame.minX, y: w.frame.maxY, span: $0) }
        }
        return out
    }
    private var middle: CGFloat { at.x + size / 2 }
    /// Where it stands now.
    private func here(_ list: [Place]) -> Place? {
        list.filter { $0.window == perchedOn?.id }.min { abs(RoamMap.nearest(middle, in: $0.span) - middle) < abs(RoamMap.nearest(middle, in: $1.span) - middle) }
    }

    /// Asked for by a command.
    func go(_ w: CrewWish) {
        guard present, showing == nil, !carrying, !roomy else { return }
        closeCommands()
        tucked = 0
        roam.plan(roamFacts, using: &dice)
        setOff(w, asked: true)
    }

    private func setOff(_ w: CrewWish, asked: Bool) {
        let mouse = NSEvent.mouseLocation, there = w == .come ? NSScreen.screens.first { $0.frame.contains(mouse) } ?? screen : screen
        let list = places(on: there), now = here(list), others = list.filter { $0 != now }
        var to: Place?, x: Double?
        switch w {
        case .sit, .work: if perchedOn == nil { to = list.filter { $0.window != nil }.randomElement() }
        // Mostly to another place, sometimes only along this one.
        case .elsewhere: to = !asked && Int.random(in: 0..<4) == 0 ? now : others.randomElement() ?? now
        case .come:
            func far(_ p: Place) -> Double { hypot(RoamMap.nearest(mouse.x, in: p.span) - mouse.x, p.y + size / 2 - mouse.y) }
            to = list.min { far($0) < far($1) }; x = mouse.x
        }
        chat?.cancel(); hideTag(); errand?.cancel(); settle(); idleUntil = .distantPast
        guard let to else { arrive(w, asked: asked); return }
        let wide = to.span.upperBound - to.span.lowerBound
        let goal = RoamMap.nearest(x ?? to.span.lowerBound + wide * .random(in: 0.12...0.88), in: to.span)
        errand = Task { [weak self] in
            await self?.travel(to: to, x: goal, from: now)
            guard let self, !Task.isCancelled, !self.carrying, self.present else { return }
            self.arrive(w, asked: asked)
        }
    }

    /// Walks to the near end, looks, crouches, jumps and walks on.
    private func travel(to p: Place, x: Double, from now: Place?) async {
        let id = UUID()
        trip = id
        defer { if trip == id { trip = nil } }
        lap = false; crew?.laptop = false; crew?.act = .gesture(.stand); setSeated(false); hideLabel()
        // As far as it walks in eight seconds.
        let reach = size * 7.5
        func walkTo(_ x: Double) async { await walk(to: min(middle + reach, max(middle - reach, x)) - size / 2) }
        var alive: Bool { !Task.isCancelled && !carrying && present }
        if p != now {
            if let now {
                let edge = RoamMap.nearest(RoamMap.nearest(middle, in: p.span), in: now.span)
                if abs(edge - middle) > size * 0.8 { await walkTo(edge) }
            }
            guard alive else { return }
            let land = RoamMap.nearest(middle, in: p.span), dx = land - middle, dy = p.y - (at.y + sole)
            if !reduceMotion, let c = crew {
                c.crouch = CGPoint(x: max(-1, min(1, dx / size)), y: dy > 0 ? -1 : 1)
                try? await Task.sleep(for: .seconds(CrewPlay.crouchSeconds))
                c.crouch = nil
            }
            guard alive else { return }
            await hop(toX: land, y: p.y, on: p.window.map { ($0, land - p.left) }, seconds: RoamMap.hopSeconds(heights: hypot(dx, dy) / size))
            guard alive else { return }
            if !reduceMotion { try? await Task.sleep(for: .seconds(0.24)) }
        }
        guard alive else { return }
        await walkTo(x)
    }

    private func arrive(_ w: CrewWish, asked: Bool) {
        let m: CrewVoice.Moment?
        switch w {
        case .work: lap = true; m = .laptop
        case .sit: lap = false; m = perchedOn == nil ? .noWindow : .sat
        case .come: m = .here
        case .elsewhere:
            lap = perchedOn != nil && Int.random(in: 0..<5) < 2
            m = perchedOn == nil ? .looking : lap ? .laptop : Bool.random() ? .jumped : .sat
        }
        crew?.act = w == .come ? .feeling(.happy) : resting
        sitOrStand()
        guard let m, let line = asked ? CrewVoice.line(m, model.settings.crewLook.member) : chatter(m) else { placeLabel(); return }
        showTag(message: nil, line: line)
        if asked { announce(line) }
        chat?.cancel()
        chat = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard let self, !Task.isCancelled else { return }
            self.quiet()
        }
    }

    // MARK: Commands (CH15 to CH17)

    /// The figure, or the spot where it would stand when it is not on screen.
    private var body: NSRect {
        if present { return NSRect(origin: at, size: NSSize(width: size, height: size)) }
        let v = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        return NSRect(x: v.maxX - size - 24, y: v.minY, width: size, height: size)
    }

    func openCommands() {
        if commands != nil { closeCommands(); quiet(); return }
        guard !carrying, !roomy else { return }
        // A reminder that still needs an answer goes on as a card.
        if let m = showing {
            showing = nil; model.answerKey.unregister(); model.crewFinished(m, .cancelled)
            if m.kind.needsAnswer { showCard(m) }
        }
        errand?.cancel(); chat?.cancel(); hideTag(); settle()
        if !present, !model.demo || Self.testing, model.settings.onboardingDone, PresencePolicy.mayBeSeen(model.presenceFacts) {
            if stays { takePlace() } else { let s = spot(); bringFigure(at: s.point); perchedOn = s.on }
        }
        if !stays, present { visiting = true }
        crew?.act = .feeling(.curious); sitOrStand()

        let state = CommandState(model: model)
        let v = NSHostingView(rootView: CommandField(state: state) { [weak self] in self?.carryOut($0) }.environment(model).themed(model))
        v.frame = NSRect(origin: .zero, size: CommandField.size)
        let p = KeyPanel(contentRect: v.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = v
        p.isFloatingPanel = true; p.level = .statusBar; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.setFrameOrigin(fieldPlace())
        p.onKey = { [weak self] code in
            switch code {
            case 53: self?.closeCommands(); self?.quiet()
            case 125: state.move(1)
            case 126: state.move(-1)
            case 36, 76: if let r = state.row { self?.carryOut(r) }
            default: return false
            }
            return true
        }
        commands = p
        p.alphaValue = 0; p.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { $0.duration = reduceMotion ? 0 : 0.14; p.animator().alphaValue = 1 }
        NotificationCenter.default.addObserver(self, selector: #selector(fieldLeft), name: NSWindow.didResignKeyNotification, object: p)
        clicksElsewhere = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in MainActor.assumeIsolated { self?.fieldLeft() } }
    }
    /// Above the head with its right edge near the character, or beside it when there is no room above.
    private func fieldPlace() -> NSPoint {
        let r = body, v = screen.visibleFrame, s = CommandField.size, m = CommandField.margin
        var x = r.midX + 46 - s.width + m, y = r.maxY + 14 - m
        if y + s.height > v.maxY + m {
            y = v.maxY - s.height
            x = r.minX - s.width > v.minX ? r.minX + size * 0.2 - s.width : r.maxX - size * 0.2
        }
        return NSPoint(x: min(v.maxX - s.width, max(v.minX, x)), y: max(v.minY, y))
    }
    @objc private func fieldLeft() { guard commands != nil else { return }; closeCommands(); quiet() }
    private func closeCommands() {
        guard let p = commands else { return }
        commands = nil
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: p)
        if let c = clicksElsewhere { NSEvent.removeMonitor(c); clicksElsewhere = nil }
        // Gone at once: the keyboard goes back to the app in front.
        p.orderOut(nil)
    }
    private func carryOut(_ r: CommandRow) {
        closeCommands()
        reply(model.carryOut(r.command))
    }

    /// One line, and what can be done about it. Answers do not count towards the limits on reminders.
    private func reply(_ a: CommandAnswer) {
        guard showing == nil, !carrying else { a.after?(); return }
        chat?.cancel(); errand?.cancel(); settle()
        if a.text.isEmpty { hideTag(); a.after?(); return }
        crew?.act = .feeling(a.feeling); sitOrStand()
        showTag(message: nil, line: a.text, choices: a.buttons.map { b in
            (b.title, { [weak self] in
                guard let self else { return }
                self.chat?.cancel()
                if let next = b.act() { self.reply(next) } else { self.quiet() }
            })
        })
        announce(a.buttons.isEmpty ? a.text : "\(a.text) \(a.buttons.map(\.title).joined(separator: ", "))")
        chat = Task { [weak self] in
            try? await Task.sleep(for: .seconds(a.seconds))
            guard let self, !Task.isCancelled else { return }
            self.quiet(); a.after?()
        }
    }
    func greet() {
        guard present, commands == nil else { return }
        reply(CommandAnswer(text: "I’m here if you need me.", seconds: 3))
    }

    /// The time stands beside the feet, on the side of the words, and makes way for them.
    private func placeLabel() {
        guard stays, !carrying, !roomy, crew?.gliding != true, let f = figure, f.isVisible, f.alphaValue > 0, model.runningNow != nil else { hideLabel(); return }
        let r = body, s = TimeLabel.size, v = screen.visibleFrame, left = r.maxX + s.width > v.maxX, gap = size * (tucked != 0 ? 0.42 : 0.24)
        let to = NSRect(x: left ? r.midX - gap - s.width : r.midX + gap, y: r.minY + sole + 8, width: s.width, height: s.height)
        if let t = tag, t.frame.insetBy(dx: 0, dy: 6).intersects(to) { hideLabel(); return }
        if label == nil || labelOnLeft != left {
            hideLabel()
            let p = host(TimeLabel(onLeft: left)); p.ignoresMouseEvents = true
            label = p; labelOnLeft = left
        }
        label?.collectionBehavior = spaces
        label?.setFrameOrigin(to.origin)
        label?.orderFrontRegardless()
    }
    private func hideLabel() { label?.orderOut(nil); label = nil }

    // MARK: Being touched (spec 5.12)

    private func react(_ list: [PlayAnswer], choices: [(title: String, act: () -> Void)] = []) {
        guard showing == nil else { return }
        chat?.cancel()
        chat = Task { [weak self] in
            for a in list {
                guard let self, !Task.isCancelled else { return }
                self.crew?.act = .feeling(a.feeling)
                self.sitOrStand()
                if let m = a.line { self.showTag(message: nil, line: CrewVoice.line(m, self.model.settings.crewLook.member), choices: choices) } else { self.hideTag() }
                try? await Task.sleep(for: .seconds(a.seconds + (choices.isEmpty ? 0 : 2.4)))
            }
            guard let self, !Task.isCancelled else { return }
            self.quiet()
        }
    }
    private func quiet() {
        hideTag()
        if visiting { errand?.cancel(); errand = Task { [weak self] in await self?.leave() }; return }
        crew?.act = resting; sitOrStand(); placeLabel()
    }
    /// Tucked away, or beside a block that is not about work here, it only rests.
    private var resting: CrewAct {
        if let job = model.jobAct { return job }
        if tucked != 0 { return .gesture(.stand) }
        let lively = stays && model.settings.crewPace != .never
        if lap || lively && model.focusing { return .gesture(.work) }
        if stays, model.activeBlock != nil, !model.inMeeting { return .gesture(.stand) }
        // After hours it sleeps only when nobody is at the Mac.
        if lively, model.crewAlongside == .gesture(.sleep), CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 300 { return .gesture(.stand) }
        return model.crewAlongside
    }
    /// With a reminder in its hands it shows what it feels for a moment, and the words stay as they are.
    private func feel(_ a: PlayAnswer, during m: CrewMessage) {
        chat?.cancel()
        crew?.act = .feeling(a.feeling)
        chat = Task { [weak self] in
            try? await Task.sleep(for: .seconds(a.seconds))
            guard let self, !Task.isCancelled, !self.carrying, !self.roomy, self.showing?.id == m.id else { return }
            self.crew?.act = .gesture(m.kind.gesture)
        }
    }

    /// A click opens the command field, and closes it again (CH6). Too many clicks and it says so.
    fileprivate func poked() {
        guard !roomy else { return }
        // On its way in: it stops and says it here.
        if let m = showing, tag == nil { tellHere(m); return }
        model.passMood()
        let a = model.mood.poked(at: CACurrentMediaTime())
        if let m = showing { feel(a, during: m); return }
        if a.line == .yes || a.line == .again { openCommands(); return }
        closeCommands()
        if visiting { errand?.cancel(); settle() }
        react([a])
    }
    fileprivate func stroked(_ dx: CGFloat) {
        guard !roomy, showing == nil || tag != nil else { return }
        model.passMood()
        let cross = model.mood.annoyance > 0.3
        guard model.mood.stroke(dx: dx, at: CACurrentMediaTime()) else { return }
        let a = PlayAnswer(.content, cross ? .forgiven : .pet, 2.6)
        if let m = showing { feel(a, during: m); return }
        if visiting { errand?.cancel(); settle() }
        react([a])
    }
    fileprivate func lifted() -> Bool {
        // At any moment, also while it walks in or tells something (spec 5.10). Its words go along.
        guard present else { return false }
        if !stays { visiting = true }
        carrying = true; carriedSince = CACurrentMediaTime(); saidCarry = false
        toldBefore = showing != nil && tag != nil
        closeCommands()
        errand?.cancel(); chat?.cancel(); if !toldBefore { hideTag() }; settle(); lap = false; crew?.laptop = false; setSeated(false); hideLabel()
        crew?.airborne = false; tucked = 0
        makeRoom(true)
        crew?.act = .gesture(.hang); crew?.held = true
        return true
    }
    fileprivate func carried(to p: NSPoint, dx: CGFloat) {
        guard carrying else { return }
        crew?.gripX = p.x
        // The raised hand is at the cursor.
        put(NSPoint(x: p.x - size * 0.6, y: p.y - size * 0.93))
        if model.mood.shake(dx: dx, at: CACurrentMediaTime()) { crew?.act = .feeling(.dizzy); if showing == nil { hideTag() } else { followTag() } }
        else if showing == nil, !saidCarry, CACurrentMediaTime() - carriedSince > CrewPlay.carryLineAfter { saidCarry = true; showTag(message: nil, line: CrewVoice.line(.carry, model.settings.crewLook.member)) }
        else { followTag() }
    }
    fileprivate func dropped(_ v: CGVector) {
        guard carrying else { return }
        carrying = false; crew?.held = false
        if let m = showing { tellHere(m, thrown: v); return }
        hideTag()
        errand = Task { [weak self] in await self?.land(v) }
    }

    private func land(_ v: CGVector) async {
        if stays, let side = outerSide { tuck(side); return }
        let list = DeskSurfaces.windows(), feet = NSPoint(x: at.x + size / 2, y: at.y + sole)
        // On the app's own numbers: it says so and hops to the edge above them.
        if let w = list.first(where: { $0.frame.contains(feet) }), w.pid == ProcessInfo.processInfo.processIdentifier, feet.y < w.frame.maxY - 26, !model.mood.dizzy {
            let a = CrewPlay.landed(on: .chart, fallen: 0, mood: &model.mood)
            crew?.act = .feeling(a[0].feeling)
            if let m = a[0].line { showTag(message: nil, line: CrewVoice.line(m, model.settings.crewLook.member)) }
            try? await Task.sleep(for: .seconds(a[0].seconds))
            guard !Task.isCancelled, !carrying else { return }
            if w.frame.maxY + size < screen.visibleFrame.maxY { await hop(toX: feet.x, y: w.frame.maxY, on: (w.id, feet.x - w.frame.minX)) } else { await fall() }
            guard !Task.isCancelled, !carrying else { return }
            keepPerch(); quiet()
            return
        }
        let fallen = await fall(v)
        guard !Task.isCancelled, !carrying else { return }
        let now = perch(), before = model.store.value(CrewPerch.self, for: "crewPerch", table: "meta")
        let place: DropPlace = now != nil && before != nil && now!.near(before!) ? .home : perchedOn != nil ? .window : .floor
        keepPerch()
        react(CrewPlay.landed(on: place, fallen: fallen, mood: &model.mood))
    }
    private func keepPerch() { if let p = perch() { try? model.store.setValue(p, for: "crewPerch", table: "meta") } }

    // MARK: Tucked away (CH18)

    private func tuckedAt(_ side: Int, _ s: NSScreen) -> NSPoint { origin(x: (side < 0 ? s.frame.minX : s.frame.maxX) - CGFloat(side) * size * 0.05, y: s.visibleFrame.minY) }
    /// Let go at the left or right side, where no other display goes on.
    private var outerSide: Int? {
        let x = at.x + size / 2, f = screen.frame, side = x < f.midX ? -1 : 1, edge = side < 0 ? f.minX : f.maxX
        guard abs(x - edge) < size * 0.35 || side < 0 && x < edge || side > 0 && x > edge else { return nil }
        let beyond = NSPoint(x: edge + CGFloat(side) * 10, y: f.midY)
        return NSScreen.screens.contains { $0.frame.contains(beyond) } ? nil : side
    }
    private func tuck(_ side: Int) {
        let to = tuckedAt(side, screen)
        crew?.airborne = false; makeRoom(false); perchedOn = nil
        put(to); tucked = side
        crew?.squashOnce(); keepPerch()
        react([PlayAnswer(.calm, .tucked, 2.2)])
    }

    /// Without dragging: hops to the next surface, left to right.
    @objc private func nextPlace() {
        guard showing == nil, !carrying, !roomy else { return }
        chat?.cancel(); hideTag(); settle(); tucked = 0; lap = false; crew?.laptop = false; roam.plan(roamFacts, using: &dice)
        let v = screen.visibleFrame, list = DeskSurfaces.windows()
        var places: [(x: CGFloat, y: CGFloat, on: (id: CGWindowID, dx: CGFloat)?)] = [(v.minX + v.width * 0.86, v.minY, nil)]
        for w in list where w.frame.maxY + size < v.maxY && w.frame.midX > v.minX && w.frame.midX < v.maxX {
            if surface(under: origin(x: w.frame.midX, y: w.frame.maxY), list).on?.id == w.id { places.append((w.frame.midX, w.frame.maxY, (w.id, w.frame.width / 2))) }
        }
        let here = places.firstIndex { $0.on?.id == perchedOn?.id } ?? 0, next = places[(here + 1) % places.count]
        errand?.cancel()
        errand = Task { [weak self] in
            guard let self else { return }
            await self.hop(toX: next.x, y: next.y, on: next.on)
            guard !Task.isCancelled, !self.carrying else { return }
            self.keepPerch()
            self.react([PlayAnswer(next.on == nil ? .calm : .happy, next.on == nil ? .floor : .window, 2)])
        }
    }

    fileprivate func menu() -> NSMenu {
        let m = NSMenu()
        func add(_ t: String, _ a: Selector) { m.addItem(withTitle: t, action: a, keyEquivalent: "").target = self }
        func choices(_ t: String, _ list: [(String, Bool)], _ a: Selector) {
            let sub = NSMenu()
            for (i, c) in list.enumerated() { let item = sub.addItem(withTitle: c.0, action: a, keyEquivalent: ""); item.target = self; item.tag = i; item.state = c.1 ? .on : .off }
            m.addItem(withTitle: t, action: nil, keyEquivalent: "").submenu = sub
        }
        add("Move to the next place", #selector(nextPlace))
        if stays, tucked == 0 { add("Tuck away at the side", #selector(tuckAway)) }
        add("Stretch for two minutes", #selector(stretch))
        m.addItem(.separator())
        if stays { choices("Moves around", CrewPace.allCases.map { ($0.label, $0 == model.settings.crewPace) }, #selector(pickPace)) }
        choices("On the desktop", CrewRange.allCases.map { ($0.label, $0 == model.settings.crewRange) }, #selector(pickRange))
        choices("Size", Self.sizes.map { ($0.1, $0.0 == model.settings.crewSize) }, #selector(pickSize))
        add("Hide for an hour", #selector(hideHour))
        return m
    }
    private static let sizes = [(72, "Small"), (96, "Medium"), (128, "Large")]
    @objc private func pickRange(_ i: NSMenuItem) { let r = CrewRange.allCases[i.tag]; model.update { $0.crewRange = r }; refresh() }
    @objc private func pickPace(_ i: NSMenuItem) { let p = CrewPace.allCases[i.tag]; model.update { $0.crewPace = p } }
    @objc private func pickSize(_ i: NSMenuItem) { let n = Self.sizes[i.tag].0; setSeated(false); model.update { $0.crewSize = n }; refresh() }
    @objc private func tuckAway() {
        guard showing == nil, !carrying, !roomy else { return }
        errand?.cancel(); settle(); lap = false; setSeated(false)
        tuck(at.x + size / 2 < screen.frame.midX ? -1 : 1)
    }
    @objc private func stretch() { model.startActivity(.stretch) }
    @objc private func hideHour() { model.hideCrewForAnHour() }

    // MARK: Guided break

    func openBreak() {
        breakTimer?.invalidate(); breakPanel?.orderOut(nil)
        let p = host(BreakView(), level: .floating)
        p.isMovableByWindowBackground = true
        let v = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        p.setFrameOrigin(NSPoint(x: v.midX - p.frame.width / 2, y: v.midY - p.frame.height / 2))
        breakPanel = p
        fade(p, in: true)
        refresh()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let s = self.model.breakSession else { self?.closeBreak(); return }
                if s.done { self.model.endBreak() } else { self.model.breakSession?.pass(0.5) }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        breakTimer = t
    }
    /// ⌃⌥B from anywhere.
    func openStartBlock() {
        if let p = blockPanel { blockPanel = nil; p.orderOut(nil); return }
        let p = host(StartBlockView { [weak self] in self?.openStartBlock() }.clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)), level: .floating)
        let v = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        p.setFrameOrigin(NSPoint(x: v.maxX - p.frame.width - 12, y: v.maxY - p.frame.height - 8))
        blockPanel = p
        fade(p, in: true)
    }

    func closeBreak() {
        breakTimer?.invalidate(); breakTimer = nil
        if let p = breakPanel { breakPanel = nil; fade(p, in: false) }
    }
}

/// The figure's own view on the desktop.
@MainActor
private final class DeskCrewView: TouchCrewView {
    weak var owner: CrewController?
    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true); setAccessibilityRole(.button); setAccessibilityLabel("Focus Budget character")
    }
    required init?(coder: NSCoder) { fatalError("not used") }
    override func poked() { owner?.poked() }
    override func stroked(_ dx: CGFloat) { owner?.stroked(dx) }
    override func lifted() -> Bool { owner?.lifted() ?? false }
    override func carried(to p: NSPoint, dx: CGFloat) { owner?.carried(to: p, dx: dx) }
    override func dropped(_ speed: CGVector) { owner?.dropped(speed) }
    override func accessibilityPerformPress() -> Bool { owner?.poked(); return true }
    override func menu(for e: NSEvent) -> NSMenu? { owner?.menu() }
}
