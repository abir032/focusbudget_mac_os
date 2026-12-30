import SwiftUI
import AppKit
import FBCore

/// `--snapshot=<dir>`: renders the real windows to PNG files and quits. Used to review screens against the design canvas
/// without screen-recording permission, since an app can always draw its own windows.
@MainActor
enum Snapshotter {
    struct Shot { var name: String; var size: CGSize; var dark = false; var view: AnyView; var titled = false; var section: DashboardSection? }

    /// `--only=layers`: every pose as the moving layers show it, compared with the plain drawing.
    private static func layers(_ dir: String) {
        let acts = CrewGesture.allCases.map(CrewAct.gesture) + CrewFeeling.allCases.map(CrewAct.feeling)
        var looks = CrewMember.allCases.map(\.look)
        looks[1].wheelchair = true; looks[2].cane = true; looks[3].prosthesis = true
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 190, height: 190), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        for (i, act) in acts.enumerated() {
            let v = CrewNSView(frame: CGRect(x: 0, y: 0, width: 190, height: 190))
            window.contentView = v
            v.look = looks[i % looks.count]; v.facingRight = i % 5 == 0
            if i % 4 == 0 { v.worn = Set(Shop.items.map(\.id)) }
            // From a still picture to a moving figure, as when it is chosen in a list. Nothing may stay behind.
            v.still = true; v.display(); v.still = false; v.displayIfNeeded()
            let r = v.compare(act)
            print(String(format: "layers %d %@: %.2f%% of pixels differ", i, "\(act)", r.differs * 100))
            if let p = r.picture { try? NSBitmapImageRep(cgImage: p).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: String(format: "%@/layers-%02d.png", dir, i))) }
        }
    }

    private static func cpu() -> Double { var u = rusage(); getrusage(RUSAGE_SELF, &u); return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6 }

    /// `--only=cost`: what the menu bar window and the guided break use, with and without the scene and the character. About 25 seconds.
    private static func cost(_ model: AppModel) async {
        if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { print("The display is off, so nothing moves and these figures mean nothing.") }
        func measure(_ step: String, _ view: some View, _ size: CGSize) async {
            let host = NSHostingController(rootView: view.environment(model).themed(model))
            let p = NSPanel(contentRect: CGRect(origin: CGPoint(x: 200, y: 200), size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.contentViewController = host; p.level = .popUpMenu; p.isReleasedWhenClosed = false; p.hidesOnDeactivate = false
            p.setContentSize(size)
            p.orderFrontRegardless()
            try? await Task.sleep(for: .milliseconds(1500))
            let c = cpu(); try? await Task.sleep(for: .seconds(2.5))
            print(String(format: "%@: %.1f%% of one core", step, (cpu() - c) / 2.5 * 100))
            p.orderOut(nil); p.contentViewController = nil
        }
        SceneNSView.pretendInFront = true; CrewNSView.pretendInFront = true
        let scene = model.settings.scene, size = CGSize(width: 380, height: 660)
        await measure("popover", PopoverView(), size)
        model.settings.scene = .off
        await measure("popover, no scene", PopoverView(), size)
        model.settings.crewOn = false
        await measure("popover, no scene, no character", PopoverView(), size)
        model.settings.scene = scene
        await measure("popover, no character", PopoverView(), size)
        model.settings.crewOn = true
        model.breakSession = BreakSession(.stretch, wheelchair: false)
        await measure("guided break", BreakView(), CGSize(width: 400, height: 600))
        model.breakSession = nil
    }

    /// `--only=desk`: one errand on the real desktop, about ten seconds. Saves each panel and prints where it stood.
    private static func desk(_ model: AppModel, _ dir: String) async {
        let m = CrewLines.drift(minutes: 11, app: "Xcode", tone: .neutral, now: model.now)
        func report(_ step: String) {
            let panels = NSApp.windows.filter { $0 is NSPanel && $0.isVisible && $0.alphaValue > 0 }
            if let c = panels.compactMap({ $0.contentView as? CrewNSView }).first, let p = c.window { print("\(step): the figure is at x \(Int(p.frame.minX + c.glideX))") }
            print("\(step): \(panels.count) panels \(panels.map { NSStringFromRect($0.frame) })")
            for (i, p) in panels.enumerated() {
                guard let v = p.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
                if v is CrewNSView, let g = NSGraphicsContext(bitmapImageRep: rep)?.cgContext, let shown = v.layer?.presentation() {
                    // The layers as they are on screen at this moment, in the middle of their animations.
                    g.translateBy(x: 0, y: v.bounds.height); g.scaleBy(x: 1, y: -1)
                    shown.render(in: g)
                } else { v.cacheDisplay(in: v.bounds, to: rep) }
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/desk-\(step)-\(i).png"))
            }
        }
        func measure(_ step: String, _ seconds: Double) async {
            let c = cpu(); try? await Task.sleep(for: .seconds(seconds))
            print(String(format: "%@: %.1f%% of one core", step, (cpu() - c) / seconds * 100))
        }
        await measure("no character", 3)
        model.crew?.say(m)
        await measure("arriving", 0.8); await measure("walking", 1.2); report("walking")
        await measure("telling", 2); report("telling"); await measure("standing", 5)
        model.crew?.hideAll()
        try? await Task.sleep(for: .milliseconds(3500)); report("gone")
    }

    /// `--only=real`: the app's own dashboard and Settings windows, opened as a person opens them. The other shots use stand-in windows.
    private static func real(_ model: AppModel, _ dir: String, _ openDashboard: @escaping () -> Void, _ openSettings: @escaping () -> Void) async {
        NSApp.activate(ignoringOtherApps: true)
        for (name, open) in [("dashboard", openDashboard), ("settings", openSettings)] {
            let before = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
            open()
            try? await Task.sleep(for: .milliseconds(1500))
            guard let w = NSApp.windows.first(where: { $0.isVisible && !before.contains(ObjectIdentifier($0)) && $0.styleMask.contains(.titled) }), let frame = w.contentView?.superview else { print("real-\(name): no window"); continue }
            let close = w.standardWindowButton(.closeButton).map { frame.convert(CGPoint(x: $0.frame.midX, y: $0.frame.midY), from: $0.superview) } ?? .zero
            print("real-\(name): \(Int(frame.bounds.width)) x \(Int(frame.bounds.height)), content \(Int(w.contentView!.bounds.height)) high, close button at \(Int(close.x)), \(Int(frame.bounds.height - close.y)), takes clicks: \(frame.hitTest(close) is NSButton), title \(w.titleVisibility == .hidden ? "hidden" : "shown"), bar see-through: \(w.titlebarAppearsTransparent)")
            for look in ["light", "dark"] {
                model.settings.appearance = look == "dark" ? .dark : .light
                try? await Task.sleep(for: .milliseconds(700))
                if look == "dark" { w.setContentSize(NSSize(width: 820, height: 720)); try? await Task.sleep(for: .milliseconds(300)) }
                let now = w.standardWindowButton(.closeButton).map { frame.convert(CGPoint(x: $0.frame.midX, y: $0.frame.midY), from: $0.superview) } ?? .zero
                print("  \(look): close button at \(Int(now.x)), \(Int(frame.bounds.height - now.y))")
                guard let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { continue }
                frame.cacheDisplay(in: frame.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/real-\(name)-\(look).png"))
            }
        }
    }

    static func run(model: AppModel, dir: String, openDashboard: @escaping () -> Void = {}, openSettings: @escaping () -> Void = {}) async {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let filter = CommandLine.arguments.first { $0.hasPrefix("--only=") }.map { String($0.dropFirst(7)).split(separator: ",").map(String.init) }
        var shots: [Shot] = []
        func dash(_ s: DashboardSection, dark: Bool = false, name: String? = nil) -> Shot {
            Shot(name: name ?? "dashboard-\(s.rawValue)\(dark ? "-dark" : "")", size: CGSize(width: width, height: 760), dark: dark,
                 view: AnyView(DashboardView().environment(model)), titled: true, section: s)
        }
        // `--width=780` renders the main window at another width.
        let width = CommandLine.arguments.first { $0.hasPrefix("--width=") }.flatMap { Double($0.dropFirst(8)) } ?? 1120
        shots.append(dash(.today)); shots.append(dash(.today, dark: true))
        for s in [DashboardSection.week, .month, .plan, .apps, .blocks, .journey, .settings] { shots.append(dash(s)) }
        func shot(_ name: String, _ w: CGFloat, _ h: CGFloat, dark: Bool = false, _ v: some View) { shots.append(Shot(name: name, size: CGSize(width: w, height: h), dark: dark, view: AnyView(v.environment(model).themed(model)))) }
        shot("popover", 380, 660, PopoverView()); shot("popover-dark", 380, 660, dark: true, PopoverView())
        shot("start-block", 380, 520, StartBlockView {})
        shot("away", 560, 304, AwayPanel(prompt: AwayPrompt(start: model.now.addingTimeInterval(-3900), end: model.now)))
        let now = model.now
        let messages = [CrewLines.drift(minutes: 11, app: "Xcode", tone: .neutral, now: now), CrewLines.usedUp(budget: 60, task: "Draft Q4 proposal", extensions: 2, temperament: .calm, now: now), CrewLines.meeting(title: "Design review", start: "16:00", now: now)]
        shot("reminders", 460, 620, VStack(alignment: .leading, spacing: 24) {
            ForEach(messages) { m in HStack(alignment: .top, spacing: 0) { CrewView(act: .gesture(m.kind.gesture)).frame(width: 128, height: 128); PaperTag(message: m, pointsLeft: true) } }
            PlainCard(message: messages[0], answer: { _ in }, close: {})
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: 0x6B5550)))
        shot("gestures", 1050, 640, LazyVGrid(columns: Array(repeating: GridItem(.fixed(170)), count: 6)) {
            ForEach(CrewGesture.allCases, id: \.self) { g in VStack(spacing: 0) { CrewView(act: .gesture(g), look: CrewMember.allCases[abs(g.rawValue.count) % 4].look, still: true).frame(width: 170, height: 185); Text(g.rawValue) } }
        }.background(Color(hex: 0x9FB0A8)))
        shot("feelings", 1200, 430, LazyVGrid(columns: Array(repeating: GridItem(.fixed(165)), count: 7)) {
            ForEach(Array(CrewFeeling.allCases.enumerated()), id: \.offset) { i, f in VStack(spacing: 0) { CrewView(act: .feeling(f), look: CrewMember.allCases[i % 4].look, still: true).frame(width: 165, height: 185); Text(f.words) } }
        }.background(Color(hex: 0x9FB0A8)))
        shot("make-character", 880, 640, MakeCharacterView {})
        shot("pro", 440, 600, ProSheet())
        for t in SettingsTab.allCases { shots.append(Shot(name: "settings-\(t.rawValue)", size: CGSize(width: 780, height: 720), view: AnyView(SettingsView(ownWindow: true).environment(model).themed(model).onAppear { model.settingsTab = t }), titled: true)) }
        for p in 0..<9 { shot("onboarding-\(p + 1)", 720, 630, OnboardingView(startPage: p)) }
        shots.append(Shot(name: "break", size: CGSize(width: 400, height: 600), view: AnyView(BreakView().environment(model).themed(model).onAppear { model.breakSession = BreakSession(.stretch, wheelchair: false) })))

        for shot in shots where filter == nil || filter!.contains(where: { shot.name.contains($0) }) {
            if let s = shot.section { model.dashboardSection = s }
            let host = NSHostingController(rootView: shot.view.frame(width: shot.size.width, height: shot.size.height))
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: shot.size),
                                  styleMask: shot.titled ? [.titled, .closable, .resizable, .fullSizeContentView] : [.borderless],
                                  backing: .buffered, defer: false)
            window.contentViewController = host
            window.setContentSize(shot.size)
            window.appearance = NSAppearance(named: shot.dark ? .darkAqua : .aqua)
            window.isReleasedWhenClosed = false
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.orderFrontRegardless()
            try? await Task.sleep(for: .milliseconds(1200))
            if shot.titled, let frame = window.contentView?.superview {
                let hits = stride(from: 240.0, to: shot.size.width - 40, by: 20).filter { x in
                    frame.hitTest(NSPoint(x: x, y: frame.bounds.height - 32)).map { !$0.isDescendant(of: window.contentView!) } ?? true
                }
                let close = window.standardWindowButton(.closeButton).map { frame.convert(CGPoint(x: $0.frame.midX, y: $0.frame.midY), from: $0.superview) } ?? .zero
                print("\(shot.name): content \(Int(window.contentView!.bounds.width)) wide, close button at \(Int(close.x)), \(Int(frame.bounds.height - close.y)), takes clicks: \(frame.hitTest(close) is NSButton), header points covered by the title bar: \(hits.count)")
            }
            if let frame = window.contentView?.superview ?? window.contentView, let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
                frame.cacheDisplay(in: frame.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: "\(dir)/\(shot.name).png"))
                }
            }
            window.orderOut(nil)
            window.contentViewController = nil
        }
        if filter?.contains("real") == true { model.settingsTab = .crew; await real(model, dir, openDashboard, openSettings) }
        if filter?.contains("layers") == true { layers(dir) }
        if filter?.contains("layers") == true {
            for (mood, size) in [(SceneMood.day, CGSize(width: 400, height: 600)), (.night, CGSize(width: 364, height: 196))] {
                let v = SceneNSView(mood: mood, focus: CGPoint(x: 0.5, y: 0.5), zones: [.init(x: 0.2...0.8, y: 0.8...0.9)])
                v.frame = CGRect(origin: .zero, size: size)
                let c = v.compare(), t = v.timeFrame()
                print(String(format: "scene %.0f x %.0f: %.2f ms a frame as layers, %.2f ms drawn", size.width, size.height, t.layers, t.drawing))
                for (n, i) in [("layers", c.layers), ("drawing", c.drawing)] { if let i { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/scene-\(mood.rawValue)-\(n).png")) } }
            }
        }
        if filter?.contains("cost") == true { await cost(model) }
        if filter?.contains("desk") == true { await desk(model, dir) }
    }
}

