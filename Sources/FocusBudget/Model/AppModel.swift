import Foundation
import SwiftUI
import AppKit
import Observation
import Intents
import FBCore
import FBStore

struct AwayPrompt: Identifiable, Equatable {
    var id = UUID()
    var start: Date
    var end: Date
    var duration: TimeInterval { end.timeIntervalSince(start) }
}

enum TrackingStatus: Equatable {
    case tracking, idle, away, paused, scheduleOff, modeOff
}

/// The single source of truth for the UI. Owns the services and keeps derived numbers fresh.
/// Business rules live in FBCore; this class wires OS signals to them (architecture sections 4 to 6).
@MainActor
@Observable
final class AppModel {
    // MARK: Infrastructure
    @ObservationIgnored let store: Store
    @ObservationIgnored var clock: Clock
    @ObservationIgnored let demo: Bool
    @ObservationIgnored let tracker = TrackingService()
    @ObservationIgnored let notifier = Notifier()
    @ObservationIgnored let planService = PlanService()
    @ObservationIgnored let entitlements: EntitlementsService
    @ObservationIgnored var coach = Coach()
    @ObservationIgnored let hotKey = GlobalHotKey()
    @ObservationIgnored let hideKey = GlobalHotKey()
    @ObservationIgnored let answerKey = GlobalHotKey()
    @ObservationIgnored let blockKey = GlobalHotKey()
    @ObservationIgnored let commandKey = GlobalHotKey()
    @ObservationIgnored var wasInWorkHours: Bool?
    @ObservationIgnored var crew: CrewPresenter?
    @ObservationIgnored var mood = MoodEngine()
    @ObservationIgnored var moodAt = 0.0
    var job: JobStage?
    @ObservationIgnored var director = CrewDirector()
    @ObservationIgnored var breakSaidAt: Date?
    @ObservationIgnored var usedUpSaidKey = ""
    @ObservationIgnored var taskSaidFor: Set<Date> = []
    @ObservationIgnored var windowEndSaidFor: Set<Date> = []
    @ObservationIgnored var held: RawSpan?
    @ObservationIgnored var loopTask: Task<Void, Never>?
    @ObservationIgnored var tickCount = 0
    @ObservationIgnored var lastMinuteWork = Date.distantPast
    @ObservationIgnored var lastProductiveBundleID: String?
    @ObservationIgnored var workOverrides: [WorkOverride] = []
    @ObservationIgnored var pauseStart: Date?
    @ObservationIgnored var nameCache: [String: String] = [:]
    @ObservationIgnored var autoStartedWindows: Set<Date> = []
    @ObservationIgnored var startedScheduled: Set<String> = []
    @ObservationIgnored var startedFromCalendar: Set<String> = []
    @ObservationIgnored var announcedBlockEnd: Set<Int64> = []
    @ObservationIgnored var unclassifiedSeconds: [String: TimeInterval] = [:]
    @ObservationIgnored var planRefreshTask: Task<Void, Never>?
    @ObservationIgnored var rewardsReconciledAt = Date.distantPast
    @ObservationIgnored var demoExtraReminders: [ReminderItem] = []
    @ObservationIgnored var demoBaseReminders: [ReminderItem] = []

    // MARK: Settings and rules
    var settings: AppSettings
    var rules: [ClassificationRule]
    var scheduledBlocks: [ScheduledBlock] = []
    var calendarRules: [CalendarRule] = []
    var customTemplates: [BlockTemplate] = []

    // MARK: Time and today
    var now: Date
    var dayKey: String = ""
    var todaySlices: [TimeSlice] = []
    var liveSlices: [TimeSlice] = []
    var summary: DaySummary
    var budget: BudgetState = BudgetState(budgetSec: 3600, usedSec: 0)
    var yesterdayScore: Int?

    // MARK: Front app
    var frontName: String?
    var frontBundleID: String?
    var frontHost: String?
    var frontCategory: ActivityCategory?
    var browserAccessDenied = false

