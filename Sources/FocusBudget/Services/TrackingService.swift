import Foundation
import AppKit
import CoreGraphics
import FBCore

/// Turns OS signals into raw spans (architecture: EventSources + Tracker). Pure accounting happens elsewhere.
/// Signals: frontmost app (NSWorkspace), idle (seconds since last input), sleep/wake, screen lock, screensaver,
/// fast user switching, and the browser host while a supported browser is in front.
@MainActor
final class TrackingService {
    // Callbacks into the model.
    var onSpanClosed: ((RawSpan) -> Void)?
    var onFrontChanged: (() -> Void)?
    var onResumed: ((_ gapStart: Date, _ gapEnd: Date) -> Void)?
    var onBrowserAccess: ((_ denied: Bool) -> Void)?

    // Configuration pushed by the model.
    var clock: Clock = SystemClock()
    var idleThreshold: TimeInterval = 180
    var countWhileIdle: Set<String> = []
    var websiteTracking = false
    var allowedToTrack: () -> Bool = { true }

    // Live state.
    private(set) var frontBundleID: String?
    private(set) var frontName: String?
    private(set) var frontHost: String?
    private(set) var systemInactive = false
    private(set) var idle = false
    private(set) var browserLimited = false

    private var current: (bundle: String, host: String?, start: Date)?
    private var inactiveSince: Date?
    private var lastFlush = Date()
    private var lastHostPoll = Date.distantPast
    private var hostPollInFlight = false
    private var observers: [NSObjectProtocol] = []
    private var distributed: [NSObjectProtocol] = []

    private static let ignoredBundles: Set<String> = ["com.apple.loginwindow", "com.apple.ScreenSaver.Engine", "com.apple.securityagent"]

    var isRecording: Bool { current != nil }

    func start() {
        let ws = NSWorkspace.shared
        let nc = ws.notificationCenter
        observers.append(nc.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.activated(app) }
        })
        let inactiveNames: [Notification.Name] = [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                                                  NSWorkspace.sessionDidResignActiveNotification]
        let activeNames: [Notification.Name] = [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                                                NSWorkspace.sessionDidBecomeActiveNotification]
        for n in inactiveNames { observers.append(nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.setInactive(true) } }) }
        for n in activeNames { observers.append(nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.setInactive(false) } }) }
        let dc = DistributedNotificationCenter.default()
        for (name, inactive) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false),
                                 ("com.apple.screensaver.didstart", true), ("com.apple.screensaver.didstop", false)] {
            distributed.append(dc.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.setInactive(inactive) }
            })
        }
        if let app = ws.frontmostApplication { activated(app) }
    }

    func stop() {
        closeCurrent(at: clock.now())
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        distributed.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        observers = []; distributed = []
    }

    // MARK: Signals

    private func activated(_ app: NSRunningApplication?) {
        guard let app, let id = app.bundleIdentifier, !Self.ignoredBundles.contains(id) else { return }
        let now = clock.now()
        frontBundleID = id
        frontName = app.localizedName ?? id
        frontHost = nil
        browserLimited = false
        closeCurrent(at: now)
        openIfAllowed(at: now)
        onFrontChanged?()
        if websiteTracking, BrowserHost.supports(id) { pollHost(force: true) }
    }

    private func setInactive(_ inactive: Bool) {
        guard inactive != systemInactive else { return }
        let now = clock.now()
        systemInactive = inactive
        if inactive {
            closeCurrent(at: now)
            inactiveSince = inactiveSince ?? now
        } else {
            if let since = inactiveSince { onResumed?(since, now) }
            inactiveSince = nil
            lastIdleCheckAllowsOpen(now)
        }
    }

    private func lastIdleCheckAllowsOpen(_ now: Date) {
        idle = false
        openIfAllowed(at: now)
    }

    /// Called by the model about once a second while active and every few seconds otherwise.
    func tick() {
        let now = clock.now()
        guard !systemInactive else { return }

        // Idle: end the span at the time of the last input, so idle time is excluded.
        let sinceInput = Self.secondsSinceLastInput()
        let exempt = frontBundleID.map { countWhileIdle.contains($0) } ?? false
        let nowIdle = sinceInput >= idleThreshold && !exempt
        if nowIdle && !idle {
            idle = true
            let lastInput = now.addingTimeInterval(-sinceInput)
            closeCurrent(at: max(lastInput, current?.start ?? lastInput))
            inactiveSince = lastInput
        } else if !nowIdle && idle {
            idle = false
            if let since = inactiveSince { onResumed?(since, now) }
            inactiveSince = nil
            openIfAllowed(at: now)
        }

        // The model can pause or schedule tracking; reconcile.
        if current != nil, !allowedToTrack() { closeCurrent(at: now) }
        if current == nil, !idle, allowedToTrack() { openIfAllowed(at: now) }

        // Browser host, every 2 s while a supported browser is in front.
        if websiteTracking, let id = frontBundleID, BrowserHost.supports(id), now.timeIntervalSince(lastHostPoll) >= 2 { pollHost(force: false) }

        // Crash-safe recording: flush at least every 30 s.
        if now.timeIntervalSince(lastFlush) >= 30 { flush(at: now) }
    }

    func flush(at now: Date) {
        lastFlush = now
        guard let c = current else { return }
        closeCurrent(at: now)
        current = (c.bundle, c.host, now)
    }

    // MARK: Spans

    private func openIfAllowed(at now: Date) {
        guard current == nil, !systemInactive, !idle, allowedToTrack(), let id = frontBundleID else { return }
        current = (id, frontHost, now)
    }

    private func closeCurrent(at end: Date) {
        guard let c = current else { return }
        current = nil
        if end > c.start { onSpanClosed?(RawSpan(start: c.start, end: end, bundleID: c.bundle, host: c.host)) }
    }

    /// The open span so far, for live totals.
    func openSpan(now: Date) -> RawSpan? {
        guard let c = current, now > c.start else { return nil }
        return RawSpan(start: c.start, end: now, bundleID: c.bundle, host: c.host)
    }

    private func pollHost(force: Bool) {
        guard !hostPollInFlight, let id = frontBundleID else { return }
        hostPollInFlight = true
        lastHostPoll = clock.now()
        Task { [weak self] in
            let result = await BrowserHost.currentHost(bundleID: id)
            guard let self else { return }
            self.hostPollInFlight = false
            guard self.frontBundleID == id else { return }
            switch result {
            case .host(let h):
                self.browserLimited = false
                if h != self.frontHost {
                    let now = self.clock.now()
                    self.closeCurrent(at: now)
                    self.frontHost = h
                    self.openIfAllowed(at: now)
                    self.onFrontChanged?()
                }
                self.onBrowserAccess?(false)
            case .unreadable(let denied):
                self.browserLimited = true
                if self.frontHost != nil {
                    let now = self.clock.now()
                    self.closeCurrent(at: now); self.frontHost = nil; self.openIfAllowed(at: now); self.onFrontChanged?()
                }
                self.onBrowserAccess?(denied)
            case .noWindow:
                break
            }
        }
    }

    static func secondsSinceLastInput() -> TimeInterval {
        // ~0 matches any input event type.
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }
}