/// `--scene-frames=<dir>`: draws the living place off screen for each light, writes PNG files, prints the drawing cost, and quits.
@MainActor
enum SceneFrames {
    static func run(dir: String) -> Int32 {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        var ok = true
        for (label, size, focus) in [("journey", CGSize(width: 836, height: 230), CGPoint(x: 0.5, y: 0.565)),
                                     ("large", CGSize(width: 1440, height: 900), CGPoint(x: 0.5, y: 0.45))] {
            for mood in SceneMood.allCases {
                guard let picture = ScenePicture(mood: mood, size: size, scale: 2, focus: focus),
                      let ctx = CGContext(data: nil, width: Int(size.width) * 2, height: Int(size.height) * 2, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
                else { print("FAIL \(label) \(mood): no art"); ok = false; continue }
                ctx.translateBy(x: 0, y: size.height * 2); ctx.scaleBy(x: 2, y: -2)
                func save(_ name: String) {
                    guard let img = ctx.makeImage(), let png = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:]) else { return }
                    try? png.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
                }
                SceneRenderer.drawStill(ctx, picture); save("\(label)-\(mood)-still")
                for waterOnly in [true, false] {
                    var life = SceneLife(mood: mood, zones: [.init(x: 0.08...0.92, y: 0.8...0.84)], waterOnly: waterOnly, seed: 3)
                    life.layout(width: size.width, height: size.height, horizon: picture.horizon)
                    var spent = 0.0, saved = false
                    let frames = 150
                    for i in 0..<frames {
                        life.step(1.0 / 30)
                        if i == 60 { life.tap(x: size.width * 0.3, y: size.height * 0.82) }
                        let t = CFAbsoluteTimeGetCurrent()
                        SceneRenderer.draw(ctx, picture, life)
                        ctx.flush()
                        spent += CFAbsoluteTimeGetCurrent() - t
                        if !saved, waterOnly ? i == 100 : (life.fish.map { $0.progress > 0.4 } ?? false) { saved = true; save("\(label)-\(mood)-\(waterOnly ? "water" : "lively")") }
                    }
                    let ms = spent / Double(frames) * 1000
                    print(String(format: "%@ %@ %@: %.2f ms a frame, about %.0f%% of one core at 30 fps", label, mood.rawValue, waterOnly ? "water only" : "lively", ms, ms * 3))
                }
            }
        }
        return ok ? 0 : 1
    }
}