    // MARK: Pausing, blocks, away
    var pausedUntil: Date?
    var blocksToday: [BlockInstance] = []
    var activeBlock: BlockInstance?
    var awayPrompt: AwayPrompt?
    var trackingGap: DateInterval?
    var newAppKeys: [String] = []
    var extensionsUsed = 0
    /// Minutes added to the budget for today only.
    var extraBudgetMin = 0
    /// Tasks typed to the character. Their words stay in memory and are gone after a restart: titles are never stored.
    var ownTasks: [ReminderItem] = []
    var classifiedToday = 0

    // MARK: Today plan (titles live in memory only)
    var events: [PlanEvent] = []
    var reminders: [ReminderItem] = []
    var windows: [FocusWindow] = []
    var focusList: [FocusListEntry] = []
    var calendarAccess: PlanService.Access = .notDetermined
    var remindersAccess: PlanService.Access = .notDetermined
    var planLoaded = false

    // MARK: Playful layer
    var coins = 0
    var coinsToday = 0
    var streak = StreakState()
    var journeyHours = 0.0
    var chests: [Store.ChestRow] = []
    var inventory: [String: String?] = [:]
    var badges: [String: Date] = [:]
    var questProgress: [QuestProgress] = []
    var firstThirtyClean = false

    // MARK: Crew
    var breakSession: BreakSession?
    var crewHiddenUntil: Date?
    var notTodayKey: String?

    // MARK: Menu bar and misc
    var menuBarImage = NSImage()
    var menuBarSpoken = ""
    @ObservationIgnored var menuBarKey = ""
    var menuBarText: String?
    var toast: String?
    var openAppsRequest = false
    var openReviewRequest = false
    var settingsTab: SettingsTab = .general
    var dashboardSection: DashboardSection = .today
    var dashboardDate: Date?
    var focusStatusAuthorized = false

    struct FocusListEntry: Identifiable, Equatable {
        var id: String
        var item: ReminderItem?
        var focusSec: Int
        var isNow: Bool
    }

    // MARK: Init

    init(store: Store, clock: Clock, demo: Bool, purchases: PurchaseProvider, demoTrialStart: Date? = nil) {
        self.store = store
        self.clock = clock
        self.demo = demo
        self.entitlements = EntitlementsService(provider: purchases, clock: clock, demoTrialStart: demoTrialStart)
        let s = store.loadSettings()
        self.settings = s
        self.rules = store.rules()
        let start = clock.now()
        self.now = start
        self.summary = DaySummary(dayKey: "")
        self.scheduledBlocks = store.value([ScheduledBlock].self, for: "scheduledBlocks") ?? []
        self.customTemplates = store.value([BlockTemplate].self, for: "customTemplates") ?? []
        self.calendarRules = store.calendarRules()
        self.streak = store.value(StreakState.self, for: "streak", table: "meta") ?? StreakState()
        self.dayKey = dayCal.dayKey(for: start)
        wire()
        if demo { frontBundleID = "com.apple.dt.Xcode"; frontName = "Xcode"; calendarAccess = .granted; remindersAccess = .granted }
        loadDay()
        if demo { loadDemoPlan() }
        updateMenuBar()
    }

    // MARK: Derived configuration

    var dayCal: DayCalendar { DayCalendar(calendar: .current, startHour: settings.dayStartHour) }
    var classifier: Classifier { Classifier(rules: rules, role: settings.role) }
    var isPro: Bool { entitlements.isPro }
    var templates: [BlockTemplate] { BlockTemplate.presets + customTemplates }
    var planActive: Bool { isPro && (settings.calendarEnabled || settings.remindersEnabled) }
    var playfulOn: Bool { isPro && settings.playfulEnabled }
    var showPlan: Bool { planActive }
    var effectiveLevel: NudgeLevel { isPro ? settings.nudgeLevel : .gentle }

    var planRules: PlanRules {
        var r = PlanRules()
        r.minLength = Double(settings.windowMinLenMin) * 60
        r.buffer = Double(settings.bufferMin) * 60
        r.treatTentativeAsBusy = settings.treatTentativeAsBusy
        r.allDayBusyCalendarIDs = Set(settings.allDayAsBusyCalendarIDs)
        return r
    }

