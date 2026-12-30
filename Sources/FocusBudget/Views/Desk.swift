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

// MARK: - Tag and card

struct PaperTag: View {
    var message: CrewMessage?
    var line: String?
    var pointsLeft: Bool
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
        }
        .font(.system(size: 13, weight: .medium)).foregroundStyle(FB.Ink.ink)
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(minWidth: message == nil ? 0 : 150, maxWidth: 270, alignment: .leading)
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
                CrewStage(act: .gesture(s.paused ? .stand : step.gesture), figure: 288, x: 0.5, pierWidth: 260, pierHeight: 72, pierShows: 270, radius: 0, focus: CGPoint(x: 0.6, y: 0.5), showsCrew: model.settings.crewOn)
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
    private var card: NSPanel?
    private var cardMessage: CrewMessage?
    private var breakPanel: NSPanel?
    private var breakTimer: Timer?
    private var blockPanel: NSPanel?
    private var errand: Task<Void, Never>?
    private var chat: Task<Void, Never>?
    private var mood = MoodEngine()
    private var moodAt = CACurrentMediaTime()
    /// The window it stands on, and where on it. Nil means the bottom of the screen.
    private var perchedOn: (id: CGWindowID, dx: CGFloat)?
    private var carrying = false
    private var showing: CrewMessage?
    private var nextStroll = Date.distantPast

    init(model: AppModel) { self.model = model }

    private var size: CGFloat { CGFloat(model.settings.crewSize) }
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var stays: Bool { [.perch, .roam].contains(model.settings.crewRange) }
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
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        return p
    }
    private func host<V: View>(_ v: V, level: NSWindow.Level = .statusBar) -> NSPanel {
        let h = NSHostingView(rootView: v.environment(model).themed(model))
        return panel(h, size: h.fittingSize, level: level)
    }
    private func fade(_ p: NSPanel, in show: Bool) {
        if show { p.alphaValue = 0; p.orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; p.animator().alphaValue = show ? 1 : 0 }, completionHandler: { if !show { p.orderOut(nil) } })
    }

    private func dress() {
        guard let c = crew else { return }
        c.look = model.settings.crewLook
        c.level = max(0, 1 - model.budget.fraction)
        c.worn = model.wornItems
        c.speed = model.settings.temperament.speed
        c.strap = NSColor(LiveColour(model.settings.liveColour).mark)
        if let f = figure, !c.gliding, abs(f.frame.width - size) > 1 { f.setFrame(NSRect(origin: f.frame.origin, size: NSSize(width: size, height: size)), display: true) }
    }

    private func bringFigure(at p: NSPoint) {
        if figure == nil {
            let v = DeskCrewView(frame: .zero)
            v.owner = self
            crew = v
            figure = panel(v, size: NSSize(width: size, height: size))
            figure?.setAccessibilityLabel("\(model.settings.crewLook.name), Focus Budget")
        }
        dress()
        guard let f = figure else { return }
        f.setFrameOrigin(p)
        if !f.isVisible || f.alphaValue < 1 { fade(f, in: true) }
        crew?.wake()
    }
    private func sendAway() {
        perchedOn = nil
        guard let f = figure, f.isVisible else { return }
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
    private func surface(under p: NSPoint) -> (y: CGFloat, on: (id: CGWindowID, dx: CGFloat)?) {
        let list = DeskSurfaces.windows(), feet = p.y + sole + 2, x = p.x + size / 2
        var best: (CGFloat, (CGWindowID, CGFloat)?) = (screen.visibleFrame.minY, nil)
        for (i, w) in list.enumerated() where x > w.frame.minX && x < w.frame.maxX && w.frame.maxY <= feet && w.frame.maxY > best.0 {
            if !list[..<i].contains(where: { $0.frame.contains(NSPoint(x: x, y: w.frame.maxY + 1)) }) { best = (w.frame.maxY, (w.id, x - w.frame.minX)) }
        }
        return best
    }

    // MARK: Moving

    /// Walks along one surface, for eight seconds at most.
    private func walk(to x: CGFloat) async {
        guard let f = figure, let c = crew, !reduceMotion else { figure?.setFrameOrigin(NSPoint(x: x, y: figure?.frame.minY ?? 0)); return }
        settle()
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
        together {
            f.setFrame(NSRect(x: x, y: f.frame.minY, width: f.frame.height, height: f.frame.height), display: false)
            c.endGlide()
        }
    }
    /// The window and the figure inside it must change in the same frame.
    private func together(_ change: () -> Void) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    private func fall() async {
        guard let f = figure else { return }
        let land = surface(under: f.frame.origin), target = land.y - sole
        var speed = 0.0, last = CACurrentMediaTime()
        while f.frame.minY > target, !carrying, !reduceMotion {
            try? await Task.sleep(for: .milliseconds(16))
            let t = CACurrentMediaTime(), dt = min(0.04, t - last); last = t
            speed += 2300 * dt
            f.setFrameOrigin(NSPoint(x: f.frame.minX, y: max(target, f.frame.minY - speed * dt)))
        }
        guard !carrying else { return }
        f.setFrameOrigin(NSPoint(x: f.frame.minX, y: target))
        perchedOn = land.on
    }

    // MARK: Messages

    func say(_ m: CrewMessage) {
        chat?.cancel(); hideTag(); errand?.cancel()
        showing = m
        errand = Task { [weak self] in await self?.run(m) }
    }

    private func run(_ m: CrewMessage) async {
        let s = spot(), v = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        if figure?.isVisible == true, abs(figure!.frame.minY - s.point.y) < 2 { await walk(to: s.point.x) }
        else {
            // It comes in along the edge from the nearer side, never from further than an eight-second walk.
            let right = s.point.x > v.midX, start = reduceMotion ? s.point.x : s.point.x + (right ? 1 : -1) * min(size * 2.5, right ? v.maxX - s.point.x : s.point.x - v.minX)
            bringFigure(at: NSPoint(x: start, y: s.point.y))
            await walk(to: s.point.x)
        }
        guard !Task.isCancelled else { return }
        perchedOn = s.on
        crew?.act = .gesture(m.kind.gesture)
        showTag(message: m, line: nil)
        model.answerKey.action = { [weak self] in if let a = m.buttons.first?.answer { self?.model.answer(m, a) } }
        if !m.buttons.isEmpty { model.answerKey.register(letter: "\r") }
        announce(m.text)
        guard let seconds = m.kind.secondsOnScreen else { return }
        try? await Task.sleep(for: .seconds(seconds))
        guard !Task.isCancelled else { return }
        showing = nil
        model.crewFinished(m, .ignored)
        await leave()
    }

    private func leave() async {
        model.answerKey.unregister()
        hideTag()
        crew?.act = .gesture(.stand)
        if stays { refresh(); return }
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

    private func showTag(message: CrewMessage?, line: String?) {
        hideTag()
        settle()
        guard let f = figure else { return }
        let v = screen.visibleFrame, leftSide = f.frame.maxX + 280 > v.maxX
        let p = host(PaperTag(message: message, line: line, pointsLeft: !leftSide) { [weak self] a in if let m = message { self?.model.answer(m, a) } })
        let y = min(v.maxY - p.frame.height, f.frame.maxY - size * 0.02 - p.frame.height + 6)
        p.setFrameOrigin(NSPoint(x: leftSide ? f.frame.minX + size * 0.18 - p.frame.width : f.frame.maxX - size * 0.18, y: y))
        tag = p
        fade(p, in: true)
    }
    private func hideTag() { if let t = tag { tag = nil; fade(t, in: false) } }

    // MARK: Staying on the desktop

    /// Called every second. Keeps to its window, and leaves when it must not be seen.
    func refresh() {
        let t = CACurrentMediaTime()
        mood.pass(t - moodAt); moodAt = t
        guard showing == nil, !carrying else { return }
        let s = model.settings
        let mayStay = s.crewOn && stays && !model.demo && s.onboardingDone && !model.crewHidden && !DeskSurfaces.fullScreenAppInFront && breakPanel == nil
        guard mayStay else {
            if figure?.isVisible == true { errand?.cancel(); chat?.cancel(); hideTag(); sendAway() }
            return
        }
        if figure?.isVisible != true {
            let v = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
            bringFigure(at: origin(x: v.maxX - v.width * 0.14, y: v.minY))
            nextStroll = Date().addingTimeInterval(120)
        }
        dress()
        guard tag == nil, errand == nil || errand?.isCancelled == true || crew?.act != .gesture(.walk), let f = figure else { return }
        settle()
        if let on = perchedOn {
            if let w = DeskSurfaces.windows().first(where: { $0.id == on.id }), on.dx < w.frame.width, w.frame.maxY + size < screen.frame.maxY {
                f.setFrameOrigin(origin(x: w.frame.minX + on.dx, y: w.frame.maxY))
            } else { perchedOn = nil; errand = Task { [weak self] in await self?.fall() }; return }
        }
        crew?.act = model.crewAlongside
        let calm = model.activeBlock == nil && !ProcessInfo.processInfo.isLowPowerModeEnabled && !reduceMotion && model.crewFacts().secondsSinceInput > 2
        if s.crewRange == .roam, model.isPro, !s.productiveMode, calm, Date() > nextStroll {
            nextStroll = Date().addingTimeInterval(.random(in: 180...420))
            let edge = perchedOn.flatMap { on in DeskSurfaces.windows().first { $0.id == on.id }?.frame } ?? screen.visibleFrame
            guard edge.width > size * 2 else { return }
            let x = CGFloat.random(in: edge.minX + size / 2...edge.maxX - size / 2)
            errand = Task { [weak self] in
                guard let self else { return }
                await self.walk(to: x - self.size / 2)
                if let on = self.perchedOn, !Task.isCancelled { self.perchedOn = (on.id, x - edge.minX) }
            }
        }
    }

    // MARK: Being touched (spec 5.12)

    private func react(_ f: CrewFeeling, _ m: CrewVoice.Moment?, seconds: Double = 2.6) {
        guard showing == nil else { return }
        chat?.cancel()
        crew?.act = .feeling(f)
        if let m { showTag(message: nil, line: CrewVoice.line(m, model.settings.crewLook.member)) } else { hideTag() }
        chat = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.hideTag()
            self?.crew?.act = self?.model.crewAlongside ?? .gesture(.stand)
        }
    }
    fileprivate func poked() {
        switch mood.poke(at: CACurrentMediaTime()) {
        case .yes: react(.curious, .yes)
        case .again: react(.happy, .again)
        case .cross: react(.annoyed, .cross)
        case .ignore: react(.notAmused, .ignore, seconds: 4)
        }
    }
    fileprivate func stroked(_ dx: CGFloat) {
        let cross = mood.annoyance > 0.3
        if mood.stroke(dx: dx, at: CACurrentMediaTime()) { react(.content, cross ? .forgiven : .pet) }
    }
    fileprivate func lifted() {
        guard showing == nil else { return }
        carrying = true; errand?.cancel(); chat?.cancel(); hideTag(); settle()
        crew?.act = .gesture(.hang)
    }
    fileprivate func carried(to p: NSPoint, dx: CGFloat) {
        guard carrying, let f = figure else { return }
        // The raised hand is at the cursor.
        f.setFrameOrigin(NSPoint(x: p.x - size * 0.6, y: p.y - size * 0.93))
        if mood.shake(dx: dx, at: CACurrentMediaTime()) { crew?.act = .feeling(.dizzy) }
    }
    fileprivate func dropped() {
        guard carrying else { return }
        carrying = false
        errand = Task { [weak self] in
            guard let self else { return }
            await self.fall()
            guard !Task.isCancelled else { return }
            if self.mood.landed() { self.react(.dizzy, .dizzy, seconds: 3.4) } else { self.react(.calm, self.perchedOn == nil ? .floor : .window) }
        }
    }
    fileprivate func menu() -> NSMenu {
        let m = NSMenu()
        func add(_ t: String, _ a: Selector) { m.addItem(withTitle: t, action: a, keyEquivalent: "").target = self }
        add("Stretch for two minutes", #selector(stretch))
        add("Hide for an hour", #selector(hideHour))
        return m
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

/// The figure's own view on the desktop: clicks, strokes and carrying. Only the body catches the mouse.
@MainActor
private final class DeskCrewView: CrewNSView {
    weak var owner: CrewController?
    private var pressed: NSPoint?
    private var dragging = false

    private var bodyRect: NSRect { let r = figureRect; return NSRect(x: r.midX - r.width * 0.17, y: r.height * 0.02, width: r.width * 0.34, height: r.height * 0.94) }
    override func hitTest(_ p: NSPoint) -> NSView? { bodyRect.contains(convert(p, from: superview)) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bodyRect, options: [.mouseMoved, .activeAlways], owner: self))
    }
    override func mouseMoved(with e: NSEvent) { if convert(e.locationInWindow, from: nil).y < bounds.height * 0.18 { owner?.stroked(e.deltaX) } }
    override func mouseDown(with e: NSEvent) { pressed = NSEvent.mouseLocation; dragging = false }
    override func mouseDragged(with e: NSEvent) {
        guard let from = pressed else { return }
        let p = NSEvent.mouseLocation
        if !dragging, hypot(p.x - from.x, p.y - from.y) > 5 { dragging = true; owner?.lifted() }
        if dragging { owner?.carried(to: p, dx: e.deltaX) }
    }
    override func mouseUp(with e: NSEvent) { if dragging { owner?.dropped() } else if pressed != nil { owner?.poked() }; pressed = nil; dragging = false }
    override func menu(for e: NSEvent) -> NSMenu? { owner?.menu() }
}
