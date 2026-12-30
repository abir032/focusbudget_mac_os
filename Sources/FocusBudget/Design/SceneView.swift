import SwiftUI
import AppKit
import FBCore

/// The living place. It gets the light and Productive Mode, and nothing about the user's day.
struct SceneView: NSViewRepresentable {
    let mood: SceneMood
    let productiveMode: Bool
    var focus = CGPoint(x: 0.5, y: 0.45)
    var zones: [SceneLife.FishZone] = [.init(x: 0.08...0.92, y: 0.72...0.93)]

    func makeNSView(context: Context) -> SceneNSView { SceneNSView(mood: mood, focus: focus, zones: zones) }
    func updateNSView(_ v: SceneNSView, context: Context) { v.update(mood: mood, productiveMode: productiveMode) }
    static func dismantleNSView(_ v: SceneNSView, coordinator: ()) { v.stop() }
}

@MainActor
final class SceneNSView: NSView {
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
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification, .NSProcessInfoPowerStateDidChange] {
            app.addObserver(self, selector: #selector(conditionsChanged), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(conditionsChanged),
                                                          name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }

    func update(mood: SceneMood, productiveMode: Bool) {
        self.productiveMode = productiveMode
        if mood != life.mood { life.setMood(mood); needsDisplay = true }
        refresh()
    }

    // MARK: When it may move

    private var motion: SceneMotion {
        let front = window.map { NSApp.isActive && ($0.isMainWindow || $0.isKeyWindow) && $0.occlusionState.contains(.visible) } ?? false
        return .resolve(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
                        lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, inFront: front, productiveMode: productiveMode)
    }

    // The power notification can arrive on another thread.
    @objc nonisolated private func conditionsChanged() { DispatchQueue.main.async { [weak self] in self?.refresh() } }

    private func refresh() {
        let m = motion
        // Productive Mode applies even while the window is behind another one.
        if life.waterOnly != productiveMode { life.setWaterOnly(productiveMode); needsDisplay = true }
        switch m {
        case .still, .frozen:
            if link != nil || m == .still { needsDisplay = true }
            stop()
        case .waterOnly, .lively:
            guard link == nil else { return }
            last = 0
            let l = displayLink(target: self, selector: #selector(tick))
            l.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
            l.add(to: .main, forMode: .common)
            link = l
        }
    }

    func stop() { link?.invalidate(); link = nil; life.pointerLeft() }

    @objc private func tick(_ l: CADisplayLink) {
        // A long gap (sleep, a stall) must not make the scene jump.
        let dt = last == 0 ? 1.0 / 30 : min(0.06, l.timestamp - last)
        last = l.timestamp
        guard !visibleRect.isEmpty else { return }
        life.step(dt)
        needsDisplay = true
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

    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); needsDisplay = true }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); needsDisplay = true }

    private func preparePicture() {
        let scale = window?.backingScaleFactor ?? 2, key = "\(life.mood)-\(bounds.width)x\(bounds.height)@\(scale)"
        guard key != pictureKey else { return }
        pictureKey = key
        picture = ScenePicture(mood: life.mood, size: bounds.size, scale: scale, focus: focus)
        if let picture { life.layout(width: bounds.width, height: bounds.height, horizon: picture.horizon) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        preparePicture()
        guard let picture else { NSColor(srgbRed: 0.75, green: 0.8, blue: 0.78, alpha: 1).setFill(); bounds.fill(); return }
        if motion == .still { SceneRenderer.drawStill(g, picture) } else { SceneRenderer.draw(g, picture, life) }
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
