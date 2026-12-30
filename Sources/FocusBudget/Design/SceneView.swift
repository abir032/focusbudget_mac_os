import SwiftUI
import AppKit
import FBCore

/// The living place. It gets the light and Productive Mode, and nothing about the user's day.
struct SceneView: NSViewRepresentable {
    let mood: SceneMood
    let productiveMode: Bool
    var focus = CGPoint(x: 0.5, y: 0.45)
    var zones: [SceneLife.FishZone] = [.init(x: 0.08...0.92, y: 0.72...0.93)]
    /// Tells the character about the wind and the fish.
    var link: StageLink?
    /// Moves while its window can be seen, even behind another app. For the guided break, which the user follows from there.
    var always = false

    func makeNSView(context: Context) -> SceneNSView { SceneNSView(mood: mood, focus: focus, zones: zones) }
    func updateNSView(_ v: SceneNSView, context: Context) {
        v.always = always; v.stage = link; link?.scene = v
        v.update(mood: mood, productiveMode: productiveMode)
    }
    static func dismantleNSView(_ v: SceneNSView, coordinator: ()) { v.stop() }
}

/// What the scene and the character on its pier know of each other.
@MainActor
final class StageLink {
    weak var scene: SceneNSView?
    weak var crew: CrewNSView?
    /// 0 to 1.
    fileprivate(set) var gust = 0.0
    /// A fish in the air, on the screen.
    fileprivate(set) var fish: CGPoint?
    var busy: Bool { gust > 0.04 || fish != nil }
}

/// The picture is one layer, the water a stack of thin layers that each show their row a little to the side, and everything else one drawing on top.
/// Core Animation moves the water, so a frame costs this app a few numbers instead of a full picture.
@MainActor
final class SceneNSView: NSView {
    var always = false
    weak var stage: StageLink?
    /// For `--only=cost`: a test run is not allowed in front of what the user is doing.
    static var pretendInFront = false

