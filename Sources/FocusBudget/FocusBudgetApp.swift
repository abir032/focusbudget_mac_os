import SwiftUI
import AppKit
import FBCore
import FBStore

@main
struct FocusBudgetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    init() {
        if CommandLine.arguments.contains("--selftest") { exit(MainActor.assumeIsolated { SelfTest.run() }) }
        if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--scene-frames=") }) {
            exit(MainActor.assumeIsolated { SceneFrames.run(dir: String(arg.dropFirst(15))) })
        }
        let m = Self.makeModel()
        _model = State(initialValue: m)
        AppDelegate.model = m
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView().environment(model).themed(model)
        } label: {
            MenuBarLabel().environment(model)
        }
        .menuBarExtraStyle(.window)

        Window("Focus Budget", id: "dashboard") {
            DashboardView().environment(model).themed(model)
        }
        .defaultSize(width: 1120, height: 760)
        .windowStyle(.hiddenTitleBar)
        .defaultLaunchBehavior(.suppressed)

        Window("Welcome to Focus Budget", id: "onboarding") {
            OnboardingView().environment(model).themed(model)
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .defaultLaunchBehavior(.suppressed)

        // Not a `Settings` scene: that one always draws the system title bar over the tabs.
        Window("Focus Budget Settings", id: "settings") {
            SettingsView(ownWindow: true).environment(model).themed(model)
        }
        .defaultSize(width: 780, height: 760)
        .windowStyle(.hiddenTitleBar)
        .defaultLaunchBehavior(.suppressed)
        .commands { SettingsCommand() }
    }

    @MainActor static func makeModel() -> AppModel {
        let args = CommandLine.arguments
        if args.contains("--demo") {
            // Never fall through to the real database: a demo that cannot start must stop.
            guard let (store, clock, now) = try? DemoSeeder.prepare() else {
                FileHandle.standardError.write(Data("The demo database could not be opened.\n".utf8))
                exit(1)
            }
            let m = AppModel(store: store, clock: clock, demo: true, purchases: SimulatedPurchaseProvider(),
                             demoTrialStart: now.addingTimeInterval(-5 * 86_400))
            if let arg = args.first(where: { $0.hasPrefix("--open=") }), let s = DashboardSection(rawValue: String(arg.dropFirst(7))) { m.dashboardSection = s }
            return m
        }
        let store = (try? Store(url: Store.defaultURL())) ?? (try! Store.inMemory())
        return AppModel(store: store, clock: SystemClock(), demo: false, purchases: StoreKitPurchaseProvider())
    }
}

extension View {
    /// Appearance and live colour from Settings (guideline 5.1).
    func themed(_ model: AppModel) -> some View {
        let live = LiveColour(model.settings.liveColour)
        return self
            .environment(\.live, live)
            // System menus and fields stay ink. Only the marks we draw take the live colour.
            .tint(FB.Ink.ink)
            .preferredColorScheme(model.settings.appearance.scheme)
    }
}

/// Command-comma, as in every Mac app.
struct SettingsCommand: Commands {
    @Environment(\.openWindow) private var openWindow
    var body: some Commands {
        CommandGroup(replacing: .appSettings) { Button("Settings…") { openWindow(id: "settings") }.keyboardShortcut(",", modifiers: .command) }
    }
}

/// The status item. Also the one view that always exists, so it opens the first window on launch.
struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var started = false

    var body: some View {
        HStack(spacing: 4) {
            Image(nsImage: model.menuBarImage)
            if let t = model.menuBarText { Text(t).monospacedDigit() }
        }
        .accessibilityLabel(model.menuBarSpoken)
        .task {
            guard !started else { return }
            started = true
            model.crew = CrewController(model: model)
            model.start()
            if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--snapshot=") }) {
                try? await Task.sleep(for: .seconds(2))
                await Snapshotter.run(model: model, dir: String(arg.dropFirst(11)), openDashboard: { openWindow(id: "dashboard") }, openSettings: { openWindow(id: "settings") })
                NSApp.terminate(nil)
                return
            }
            if !model.settings.onboardingDone && !model.demo { NSApp.activate(ignoringOtherApps: true); openWindow(id: "onboarding") }
            else if CommandLine.arguments.contains("--open-dashboard") || model.demo && CommandLine.arguments.contains("--open") {
                NSApp.activate(ignoringOtherApps: true); openWindow(id: "dashboard")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.recheckPermissions() }
        .onReceive(NotificationCenter.default.publisher(for: .fbOpenDashboard)) { _ in
            NSApp.activate(ignoringOtherApps: true); openWindow(id: "dashboard")
        }
    }
}

extension Notification.Name { static let fbOpenDashboard = Notification.Name("fb.openDashboard") }

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static var model: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--demo") { NSApp.setActivationPolicy(.regular) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { NotificationCenter.default.post(name: .fbOpenDashboard, object: nil) }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @MainActor func applicationWillTerminate(_ notification: Notification) {
        AppDelegate.model?.shutdown()
        if AppDelegate.model?.demo == true { try? FileManager.default.removeItem(at: DemoSeeder.storeURL.deletingLastPathComponent()) }
    }
}

extension AppearanceChoice {
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
