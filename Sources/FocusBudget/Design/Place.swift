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