    var workStart: Date { dayCal.date(on: now, minuteOfDay: settings.workHours.startMinute) }
    var workEnd: Date { dayCal.date(on: now, minuteOfDay: settings.workHours.endMinute) }
    var inWorkHours: Bool { now >= workStart && now < workEnd }

    var baseBudgetMin: Int { settings.budgetMinutes(on: now, calendar: dayCal.calendar) }

    var meetingMinutesToday: Int {
        guard planActive && settings.calendarEnabled else { return 0 }
        return PlanLogic.meetingMinutes(events: events, workStart: workStart, workEnd: workEnd, rules: planRules)
    }

    /// Meeting-aware budget (W11) when switched on, otherwise the number the user set.
    var budgetMinToday: Int { plannedBudgetMin + extraBudgetMin }
    private var plannedBudgetMin: Int {
        guard settings.meetingAwareBudget, planActive, settings.calendarEnabled else { return baseBudgetMin }
        return BudgetEngine.meetingAwareBudget(baseMin: baseBudgetMin, workMinutes: settings.workHours.lengthMinutes, meetingMinutes: meetingMinutesToday)
    }

    var budgetNote: String? {
        guard settings.meetingAwareBudget, plannedBudgetMin != baseBudgetMin else { return nil }
        return "Budget \(budgetMinToday)m today, \(FBFormat.short(Double(meetingMinutesToday) * 60)) of meetings"
    }

    var status: TrackingStatus {
        if let p = pausedUntil, p > now { return .paused }
        if !scheduleAllows(now) { return .scheduleOff }
        if tracker.systemInactive { return .away }
        if tracker.idle { return .idle }
        return .tracking
    }

    var isPaused: Bool { status == .paused }
    var resetsIn: TimeInterval { max(0, dayCal.interval(containing: now).end.timeIntervalSince(now)) }

    func scheduleAllows(_ date: Date) -> Bool {
        guard settings.trackingScheduleOnly else { return true }
        let wd = dayCal.calendar.component(.weekday, from: date)
        guard settings.trackingWeekdays.contains(wd) else { return false }
        let start = dayCal.date(on: date, minuteOfDay: settings.workHours.startMinute)
        let end = dayCal.date(on: date, minuteOfDay: settings.workHours.endMinute)
        return date >= start && date < end
    }

    // MARK: Settings mutation

    func update(_ change: (inout AppSettings) -> Void) {
        let old = settings
        var s = settings
        change(&s)
        guard s != old else { return }
        settings = s
        store.saveSettings(s)
        settingsChanged(old: old, new: s)
    }

