import SwiftUI
import AppKit
import FBCore

/// `--snapshot=<dir>`: renders the real windows to PNG files and quits. Used to review screens against the design canvas
/// without screen-recording permission, since an app can always draw its own windows.
@MainActor
enum Snapshotter {
    struct Shot { var name: String; var size: CGSize; var dark = false; var view: AnyView; var titled = false; var section: DashboardSection? }

    static func run(model: AppModel, dir: String) async {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let filter = CommandLine.arguments.first { $0.hasPrefix("--only=") }.map { String($0.dropFirst(7)).split(separator: ",").map(String.init) }
        var shots: [Shot] = []
        func dash(_ s: DashboardSection, dark: Bool = false, name: String? = nil) -> Shot {
            Shot(name: name ?? "dashboard-\(s.rawValue)\(dark ? "-dark" : "")", size: CGSize(width: 1120, height: 760), dark: dark,
                 view: AnyView(DashboardView().environment(model)), titled: true, section: s)
        }
        shots.append(dash(.today)); shots.append(dash(.today, dark: true))
        for s in [DashboardSection.week, .month, .plan, .apps, .blocks, .journey, .settings] { shots.append(dash(s)) }
        shots.append(Shot(name: "popover", size: CGSize(width: 320, height: 640), view: AnyView(PopoverView().environment(model).background(Color(nsColor: .windowBackgroundColor)))))
        shots.append(Shot(name: "popover-dark", size: CGSize(width: 320, height: 640), dark: true, view: AnyView(PopoverView().environment(model).background(Color(nsColor: .windowBackgroundColor)))))
        shots.append(Shot(name: "nudges", size: CGSize(width: 420, height: 620), view: AnyView(
            VStack(alignment: .leading, spacing: 32) {
                NudgeBannerView(kind: .drift(minutesLeft: 11))
                ReminderCardView()
                NudgeBannerView(kind: .meeting(title: "Design review", minutes: 10))
            }.padding(30).environment(model).background(Color(hex: 0xE9E9EE)))))
        for p in 0..<8 {
            shots.append(Shot(name: "onboarding-\(p + 1)", size: CGSize(width: 640, height: 560), view: AnyView(OnboardingView(startPage: p).environment(model).background(Color(nsColor: .windowBackgroundColor)))))
        }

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
            window.orderFrontRegardless()
            try? await Task.sleep(for: .milliseconds(1200))
            if let frame = window.contentView?.superview ?? window.contentView, let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
                frame.cacheDisplay(in: frame.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: "\(dir)/\(shot.name).png"))
                }
            }
            window.orderOut(nil)
            window.contentViewController = nil
        }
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
