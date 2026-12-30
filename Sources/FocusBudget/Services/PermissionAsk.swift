import AppKit

/// Runs a request that makes macOS show a permission dialog, then brings back the window it was asked from.
/// A menu bar app has no place in the Dock, so when that dialog closes macOS puts another app in front and our window ends up behind it.
@MainActor
enum PermissionAsk {
    static func run<T>(_ request: () async -> T) async -> T {
        let asked = NSApp.keyWindow ?? NSApp.mainWindow, window = asked?.sheetParent ?? asked
        let answer = await request()
        if let window { Task { await bringBack(window) } }
        return answer
    }

    /// macOS may put the other app in front a moment after the answer, and may refuse to make this one active.
    /// Lifted above ordinary windows for that moment, ours is seen either way.
    private static func bringBack(_ window: NSWindow) async {
        guard window.level == .normal else { return }
        let answered = Date()
        window.level = .floating
        defer { window.level = .normal }
        for wait in [0, 200, 300, 500, 500] {
            try? await Task.sleep(for: .milliseconds(wait))
            // Closed, or the person has clicked somewhere since: that is their choice.
            let click = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)
            guard window.isVisible, !window.isMiniaturized, wait == 0 || click > Date().timeIntervalSince(answered) else { return }
            guard !NSApp.isActive else { continue }
            NSApp.activate(ignoringOtherApps: true)
            window.orderFrontRegardless()
            window.makeKey()
        }
    }
}