    func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(get: { self.settings[keyPath: keyPath] }, set: { v in self.update { $0[keyPath: keyPath] = v } })
    }

    /// Someone may use the same letter for Productive Mode already. That one stays.
    private func registerCommandKey() { settings.commandLetter == settings.hotkeyLetter ? commandKey.unregister() : commandKey.register(letter: settings.commandLetter) }

    private func settingsChanged(old: AppSettings, new: AppSettings) {
        applyTrackerConfig()
        if old.dayStartHour != new.dayStartHour { loadDay() }
        if old.launchAtLogin != new.launchAtLogin { LaunchAtLogin.set(new.launchAtLogin) }
        if old.displayMode != new.displayMode { applyDisplayMode() }
        if old.hotkeyLetter != new.hotkeyLetter { hotKey.register(letter: new.hotkeyLetter) }
        if old.hotkeyLetter != new.hotkeyLetter || old.commandLetter != new.commandLetter { registerCommandKey() }
        if new.onboardingDone, old.crewOn != new.crewOn || old.crewRange != new.crewRange {
            crew?.refresh()
            if new.crewOn, new.crewRange.staysOnScreen, !old.crewOn || !old.crewRange.staysOnScreen { crew?.greet() }
        }
        if new.onboardingDone, old.crewSize != new.crewSize { crew?.refresh() }
        if old.role != new.role { recompute() }
        if old.calendarEnabled != new.calendarEnabled || old.remindersEnabled != new.remindersEnabled
            || old.calendarIDs != new.calendarIDs || old.listIDs != new.listIDs
            || old.windowMinLenMin != new.windowMinLenMin || old.bufferMin != new.bufferMin
            || old.treatTentativeAsBusy != new.treatTentativeAsBusy {
            refreshPlan()
        }
        if old.playfulEnabled != new.playfulEnabled && new.playfulEnabled { startPlayful() }
        showDockIcon()
        recompute()
        updateMenuBar()
    }

    func applyTrackerConfig() {
        tracker.clock = clock
        tracker.idleThreshold = Double(settings.idleThresholdMin) * 60
        // Test hook: `--idle-min=60` keeps tracking while the Mac sits idle during automated checks.
        if let arg = CommandLine.arguments.first(where: { $0.hasPrefix("--idle-min=") }), let m = Double(arg.dropFirst(11)) { tracker.idleThreshold = m * 60 }
        tracker.countWhileIdle = Set(settings.countWhileIdleBundleIDs)
        tracker.websiteTracking = settings.websiteTracking && isPro
    }

    func applyDisplayMode() {
        switch settings.displayMode {
        case .menuBarOnly: NSApp.setActivationPolicy(.accessory)
        case .dockOnly, .both: NSApp.setActivationPolicy(.regular)
        }
    }

    // MARK: Wiring

    private func wire() {
        tracker.onSpanClosed = { [weak self] span in self?.spanClosed(span) }
        tracker.onFrontChanged = { [weak self] in self?.frontChanged() }
        tracker.onResumed = { [weak self] a, b in self?.resumed(gapStart: a, gapEnd: b) }
        tracker.onBrowserAccess = { [weak self] denied in
            guard let self, self.browserAccessDenied != denied else { return }
            self.browserAccessDenied = denied
        }
        tracker.allowedToTrack = { [weak self] in
            guard let self else { return false }
            if let p = self.pausedUntil, p > self.clock.now() { return false }
            return self.scheduleAllows(self.clock.now())
        }
        planService.onChange = { [weak self] in self?.refreshPlan() }
        notifier.onAction = { [weak self] action, ref in self?.notificationAction(action, ref: ref) }
    }

    // MARK: Lifecycle

    func start() {
        applyTrackerConfig()
        applyDisplayMode()
        notifier.setUp()
        hotKey.action = { [weak self] in self?.toggleProductiveMode() }
        hotKey.register(letter: settings.hotkeyLetter)
        hideKey.action = { [weak self] in self?.hideCrewForAnHour() }
        hideKey.register(letter: "H")
        blockKey.action = { [weak self] in self?.crew?.openStartBlock() }
        blockKey.register(letter: "B")
        commandKey.action = { [weak self] in self?.crew?.openCommands() }
        registerCommandKey()
        if !demo {
            let beat = store.value(Date.self, for: "heartbeat", table: "meta")
            let clean = store.value(Bool.self, for: "cleanExit", table: "meta") ?? true
            if let beat, !clean, now.timeIntervalSince(beat) > 120, dayCal.dayKey(for: beat) == dayKey {
                trackingGap = DateInterval(start: beat, end: now)
            }
            try? store.setValue(false, for: "cleanExit", table: "meta")
            tracker.start()
        }
        Task { await entitlements.refresh(); applyTrackerConfig(); refreshPlan(); startPlayful() }
        refreshAuthorization()
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.tickOnce()
                let interval: Double = self.tracker.isRecording ? 1 : 2
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    func shutdown() {
        guard !demo else { return }
        tracker.flush(at: clock.now())
        tracker.stop()
        commitHeld()
        fillBlocks(upTo: clock.now())
        persistSummary()
        try? store.setValue(true, for: "cleanExit", table: "meta")
    }

    func refreshAuthorization() {
        calendarAccess = planService.calendarAccess()
        remindersAccess = planService.remindersAccess()
        Task {
            focusStatusAuthorized = INFocusStatusCenter.default.authorizationStatus == .authorized
        }
    }

    // MARK: Tick

    func tickOnce() {
        let t = clock.now()
        now = t
        tickCount += 1

        let key = dayCal.dayKey(for: t)
        if key != dayKey { rollOver(to: key) }

        if !demo {
            tracker.tick()
            // Closed spans wait two seconds so blips can merge into them (spec 7), then go to disk: a crash loses under 30 s.
            if let h = held, t.timeIntervalSince(h.end) >= 2 { commitHeld() }
        }
        expireTimedState(t)
        runScheduledBlocks(t)
        runCalendarBlocks(t)
        autoStartWindows(t)

        recompute()
        evaluateCoach()
        runDirector()
        crew?.refresh()

        if t.timeIntervalSince(lastMinuteWork) >= 60 {
            lastMinuteWork = t
            minuteWork(t)
        }
        if tickCount % 5 == 0 { updateMenuBar() }
    }

    private func minuteWork(_ t: Date) {
        entitlements.tick()
        if !demo {
            tracker.flush(at: t)
            commitHeld()
            fillBlocks(upTo: t)
            persistSummary()
            try? store.setValue(t, for: "heartbeat", table: "meta")
        }
        Task { await refreshReminders() }
        recomputePlan()
        reconcileRewards()
        crewMinute()
        modeByWorkHours()
        weeklyNotice()
        trialNotices()
        applyTrackerConfig()
    }

    private func expireTimedState(_ t: Date) {
        if let p = pausedUntil, p <= t, p != .distantFuture { resume() }
        workOverrides.removeAll { $0.interval.end <= t }
        // Planned end of a manual block (K4).
        if var b = blocksToday.first(where: { $0.end == nil && $0.plannedEnd.map { $0 <= t } == true }) {
            b.end = b.plannedEnd
            try? store.update(b)
            reloadBlocks()
            if !announcedBlockEnd.contains(b.id) {
                announcedBlockEnd.insert(b.id)
                send(CrewLines.blockDone(b.name, now: t))
            }
            fillBlocks(upTo: t)
        }
    }

    private func rollOver(to key: String) {
        tracker.flush(at: clock.now())
        commitHeld()
        fillBlocks(upTo: dayCal.dayStart(containing: clock.now()))
        persistSummary()
        yesterdayScore = summary.focusScore
        dayKey = key
        autoStartedWindows = []; startedScheduled = []; startedFromCalendar = []
        extensionsUsed = 0; classifiedToday = 0; ownTasks = []
        loadDay()
        reconcileRewards()
        refreshPlan()
    }

    // MARK: Loading a day

    func loadDay() {
        let t = clock.now()
        now = t
        dayKey = dayCal.dayKey(for: t)
        let interval = dayCal.interval(containing: t)
        todaySlices = store.slices(from: interval.start, to: interval.end)
        reloadBlocks()
        rules = store.rules()
        extensionsUsed = store.value(Int.self, for: "ext-\(dayKey)", table: "meta") ?? 0
        extraBudgetMin = store.value(Int.self, for: "extra-\(dayKey)", table: "meta") ?? 0
        classifiedToday = store.value(Int.self, for: "classified-\(dayKey)", table: "meta") ?? 0
        newAppKeys = store.value([String].self, for: "newApps", table: "meta") ?? []
        notTodayKey = store.value(String.self, for: "notToday", table: "meta")
        let prevKey = dayCal.key(dayKey, offsetBy: -1)
        yesterdayScore = store.summaries(keys: [prevKey])[prevKey]?.focusScore ?? computedSummary(forKey: prevKey)?.focusScore
        recompute()
    }

    func reloadBlocks() {
        let interval = dayCal.interval(containing: now)
        blocksToday = store.blocks(from: interval.start.addingTimeInterval(-86_400), to: interval.end)
        activeBlock = blocksToday.last { $0.end == nil && ($0.plannedEnd == nil || $0.plannedEnd! > now) }
    }

    // MARK: Span pipeline

    func accountingContext() -> AccountingContext {
        var blocks = manualBlockWindows()
        let (calBlocks, meetings) = calendarWindows()
        blocks += calBlocks
        let overrides = workOverrides
        return AccountingContext(classifier: classifier,
                                 excludedBundleIDs: Set(settings.excludedBundleIDs), excludedHosts: Set(settings.excludedHosts),
                                 pauses: [], blocks: blocks, meetings: meetings, overrides: overrides, dayCalendar: dayCal,
                                 neverStoreHosts: settings.neverStoreHosts)
    }

    func manualBlockWindows() -> [BlockWindow] {
        blocksToday.map { b in
            BlockWindow(interval: DateInterval(start: b.start, end: max(b.start, b.effectiveEnd(now: now))), name: b.name, category: b.category)
        }
    }

    /// Calendar-rule blocks (W4) and Meetings (W3). Titles are used in memory to match keywords and are not kept.
    func calendarWindows() -> (blocks: [BlockWindow], meetings: [BlockWindow]) {
        guard planActive, settings.calendarEnabled else { return ([], []) }
        var blocks: [BlockWindow] = [], meetings: [BlockWindow] = []
        let meetingTemplate = BlockTemplate.presets.first { $0.id == "meeting" }
        for e in events where PlanLogic.isBusy(e, rules: planRules) {
            if let rule = PlanLogic.matchingRule(title: e.title, rules: calendarRules), let t = templates.first(where: { $0.id == rule.templateID }) {
                blocks.append(BlockWindow(interval: e.interval, name: t.name, category: t.category))
            } else if e.isMeeting {
                meetings.append(BlockWindow(interval: e.interval, name: "Meeting", category: meetingTemplate?.category ?? .neutral))
            }
        }
        return (blocks, meetings)
    }

    func spanClosed(_ span: RawSpan) {
        // Blips under two seconds are merged into the previous activity (spec 7).
        if span.duration < 2 {
            if var h = held, span.start.timeIntervalSince(h.end) < 3 { h.end = span.end; held = h }
            return
        }
        commitHeld()
        held = span
        if classifier.classify(bundleID: span.bundleID, host: span.host).category == .productive { lastProductiveBundleID = span.bundleID }
    }

    func commitHeld() {
        guard let h = held else { return }
        held = nil
        let slices = Accountant.slices(for: h, context: accountingContext())
        persist(slices)
        trackNewApps(h)
    }

    private func persist(_ slices: [TimeSlice]) {
        guard !slices.isEmpty else { return }
        do { try store.append(slices) } catch { toast = "Could not save tracking data: \(error)" }
        let interval = dayCal.interval(containing: now)
        todaySlices += slices.filter { interval.contains($0.start) }
        accrueTaskTime(slices)
    }

    /// Fills time inside blocks and meetings where the Mac was idle or asleep, so a 2 hour gym block counts as 2 hours offline (K2).
    func fillBlocks(upTo limit: Date) {
        let interval = dayCal.interval(containing: now)
        let fill = blockFillSlices(existing: todaySlices, upTo: min(limit, now), dayInterval: interval)
        persist(fill)
    }

    func blockFillSlices(existing: [TimeSlice], upTo limit: Date, dayInterval: DateInterval) -> [TimeSlice] {
        let (cal, meetings) = calendarWindows()
        let windows = manualBlockWindows() + cal + meetings
        var out: [TimeSlice] = []
        for w in windows {
            let a = max(w.interval.start, dayInterval.start), b = min(w.interval.end, limit, dayInterval.end)
            guard b > a else { continue }
            var cursor = a
            let covered = (existing + out).filter { $0.end > a && $0.start < b }.sorted { $0.start < $1.start }
            for c in covered {
                if c.start > cursor { out.append(filler(cursor, c.start, w)) }
                cursor = max(cursor, c.end)
            }
            if cursor < b { out.append(filler(cursor, b, w)) }
        }
        return out.filter { $0.duration >= 1 }
    }

    private func filler(_ a: Date, _ b: Date, _ w: BlockWindow) -> TimeSlice {
        TimeSlice(start: a, end: b, bundleID: "fb.block", host: nil, category: w.category, flaggedMacUsed: false, blockName: w.name)
    }

    func recompute() {
        let ctx = accountingContext()
        var slices = todaySlices
        if let h = held { slices += Accountant.slices(for: h, context: ctx) }
        if let open = tracker.openSpan(now: now) { slices += Accountant.slices(for: open, context: ctx) }
        slices += blockFillSlices(existing: slices, upTo: now, dayInterval: dayCal.interval(containing: now))
        slices.sort { $0.start < $1.start }
        liveSlices = slices
        summary = Aggregator.summarize(dayKey: dayKey, slices: slices, budgetMin: budgetMinToday, scope: settings.scope,
                                       workHours: settings.workHours, dayCalendar: dayCal)
        budget = BudgetEngine.state(budgetMin: budgetMinToday, usedSec: summary.distractingInScope)

        // Front app mirror.
        if !demo {
            frontBundleID = tracker.frontBundleID; frontName = tracker.frontName; frontHost = tracker.frontHost
        }
        if let b = frontBundleID {
            frontCategory = overrideCategory(b, host: frontHost) ?? classifier.classify(bundleID: b, host: frontHost).category
        } else { frontCategory = nil }

        if let first = slices.first(where: { $0.category != .offline }) {
            let window = DateInterval(start: first.start, duration: 30 * 60)
            firstThirtyClean = now >= window.end && !slices.contains { $0.category == .distracting && $0.start < window.end }
        }
        if playfulOn { questProgress = computeQuests() }
    }

    private func overrideCategory(_ bundle: String, host: String?) -> ActivityCategory? {
        let key = host ?? bundle
        return workOverrides.contains { $0.itemKey == key && $0.interval.contains(now) } ? .productive : nil
    }

    func persistSummary() {
        var s = summary
        s.dayKey = dayKey
        try? store.upsert(s)
    }

    private func frontChanged() {
        frontBundleID = tracker.frontBundleID; frontName = tracker.frontName; frontHost = tracker.frontHost
        recompute()
    }

    private func resumed(gapStart: Date, gapEnd: Date) {
        let threshold = Double(settings.awayPromptMin) * 60
        let gap = DateInterval(start: gapStart, end: max(gapStart, gapEnd))
        let inBlock = blocksToday.contains { DateInterval(start: $0.start, end: max($0.start, $0.effectiveEnd(now: now))).intersection(with: gap) != nil }
        guard gap.duration >= threshold, awayPrompt == nil, !inBlock else { return }
        awayPrompt = AwayPrompt(start: gapStart, end: gapEnd)
    }

    // MARK: New apps (C5)

    private func trackNewApps(_ span: RawSpan) {
        guard span.bundleID != "fb.block" else { return }
        let c = classifier.classify(bundleID: span.bundleID, host: span.host)
        guard c.source == .unclassified else { return }
        let key = span.bundleID
        unclassifiedSeconds[key, default: 0] += span.duration
        if unclassifiedSeconds[key]! > 120, !newAppKeys.contains(key), key != Bundle.main.bundleIdentifier {
            newAppKeys.append(key)
            try? store.setValue(newAppKeys, for: "newApps", table: "meta")
        }
    }

    // MARK: Names and icons

    func displayName(bundleID: String, host: String? = nil) -> String {
        if let host { return host }
        if bundleID == "fb.block" { return "Block" }
        if let n = nameCache[bundleID] { return n }
        if let n = DefaultClassification.displayNames[bundleID] { nameCache[bundleID] = n; return n }
        var name = Insights.prettyName(bundleID)
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID), let b = Bundle(url: url) {
            name = (b.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (b.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? url.deletingPathExtension().lastPathComponent
        }
        nameCache[bundleID] = name
        return name
    }

    func name(for item: TopItem) -> String { displayName(bundleID: item.bundleID, host: item.host) }

    func icon(bundleID: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}

