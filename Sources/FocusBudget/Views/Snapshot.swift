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
            if i % 4 == 0 { v.worn = Set(Shop.items.map(\.id)) } else if i % 2 == 0 || i < 5 { v.worn = ["headphones"] }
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
        model.settings.productiveMode = false
        await measure("guided break with wind, birds and fish", BreakView(), CGSize(width: 400, height: 600))
        model.breakSession = nil
    }

    /// `--only=rests`: a movement in the activity corner plays twice, rests, and plays again when pointed at. About 20 seconds.
    private static func rests(_ model: AppModel) async {
        CrewNSView.pretendInFront = true
        let v = CrewNSView(frame: CGRect(x: 0, y: 0, width: 170, height: 170))
        let w = NSPanel(contentRect: v.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.contentView = v; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.orderFrontRegardless()
        for g in [CrewGesture.stretch, .walk] {
            v.plays = 2; v.act = .gesture(g)
            let began = CACurrentMediaTime()
            while !v.hasPlayedOut, CACurrentMediaTime() - began < 20 { try? await Task.sleep(for: .milliseconds(50)) }
            print(String(format: "%@ rests after %.1f s", g.rawValue, CACurrentMediaTime() - began))
            v.playAgain()
            print("\(g.rawValue) plays again: \(!v.hasPlayedOut)")
        }
        w.orderOut(nil)
    }

    /// `--only=play`: clicks, strokes, carries, shakes and drops the character in a window and on the desktop. About 45 seconds.
    private static func play(_ model: AppModel, _ dir: String) async {
        SceneNSView.pretendInFront = true; CrewNSView.pretendInFront = true; CrewController.testing = true
        var n = 0
        func photo(_ v: NSView, _ name: String) {
            v.layoutSubtreeIfNeeded(); v.displayIfNeeded(); CATransaction.flush()
            guard let c = CGContext(data: nil, width: Int(v.bounds.width) * 2, height: Int(v.bounds.height) * 2, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return }
            c.setFillColor(gray: 0.7, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
            if v.isFlipped { c.translateBy(x: 0, y: CGFloat(c.height)); c.scaleBy(x: 2, y: -2) } else { c.scaleBy(x: 2, y: 2) }
            v.layer?.render(in: c)
            n += 1
            if let i = c.makeImage() { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: String(format: "%@/play-%02d-%@.png", dir, n, name))) }
        }
        func run(_ c: CrewNSView, _ seconds: Double) async {
            let end = CACurrentMediaTime() + seconds
            while CACurrentMediaTime() < end { c.tick(at: CACurrentMediaTime()); try? await Task.sleep(for: .milliseconds(30)) }
        }
        func find<T: NSView>(_ t: T.Type, _ v: NSView) -> T? { (v as? T) ?? v.subviews.lazy.compactMap { find(t, $0) }.first }
        func shake(_ v: TouchCrewView, _ p: NSPoint) async { for i in 0..<16 { v.carried(to: NSPoint(x: p.x + (i % 2 == 0 ? 30 : -30), y: p.y), dx: i % 2 == 0 ? 60 : -60); await run(v, 0.06) } }

        // In a window
        let size = CGSize(width: 400, height: 300)
        let host = NSHostingController(rootView: CrewStage(act: .gesture(.stand), figure: 170, x: 0.68, pierWidth: 170, pierHeight: 60, pierShows: 60).frame(width: size.width, height: size.height).environment(model).themed(model))
        let w = NSPanel(contentRect: CGRect(origin: CGPoint(x: 260, y: 260), size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.contentViewController = host; w.isReleasedWhenClosed = false; w.hidesOnDeactivate = false; w.setContentSize(size); w.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(500))
        guard let v = find(StageCrewNSView.self, host.view) else { print("play: no character in the window"); return }
        func grip() -> NSPoint { w.convertPoint(toScreen: v.convert(CGPoint(x: v.figureRect.minX + 170 * 0.6, y: v.figureRect.minY + 170 * 0.07), to: nil)) }
        let start = grip()
        // The focus ring belongs to the keyboard: not when the window opens, but after an arrow key.
        w.makeFirstResponder(v); let opened = v.focusRingType == .none
        if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 123) { v.keyDown(with: e) }
        print("focus ring hidden when it opens: \(opened), shown after an arrow key: \(v.focusRingType == .default)"); await run(v, 1); w.makeFirstResponder(nil)
        v.poked(); await run(v, 0.5); photo(host.view, "click")
        for _ in 0..<3 { v.poked() }; await run(v, 0.6); photo(host.view, "four-clicks")
        for i in 0..<8 { v.stroked(i % 2 == 0 ? 4 : -4) }; await run(v, 0.6); photo(host.view, "stroke")
        _ = v.lifted()
        for i in 0..<20 { v.carried(to: NSPoint(x: start.x - Double(i) * 7, y: start.y + min(40, Double(i) * 5)), dx: -7); await run(v, 0.03) }
        photo(host.view, "carry"); await run(v, 1.4); v.carried(to: NSPoint(x: start.x - 133, y: start.y + 40), dx: 0); await run(v, 0.2); photo(host.view, "carry-words")
        v.carried(to: NSPoint(x: start.x - 200, y: start.y + 40), dx: 0); v.dropped(.zero); await run(v, 0.12); photo(host.view, "fall")
        await run(v, 0.75); photo(host.view, "water"); await run(v, 1.9); photo(host.view, "climb"); await run(v, 1); photo(host.view, "wet")
        _ = v.lifted(); await shake(v, start); photo(host.view, "shaken"); v.carried(to: start, dx: 0); v.dropped(.zero); await run(v, 0.8); photo(host.view, "dizzy"); await run(v, 2.4); photo(host.view, "dont-shake")
        for i in 0..<8 { v.stroked(i % 2 == 0 ? 4 : -4) }
        await run(v, 3); model.job = .waiting; await run(v, 0.7); photo(host.view, "job-waiting"); model.job = .done; await run(v, 0.5); photo(host.view, "job-done"); model.job = nil
        w.orderOut(nil)

        // On the desktop, over a window of this app
        let area = NSScreen.main!.visibleFrame, board = NSWindow(contentRect: CGRect(x: area.midX - 300, y: area.minY + 150, width: 600, height: 330), styleMask: [.titled], backing: .buffered, defer: false)
        board.isReleasedWhenClosed = false; board.orderFrontRegardless()
        model.update { $0.crewRange = .perch; $0.crewSize = 128; $0.onboardingDone = true }
        model.crew?.refresh(); try? await Task.sleep(for: .milliseconds(500))
        guard let d = NSApp.windows.compactMap({ $0.contentView as? TouchCrewView }).first, let p = d.window else { print("play: no character on the desktop"); board.orderOut(nil); return }
        func words() -> String { NSApp.windows.filter { $0 is NSPanel && $0.isVisible && $0.alphaValue > 0 && $0 !== p && $0 !== w && $0.contentView is NSView && $0.frame.width < 330 }.map { "a tag \(Int($0.frame.width)) x \(Int($0.frame.height))" }.joined(separator: ", ") }
        func report(_ step: String) { let r = d.convert(d.figureRect, to: nil), o = p.convertPoint(toScreen: r.origin); print("desktop \(step): feet at \(Int(o.x + r.width / 2)), \(Int(o.y + r.height * (1 - CrewArt.floor / CrewArt.frame.height))), \(d.act), sits: \(d.seated), \(words())"); photo(d, "desk-\(step)") }
        print("floor \(Int(area.minY)), window edge \(Int(board.frame.maxY)), window from \(Int(board.frame.minX)) to \(Int(board.frame.maxX))")
        /// Its feet must stay where they are, on every size.
        func resize(_ step: String) async { for n in [64, 200, 128] { model.update { $0.crewSize = n }; await run(d, 0.3); report("\(step)-\(n)") } }
        report("start"); await resize("standing")
        d.poked(); await run(d, 0.6); report("click")
        func drop(_ step: String, _ to: NSPoint, _ v: CGVector = .zero, shaking: Bool = false, wait: Double = 1.4) async {
            guard d.lifted() else { print("desktop \(step): could not be lifted"); return }
            d.carried(to: to, dx: 0); await run(d, 0.3)
            if shaking { await shake(d, to) }
            report(step + "-held"); d.dropped(v); await run(d, wait); report(step)
        }
        await drop("window", NSPoint(x: board.frame.midX, y: board.frame.maxY + 160))
        await run(d, 2.2); model.crew?.refresh(); await run(d, 0.4); report("sitting"); await resize("sitting")
        await drop("chart", NSPoint(x: board.frame.midX, y: board.frame.midY + 100), wait: 0.6); await run(d, 2.2); report("after-chart")
        await drop("floor", NSPoint(x: area.minX + area.width * 0.12, y: area.minY + 220))
        await drop("home", NSPoint(x: area.minX + area.width * 0.12, y: area.minY + 220))
        await drop("thrown", NSPoint(x: area.minX + area.width * 0.12, y: area.minY + 300), CGVector(dx: 420, dy: 300))
        await drop("dizzy", NSPoint(x: area.minX + area.width * 0.2, y: area.minY + 220), shaking: true)
        model.crew?.say(CrewLines.drift(minutes: 11, app: "Xcode", tone: .neutral, now: model.now)); await run(d, 0.3)
        let faded = NSApp.windows.filter { $0 is NSPanel && $0.isVisible && $0.alphaValue == 0 }
        print("faded panels still open: \(faded.count), known to the window server: \(faded.filter { (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(max(0, $0.windowNumber))) as? [[String: Any]])?.first?[kCGWindowIsOnscreen as String] as? Bool == true }.count)")
        // On its way in: a click makes it say it at once.
        print("walking in, no words yet: \(words().isEmpty)"); d.poked(); await run(d, 0.5); report("reminder-clicked")
        d.poked(); await run(d, 0.3); report("reminder-clicked-again")
        await drop("reminder-carried", NSPoint(x: area.minX + area.width * 0.3, y: area.minY + 240))
        // Caught on its way in, carried and dropped: the words come after it lands. Then an answer sends it away.
        for range in [CrewRange.perch, .errands] {
            model.update { $0.crewRange = range }
            model.crew?.say(CrewLines.drift(minutes: 11, app: "Xcode", tone: .neutral, now: model.now)); await run(d, 0.3)
            await drop("caught-\(range.rawValue)", NSPoint(x: area.minX + area.width * 0.4, y: area.minY + 240))
            model.crew?.hideAll(); await run(d, 0.3)
            if range == .errands { await drop("caught-leaving", NSPoint(x: area.minX + area.width * 0.5, y: area.minY + 240)); await run(d, 6); model.crew?.refresh(); print("left after being played with: \(!p.isVisible)") }
        }
        board.orderOut(nil)
    }

    /// `--only=moves`: walks, jumps and sits on the real desktop, over a window of this app. About 70 seconds. A click or a moved window meanwhile shows in the report.
    private static func moves(_ model: AppModel, _ dir: String) async {
        CrewController.testing = true
        let area = NSScreen.main!.visibleFrame, board = NSWindow(contentRect: CGRect(x: area.midX - 300, y: area.minY + 150, width: 600, height: 330), styleMask: [.titled], backing: .buffered, defer: false)
        board.isReleasedWhenClosed = false; board.orderFrontRegardless()
        model.update { $0.crewOn = true; $0.crewRange = .perch; $0.crewSize = 128; $0.crewPace = .often; $0.onboardingDone = true }
        model.crew?.refresh(); try? await Task.sleep(for: .seconds(1))
        guard let crew = model.crew as? CrewController, let d = NSApp.windows.compactMap({ $0.contentView as? TouchCrewView }).first, let p = d.window else { print("moves: no character"); return }
        var n = 0
        func feet() -> CGPoint { let r = d.convert(d.figureRect, to: nil), o = p.convertPoint(toScreen: r.origin); return CGPoint(x: o.x + r.width / 2, y: o.y + r.height * (1 - CrewArt.floor / CrewArt.frame.height) + (d.seated ? r.height * 38 / CrewArt.frame.height : 0)) }
        func edge() -> String {
            let f = feet()
            if abs(f.y - area.minY) < 3 { return "the bottom" }
            return DeskSurfaces.windows().contains { abs($0.frame.maxY - f.y) < 3 && f.x >= $0.frame.minX && f.x <= $0.frame.maxX } ? "a window" : "NOTHING"
        }
        func photo(_ s: String) {
            guard let rep = d.bitmapImageRepForCachingDisplay(in: d.bounds), let g = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else { return }
            n += 1
            g.setFillColor(gray: 0.8, alpha: 1); g.fill(d.bounds)
            g.translateBy(x: 0, y: d.bounds.height); g.scaleBy(x: 1, y: -1)
            (d.layer?.presentation() ?? d.layer)?.render(in: g)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: String(format: "%@/moves-%02d-%@.png", dir, n, s)))
        }
        func report(_ s: String) { let f = feet(); print("moves \(s): at \(Int(f.x)), \(Int(f.y)) on \(edge()), \(d.act), sits \(d.seated), laptop \(d.laptop); own window \(NSStringFromRect(board.frame)) \(DeskSurfaces.windows().firstIndex { $0.id == CGWindowID(board.windowNumber) }.map { "number \($0 + 1) from the front" } ?? "missing"), last click \(Int(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown))) s ago"); photo(s) }
        /// Until it has arrived and said its line.
        func ask(_ w: CrewWish, _ name: String) async {
            crew.go(w)
            var crouched = false, flew = false, walked = false
            for i in 0..<400 {
                try? await Task.sleep(for: .milliseconds(50))
                if d.crouch != nil, !crouched { crouched = true; photo(name + "-crouch") }
                if d.airborne, !flew { flew = true; photo(name + "-air") }
                if d.gliding { walked = true }
                if i > 20, d.crouch == nil, !d.airborne, !d.gliding, d.act != .gesture(.walk), NSApp.windows.contains(where: { $0 is NSPanel && $0.isVisible && $0.alphaValue > 0.9 && $0 !== p }) { break }
            }
            print("  walked \(walked), crouched \(crouched), jumped \(flew)")
            report(name); try? await Task.sleep(for: .seconds(2.7))
        }
        report("start")
        await ask(.work, "work"); report("typing")
        for i in CrewIdle.allCases { crew.play(i); try? await Task.sleep(for: .seconds(i == .tea ? 2.9 : 1.9)); report("lap-\(i.rawValue)"); try? await Task.sleep(for: .seconds(max(0.3, i.seconds - 1.4))) }
        let c = cpu(); try? await Task.sleep(for: .seconds(5)); print(String(format: "moves typing: %.1f%% of one core", (cpu() - c) / 5 * 100))
        await ask(.sit, "sit")
        let e = cpu(); try? await Task.sleep(for: .seconds(6)); print(String(format: "moves legs swinging: %.1f%% of one core", (cpu() - e) / 6 * 100))
        for i in 1...2 { await ask(.elsewhere, "elsewhere-\(i)") }
        await ask(.come, "come"); print("  cursor at \(Int(NSEvent.mouseLocation.x)), \(Int(NSEvent.mouseLocation.y))")
        // Interrupted on its way: it must not slide back or hang in the air.
        for _ in 0..<4 {
            crew.go(.elsewhere)
            for _ in 0..<60 where !d.gliding { try? await Task.sleep(for: .milliseconds(20)) }
            guard d.gliding else { try? await Task.sleep(for: .seconds(4)); continue }
            try? await Task.sleep(for: .seconds(0.4))
            let was = feet(), on = edge(); crew.openCommands(); try? await Task.sleep(for: .seconds(0.4)); crew.openCommands()
            try? await Task.sleep(for: .seconds(1.6)); print("  stopped walking on \(on) at \(Int(was.x)), then at \(Int(feet().x))"); report("interrupted")
            break
        }
        board.orderOut(nil); try? await Task.sleep(for: .seconds(3)); report("window-gone")
    }

    /// `--only=commands`: types to the character on the desktop, takes commands back, and tucks it away. About 30 seconds.
    private static func commands(_ model: AppModel, _ dir: String) async {
        CrewController.testing = true
        var n = 0
        let front = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none" }, before = front()
        func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        /// Every panel of this app near the character, as they lie on the screen.
        func photo(_ name: String) {
            let panels = NSApp.windows.filter { $0 is NSPanel && $0.isVisible && $0.alphaValue > 0.5 }
            guard let c = panels.first(where: { $0.contentView is CrewNSView })?.frame ?? panels.first?.frame else { print("commands \(name): nothing on screen"); return }
            let area = NSRect(x: c.midX - 380, y: c.minY - 20, width: 760, height: 420)
            guard let g = CGContext(data: nil, width: 1520, height: 840, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return }
            g.setFillColor(gray: 0.75, alpha: 1); g.fill(CGRect(x: 0, y: 0, width: 1520, height: 840)); g.scaleBy(x: 2, y: 2)
            // The edge of the display
            if let s = NSScreen.main?.frame { g.setFillColor(gray: 0.4, alpha: 1); g.fill(CGRect(x: s.maxX - area.minX, y: 0, width: 760, height: 420)); g.fill(CGRect(x: s.minX - area.minX - 760, y: 0, width: 760, height: 420)) }
            for p in panels {
                guard let v = p.contentView else { continue }
                g.saveGState(); g.translateBy(x: p.frame.minX - area.minX, y: p.frame.minY - area.minY)
                if v is CrewNSView { v.displayIfNeeded(); g.translateBy(x: 0, y: v.bounds.height); g.scaleBy(x: 1, y: -1); v.layer?.render(in: g) }
                else if let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: rep); if let i = rep.cgImage { g.draw(i, in: v.bounds) } }
                g.restoreGState()
            }
            n += 1
            if let i = g.makeImage() { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: String(format: "%@/commands-%02d-%@.png", dir, n, name))) }
        }
        var field: KeyPanel? { NSApp.windows.compactMap { $0 as? KeyPanel }.first { $0.isVisible } }
        func key(_ code: UInt16, _ s: String = "") {
            guard let p = field, let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: p.windowNumber, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code) else { return }
            p.sendEvent(e)
        }
        func type(_ s: String) { for c in s { key(0, String(c)) } }
        func ask(_ s: String, _ name: String) async {
            if field == nil { model.crew?.openCommands(); await wait(0.35) }
            type(s); await wait(0.2); photo(name + "-typed"); key(36, "\r"); await wait(0.35); photo(name)
        }

        model.update { $0.crewOn = true; $0.crewRange = .perch; $0.crewSize = 128; $0.onboardingDone = true }
        await wait(0.6); photo("switched-on")
        model.crew?.openCommands(); await wait(0.35); photo("field")
        print("takes the keyboard: \(field?.isKeyWindow == true), typing goes to a text field: \(field?.firstResponder is NSTextView), app in front unchanged: \(front() == before)")
        photo("first-row"); key(125); key(125); await wait(0.1); photo("third-row")
        key(53); await wait(0.2); print("closed by Esc: \(field == nil)")
        await ask("gym for 2 hours", "gym")
        print("block: \(model.activeBlock?.name ?? "none") \(model.activeBlock?.plannedMin ?? 0)")
        await wait(6.2); model.crew?.refresh(); await wait(0.2); photo("time")
        await ask("asdf", "unknown"); print("still open after nonsense: \(field != nil)"); key(53); await wait(0.1)
        await ask("10 more minutes", "more"); print("budget before the answer: \(model.budgetMinToday)")
        await ask("add call the bank", "task"); print("list: \(model.focusList.count)")
        // Tucked away on both sides
        guard let d = NSApp.windows.compactMap({ $0.contentView as? TouchCrewView }).first(where: { $0.window?.isVisible == true }), let s = NSScreen.main?.frame else { print("commands: no character"); return }
        for (name, x) in [("right", s.maxX - 4), ("left", s.minX + 4)] {
            guard d.lifted() else { print("could not be lifted"); continue }
            d.carried(to: NSPoint(x: x, y: s.minY + 240), dx: 0); await wait(0.2); d.dropped(.zero); await wait(0.8); photo("tucked-" + name)
        }
        await ask("how much is left", "tucked-answer")
        model.crew?.hideAll(); model.update { $0.crewRange = .off }; await wait(1)
        print("gone after switching off: \(d.window?.isVisible != true), app in front unchanged: \(front() == before)")
    }

    /// `--only=permission`: another app comes to the front while a permission is asked for, as it does when the macOS dialog closes.
    /// The window must come back. About six seconds; the app behind this one is in front for a moment and needs an open window. A click elsewhere meanwhile spoils it. No real permission is asked for.
    private static func permission(_ openDashboard: () -> Void) async {
        NSApp.setActivationPolicy(.accessory)
        NSApp.activate(ignoringOtherApps: true); openDashboard()
        try? await Task.sleep(for: .seconds(1))
        let own = ProcessInfo.processInfo.processIdentifier
        func otherApp() async -> Bool {
            DeskSurfaces.windows().first { $0.pid != own }.flatMap { NSRunningApplication(processIdentifier: $0.pid) }?.activate()
            try? await Task.sleep(for: .seconds(1)); return true
        }
        func report(_ step: String) { print("permission \(step): app active \(NSApp.isActive), its window is the front one: \(DeskSurfaces.windows().first?.pid == own), key window: \(NSApp.keyWindow != nil), in front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "none"), last click \(Int(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown))) s ago") }
        report("before")
        _ = await otherApp(); report("without bringing it back")
        NSApp.activate(ignoringOtherApps: true); try? await Task.sleep(for: .milliseconds(600)); report("asking")
        _ = await PermissionAsk.run { await otherApp() }
        try? await Task.sleep(for: .milliseconds(1800)); report("after the answer")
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
        let messages = [CrewLines.drift(minutes: 11, app: "Xcode", tone: .neutral, now: now), CrewLines.usedUp(budget: 60, task: "Draft Q4 proposal", extensions: 2, temperament: .calm, now: now), CrewLines.meeting(title: "Design review", start: "16:00", now: now), CrewLines.windowEnd(now: now)]
        shot("reminders", 460, 780, VStack(alignment: .leading, spacing: 24) {
            ForEach(messages) { m in HStack(alignment: .top, spacing: 0) { CrewView(act: .gesture(m.kind.gesture)).frame(width: 128, height: 128); PaperTag(message: m, pointsLeft: true) } }
            PlainCard(message: messages[0], answer: { _ in }, close: {})
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: 0x6B5550)))
        shot("gestures", 1050, 860, LazyVGrid(columns: Array(repeating: GridItem(.fixed(170)), count: 6)) {
            ForEach(CrewGesture.allCases, id: \.self) { g in VStack(spacing: 0) { CrewView(act: .gesture(g), look: CrewMember.allCases[abs(g.rawValue.count) % 4].look, still: true).frame(width: 170, height: 185); Text(g.rawValue) } }
        }.background(Color(hex: 0x9FB0A8)))
        shot("feelings", 1200, 430, LazyVGrid(columns: Array(repeating: GridItem(.fixed(165)), count: 7)) {
            ForEach(Array(CrewFeeling.allCases.enumerated()), id: \.offset) { i, f in VStack(spacing: 0) { CrewView(act: .feeling(f), look: CrewMember.allCases[i % 4].look, still: true).frame(width: 165, height: 185); Text(f.words) } }
        }.background(Color(hex: 0x9FB0A8)))
        shot("journey-off", 836, 700, JourneyOffer().background(FB.Ink.paper))
        shot("make-character", 880, 640, MakeCharacterView {})
        shot("pro", 440, 600, ProSheet())
        for c in [ShopCategory.ribbonTexture, .appIcon] { shot("shop-\(c)", 836, 760, JourneyView(category: c)) }
        shot("sheet-export", 440, 330, ExportSheet { _ in }); shot("sheet-idle-apps", 440, 460, IdleAppsSheet())
        if filter?.contains("shop") == true {
            let d = model.dayCal.interval(containing: model.now)
            let day: [RibbonSegment] = Aggregator.ribbon(model.liveSlices)
            for i in Shop.items where i.category == .ribbonTexture {
                shot("shop-day-\(i.id)", 700, 110, DayStrip(segments: day, start: day.first?.start ?? d.start, end: day.last?.end ?? d.end, label: "").padding(12).background(FB.Ink.paper).onAppear { model.inventory = [i.id: "ribbon"] })
            }
            for i in Shop.items where i.category == .appIcon { if let p = DockIcon.image(i.id, side: 512, margin: 0.098) { try? NSBitmapImageRep(cgImage: p).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/shopicon-\(i.id).png")) } }
        }
        for t in SettingsTab.allCases { shots.append(Shot(name: "settings-\(t.rawValue)", size: CGSize(width: 780, height: 720), view: AnyView(SettingsView(ownWindow: true).environment(model).themed(model).onAppear { model.settingsTab = t }), titled: true)) }
        shots.append(Shot(name: "settings-crew-large", size: CGSize(width: 780, height: 720), view: AnyView(SettingsView(ownWindow: true).environment(model).themed(model).onAppear { model.settingsTab = .crew; model.update { $0.crewRange = .perch; $0.crewSize = AppSettings.crewSizes.upperBound } }), titled: true))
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
        if filter?.contains("wallpapers") == true { for m in SceneMood.allCases { print("wallpaper \(m.rawValue): \(WallpaperRow.write(m, to: URL(fileURLWithPath: "\(dir)/wallpaper-\(m.rawValue).jpg")))") } }
        if filter?.contains("layers") == true {
            for (mood, size) in [(SceneMood.day, CGSize(width: 400, height: 600)), (.night, CGSize(width: 364, height: 196))] {
                let v = SceneNSView(mood: mood, focus: CGPoint(x: 0.5, y: 0.5), zones: [.init(x: 0.2...0.8, y: 0.8...0.9)])
                v.frame = CGRect(origin: .zero, size: size)
                let c = v.compare(), t = v.timeFrame()
                print(String(format: "scene %.0f x %.0f: %.2f ms a frame as layers, %.2f ms drawn", size.width, size.height, t.layers, t.drawing))
                for (n, i) in [("layers", c.layers), ("drawing", c.drawing)] { if let i { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/scene-\(mood.rawValue)-\(n).png")) } }
            }
        }
        if filter?.contains("rests") == true { await rests(model) }
        if filter?.contains("cost") == true { await cost(model) }
        if filter?.contains("permission") == true { await permission(openDashboard) }
        if filter?.contains("commands") == true { await commands(model, dir) }
        if filter?.contains("play") == true { await play(model, dir) }
        if filter?.contains("moves") == true { await moves(model, dir) }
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