    private final class Drawing: CALayer {
        var body: ((CGContext) -> Void)?
        override func draw(in g: CGContext) { body?(g) }
        override func action(forKey: String) -> CAAction? { nil }
    }
    private let still = CALayer(), water = CALayer(), above = Drawing()
    private var rows: [CALayer] = []
    private var life: SceneLife
    private let focus: CGPoint
    private var productiveMode = true
    private var picture: ScenePicture?
    private var pictureKey = ""
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    init(mood: SceneMood, focus: CGPoint, zones: [SceneLife.FishZone]) {
        life = SceneLife(mood: mood, zones: zones, waterOnly: true, seed: .random(in: .min ... .max))
        self.focus = focus
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        setAccessibilityElement(false)
        let app = NotificationCenter.default
        for l in [still, water, above] { layer?.addSublayer(l) }
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification, Power.changed] {
            app.addObserver(self, selector: #selector(conditionsChanged), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(conditionsChanged),
                                                          name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    func update(mood: SceneMood, productiveMode: Bool) {
        self.productiveMode = productiveMode
        if mood != life.mood {
            // The clock changes the light over two seconds (PL2). Dark mode is the user's own act, so it changes at once.
            if effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua, window != nil, motion != .still {
                let fade = CATransition(); fade.type = .fade; fade.duration = 2
                layer?.add(fade, forKey: "light")
            }
            life.setMood(mood); show()
        }
        refresh()
    }

    // MARK: When it may move

    private var motion: SceneMotion {
        let front = Self.pretendInFront || window.map { always ? $0.isVisible && $0.occlusionState.contains(.visible) : NSApp.isActive && ($0.isMainWindow || $0.isKeyWindow) && $0.occlusionState.contains(.visible) } ?? false
        return .resolve(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                        lowPower: Power.saving, inFront: front, productiveMode: productiveMode)
    }

    @objc nonisolated private func conditionsChanged() { DispatchQueue.main.async { [weak self] in self?.refresh() } }

    private func refresh() {
        let m = motion
        // Productive Mode applies even while the window is behind another one.
        if life.waterOnly != productiveMode { life.setWaterOnly(productiveMode); show() }
        switch m {
        case .still, .frozen:
            let ran = link != nil
            stop()
            if ran || m == .still { show() }
        case .waterOnly, .lively:
            guard link == nil else { return }
            last = 0
            let l = displayLink(target: self, selector: #selector(tick))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
            l.add(to: .main, forMode: .common)
            link = l
        }
    }

    func stop() {
        link?.invalidate(); link = nil; life.pointerLeft()
        tell(gust: 0, fish: nil)
    }

    private func tell(gust: Double, fish: CGPoint?) {
        guard let stage else { return }
        let was = stage.busy
        stage.gust = gust; stage.fish = fish
        if stage.busy, !was { stage.crew?.wake() }
    }
    /// Something fell in.
    func splash(at p: CGPoint) { life.tap(x: p.x, y: p.y); if link == nil { show() } }

    @objc private func tick(_ l: CADisplayLink) {
        // A long gap (sleep, a stall) must not make the scene jump.
        let dt = last == 0 ? 1.0 / 30 : min(0.06, l.timestamp - last)
        last = l.timestamp
        guard !visibleRect.isEmpty else { return }
        life.step(dt)
        show()
        let f = life.fishPosition.flatMap { p in window?.convertPoint(toScreen: convert(CGPoint(x: p.x, y: p.y), to: nil)) }
        tell(gust: life.gust, fish: f)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let c = NotificationCenter.default
        let names = [NSWindow.didBecomeMainNotification, NSWindow.didResignMainNotification, NSWindow.didBecomeKeyNotification,
                     NSWindow.didResignKeyNotification, NSWindow.didChangeOcclusionStateNotification]
        for n in names {
            c.removeObserver(self, name: n, object: nil)
            if let window { c.addObserver(self, selector: #selector(conditionsChanged), name: n, object: window) }
        }
        if window == nil { stop() } else { refresh() }
    }

    // MARK: Drawing

    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); show() }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); show() }

    private func preparePicture() {
        let scale = window?.backingScaleFactor ?? 2, key = "\(life.mood)-\(bounds.width)x\(bounds.height)@\(scale)"
        guard key != pictureKey else { return }
        pictureKey = key
        picture = ScenePicture(mood: life.mood, size: bounds.size, scale: scale, focus: focus, upright: true)
        for l in [still, water, above] { l.frame = bounds }
        above.contentsScale = scale
        still.contents = picture?.image
        still.backgroundColor = CGColor(srgbRed: 0.75, green: 0.8, blue: 0.78, alpha: 1)
        rows.forEach { $0.removeFromSuperlayer() }; rows = []
        guard let picture else { return }
        life.layout(width: bounds.width, height: bounds.height, horizon: picture.horizon)
        let h = SceneRenderer.rowHeight(life)
        var y = max(0, picture.horizon.rounded(.down))
        while y < bounds.height {
            let l = CALayer()
            l.frame = CGRect(x: 0, y: y, width: bounds.width, height: min(h, bounds.height - y))
            l.contents = picture.image; l.isOpaque = true
            water.addSublayer(l); rows.append(l)
            y += h
        }
    }

    private func show() {
        guard bounds.width >= 1, bounds.height >= 1 else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        preparePicture()
        let quiet = motion == .still || !life.hasWater
        water.isHidden = quiet; above.isHidden = quiet || life.waterOnly
        guard !quiet else { return }
        let w = bounds.width, h = bounds.height
        for l in rows {
            let y = l.frame.minY, m = life.waterShift(y: y)
            // Past the picture's edge Core Animation repeats the last pixel.
            l.contentsRect = CGRect(x: -m.dx / w, y: (y + m.dy) / h, width: 1, height: l.frame.height / h)
        }
        if !life.waterOnly {
            above.body = { [weak self] g in MainActor.assumeIsolated { if let self { SceneRenderer.life(g, self.life) } } }
            above.setNeedsDisplay()
        }
    }

    /// Only for snapshots. On screen the layers show the scene.
    override func draw(_ dirtyRect: NSRect) {
        guard NSGraphicsContext.current?.isDrawingToScreen != true, let g = NSGraphicsContext.current?.cgContext else { return }
        guard let p = ScenePicture(mood: life.mood, size: bounds.size, scale: window?.backingScaleFactor ?? 2, focus: focus) else { return }
        if motion == .still { SceneRenderer.drawStill(g, p) } else { SceneRenderer.draw(g, p, life) }
    }

    /// Milliseconds of this app's work for one frame: as layers, and as one plain drawing. Works with the screen off.
    func timeFrame() -> (layers: Double, drawing: Double) {
        guard let p = ScenePicture(mood: life.mood, size: bounds.size, scale: 2, focus: focus),
              let c = CGContext(data: nil, width: Int(bounds.width) * 2, height: Int(bounds.height) * 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return (0, 0) }
        c.scaleBy(x: 2, y: 2)
        func time(_ body: () -> Void) -> Double { let t = CACurrentMediaTime(); for _ in 0..<150 { life.step(1.0 / 30); body() }; return (CACurrentMediaTime() - t) / 150 * 1000 }
        return (time { show(); above.displayIfNeeded(); CATransaction.flush() }, time { SceneRenderer.draw(c, p, life); c.flush() })
    }

    /// The layers and the plain drawing of the same moment. For `--only=layers`.
    func compare() -> (layers: CGImage?, drawing: CGImage?) {
        life.setWaterOnly(false); preparePicture()
        for i in 0..<200 { life.step(1.0 / 30); if i == 180 { life.tap(x: bounds.width * 0.3, y: bounds.height * 0.9) } }
        show(); above.displayIfNeeded()
        func picture(_ body: (CGContext) -> Void) -> CGImage? {
            guard let c = CGContext(data: nil, width: Int(bounds.width) * 2, height: Int(bounds.height) * 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return nil }
            c.translateBy(x: 0, y: CGFloat(c.height)); c.scaleBy(x: 2, y: -2); body(c)
            return c.makeImage()
        }
        return (picture { layer?.render(in: $0) }, picture { if let p = ScenePicture(mood: life.mood, size: bounds.size, scale: 2, focus: focus) { SceneRenderer.draw($0, p, life) } })
    }

    // MARK: Pointer

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with e: NSEvent) {
        guard link != nil else { return }
        let p = convert(e.locationInWindow, from: nil); life.stir(x: p.x, y: p.y)
    }
    override func mouseExited(with e: NSEvent) { life.pointerLeft() }
    override func mouseDown(with e: NSEvent) {
        guard link != nil else { return }
        let p = convert(e.locationInWindow, from: nil); life.tap(x: p.x, y: p.y)
    }
}
