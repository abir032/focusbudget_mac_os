import SwiftUI
import FBCore

// The place behind the window (spec 5.11). It is not a reward and not a sign of how the day went, so it only knows the clock.

extension AppModel {
    /// Which light the place is in, or nil when the scene is off. Dark mode is always night.
    func sceneMood(dark: Bool) -> SceneMood? { SceneMood.light(settings.scene, at: now, dark: dark) }
}

/// One still picture, filled to the frame. The scene behind the main window never moves.
struct StillScene: View {
    let mood: SceneMood
    /// The part of the art that stays in view: 0 is left or top, 1 is right or bottom.
    var position = UnitPoint(x: 0.04, y: 0.62)

    var body: some View {
        GeometryReader { g in
            if let art = SceneArt.still(mood) {
                let s = max(g.size.width / CGFloat(art.width), g.size.height / CGFloat(art.height))
                let w = CGFloat(art.width) * s, h = CGFloat(art.height) * s
                Image(decorative: art, scale: 1).resizable().interpolation(.high).frame(width: w, height: h)
                    .offset(x: (g.size.width - w) * position.x, y: (g.size.height - h) * position.y)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

@MainActor
enum SceneArt {
    private static var kept: (mood: SceneMood, image: CGImage)?
    /// Only one light is ever in memory.
    static func still(_ mood: SceneMood) -> CGImage? {
        if let kept, kept.mood == mood { return kept.image }
        guard let image = ScenePicture.art(mood) else { return nil }
        kept = (mood, image)
        return image
    }
}

/// The scene behind the paper sheet. A change of light cross-fades; with Reduce Motion it waits for the next time the window opens.
/// Width classes of the main window (UI guideline 8.6).
enum Room: Equatable {
    case narrow, medium, wide
    static let minimum: CGFloat = 780
    init(window width: CGFloat) { self = width < 900 ? .narrow : width < 1100 ? .medium : .wide }

    /// Side by side, or under each other in a narrow window.
    func row(alignment: VerticalAlignment = .top, spacing: CGFloat, stacked: CGFloat = 26, @ViewBuilder _ content: () -> some View) -> some View {
        let layout = self == .narrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: stacked)) : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        return layout { content() }
    }
    /// The column at the right of Today, Week and Plan.
    var side: CGFloat { self == .wide ? 290 : 256 }
}

/// Hides the system title bar and moves the close, minimise and zoom buttons inside the rounded panel in the window's corner, as drawn on the canvas.
/// AppKit puts the buttons back whenever it lays out the title bar, so this follows every window update.
struct WindowButtonsInset: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Mover() }
    func updateNSView(_ v: NSView, context: Context) {}

    final class Mover: NSView {
        private static let centre = CGPoint(x: 28, y: 27), step: CGFloat = 20
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            for n in [NSWindow.didUpdateNotification, NSWindow.didResizeNotification, NSWindow.didExitFullScreenNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(place), name: n, object: window)
            }
            hideBar()
            place()
            // Once more when SwiftUI has finished setting up the window.
            DispatchQueue.main.async { [weak self] in self?.place() }
        }
        private func hideBar() {
            guard let window else { return }
            if !window.styleMask.contains(.fullSizeContentView) { window.styleMask.insert(.fullSizeContentView) }
            if !window.titlebarAppearsTransparent { window.titlebarAppearsTransparent = true }
            if window.titleVisibility != .hidden { window.titleVisibility = .hidden }
            if window.titlebarSeparatorStyle != .none { window.titlebarSeparatorStyle = .none }
        }
        private weak var followed: NSView?
        /// AppKit resets the bar's height in its own layout, without a window update.
        private func follow(_ box: NSView) {
            guard followed !== box else { return }
            if let old = followed { NotificationCenter.default.removeObserver(self, name: NSView.frameDidChangeNotification, object: old) }
            followed = box
            box.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(place), name: NSView.frameDidChangeNotification, object: box)
        }
        @objc private func place() {
            hideBar()
            guard let window, !window.styleMask.contains(.fullScreen),
                  let bar = window.standardWindowButton(.closeButton)?.superview, let box = bar.superview, let frame = box.superview else { return }
            follow(box)
            // The title bar must reach down to the buttons, or their lower half would not take clicks.
            let height = Self.centre.y * 2
            if abs(box.frame.height - height) > 0.5 || abs(box.frame.maxY - frame.bounds.maxY) > 0.5 {
                box.frame = NSRect(x: 0, y: frame.bounds.maxY - height, width: frame.bounds.width, height: height)
            }
            for (i, kind) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
                guard let b = window.standardWindowButton(kind) else { continue }
                let fromTop = Self.centre.y - b.frame.height / 2
                let p = NSPoint(x: Self.centre.x + CGFloat(i) * Self.step - b.frame.width / 2, y: bar.isFlipped ? fromTop : bar.bounds.height - fromTop - b.frame.height)
                if hypot(b.frame.minX - p.x, b.frame.minY - p.y) > 0.5 { b.setFrameOrigin(p) }
            }
        }
    }
}

struct WindowBackdrop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: SceneMood?

    var body: some View {
        let wanted = model.sceneMood(dark: scheme == .dark)
        ZStack {
            FB.Ink.paperSunk
            if let mood = shown ?? wanted, wanted != nil { StillScene(mood: mood).id(mood).transition(.opacity) }
        }
        .onAppear { shown = wanted }
        .onChange(of: wanted) { old, new in
            // Dark mode and the setting are the user's own act, so they change at once.
            let byClock = old != nil && new != nil && scheme == .light && model.settings.scene == .clock
            if byClock && reduceMotion { return }
            withAnimation(byClock ? .easeInOut(duration: 2) : nil) { shown = new }
        }
        .ignoresSafeArea()
    }
}
