import Foundation
import AppKit
import Intents
import FBCore
import FBStore

// MARK: - Productive Mode, pause, blocks, nudges, classification, data controls

extension AppModel {
    // MARK: Productive Mode (N1)

    func toggleProductiveMode() {
        update { $0.productiveMode.toggle() }
        if !settings.productiveMode { presenter?.hideAll() }
    }

    // MARK: Pause (T7)

    func pause(minutes: Int) {
        beginPause(until: clock.now().addingTimeInterval(Double(minutes) * 60))
    }

    func pauseUntilTomorrow() {
        beginPause(until: dayCal.interval(containing: clock.now()).end)
    }

    func pauseUntilResumed() { beginPause(until: .distantFuture) }

    private func beginPause(until: Date) {
        let t = clock.now()
        tracker.flush(at: t)
        commitHeld()
        pauseStart = pauseStart ?? t
        pausedUntil = until
        tracker.tick()
        updateMenuBar()
    }

    func resume() {
        let t = clock.now()
        if let s = pauseStart {
            var log = store.value([PauseRecord].self, for: "pauses-\(dayKey)", table: "meta") ?? []
            log.append(PauseRecord(start: s, end: t))
            try? store.setValue(log, for: "pauses-\(dayKey)", table: "meta")
        }
        pauseStart = nil
        pausedUntil = nil
        tracker.tick()
        updateMenuBar()
    }

    var pauseRecords: [PauseRecord] { store.value([PauseRecord].self, for: "pauses-\(dayKey)", table: "meta") ?? [] }

    // MARK: Blocks (5.5)

    func startBlock(_ template: BlockTemplate, minutes: Int?) {
        if activeBlock != nil { endBlock() }
        let b = BlockInstance(templateID: template.id, name: template.name, symbol: template.symbol, category: template.category,
                              rewarded: template.rewarded, start: clock.now(), plannedMin: minutes)
        insertBlock(b)
        toast = "Block started"
    }

    func startCustomBlock(name: String, minutes: Int?, category: ActivityCategory = .offline) {
        if activeBlock != nil { endBlock() }
        let b = BlockInstance(templateID: nil, name: name.isEmpty ? "Block" : name, symbol: "circle.dashed", category: category,
                              rewarded: false, start: clock.now(), plannedMin: minutes)
        insertBlock(b)
    }

    private func insertBlock(_ b: BlockInstance) {
        tracker.flush(at: clock.now())
        commitHeld()
        _ = try? store.insert(b)
        announcedBlockEnd = []
        reloadBlocks()
        presenter?.hideAll()
        recompute()
        updateMenuBar()
    }

    func endBlock() {
        guard var b = activeBlock else { return }
        let t = clock.now()
        tracker.flush(at: t)
        commitHeld()
        b.end = t
        try? store.update(b)
        reloadBlocks()
        fillBlocks(upTo: t)
        recompute()
        updateMenuBar()
    }

    func extendBlock(minutes: Int = 15) {
        let t = clock.now()
        if var b = blocksToday.last(where: { $0.end != nil && $0.plannedMin != nil && abs(($0.end ?? t).timeIntervalSince(t)) < 1800 }) {
            let elapsed = Int(t.timeIntervalSince(b.start) / 60)
            b.end = nil
            b.plannedMin = max(b.plannedMin ?? 0, elapsed) + minutes
            try? store.update(b)
            announcedBlockEnd.remove(b.id)
            reloadBlocks()
            recompute()
        } else if var b = activeBlock, let planned = b.plannedMin {
            b.plannedMin = planned + minutes
            try? store.update(b)
            reloadBlocks()
        }
    }

    func blockHistory(days: Int = 14) -> [BlockInstance] {
        let end = clock.now()
        let start = end.addingTimeInterval(-Double(days) * 86_400)
        return store.blocks(from: start, to: end.addingTimeInterval(86_400)).sorted { $0.start > $1.start }
    }

    func saveCustomTemplate(_ t: BlockTemplate) {
        customTemplates.removeAll { $0.id == t.id }
        customTemplates.append(t)
        try? store.setValue(customTemplates, for: "customTemplates")
    }

    func deleteCustomTemplate(_ id: String) {
        customTemplates.removeAll { $0.id == id }
        try? store.setValue(customTemplates, for: "customTemplates")
    }

    func saveScheduledBlocks(_ blocks: [ScheduledBlock]) {
        scheduledBlocks = blocks
        try? store.setValue(blocks, for: "scheduledBlocks")
    }

    /// K5: recurring blocks start on their own.
    func runScheduledBlocks(_ t: Date) {
        guard isPro, activeBlock == nil else { return }
        let cal = dayCal.calendar
        let weekday = cal.component(.weekday, from: t)
        let minute = cal.component(.hour, from: t) * 60 + cal.component(.minute, from: t)
        for s in scheduledBlocks where s.weekdays.contains(weekday) {
            let key = "\(dayKey)-\(s.id)"
            guard !startedScheduled.contains(key), minute >= s.startMinute, minute < s.startMinute + s.durationMin,
                  let tpl = templates.first(where: { $0.id == s.templateID }) else { continue }
            startedScheduled.insert(key)
            let remaining = s.startMinute + s.durationMin - minute
            let b = BlockInstance(templateID: tpl.id, name: tpl.name, symbol: tpl.symbol, category: tpl.category, rewarded: tpl.rewarded,
                                  start: t, plannedMin: remaining, source: "schedule")
            insertBlock(b)
        }
    }

    func runCalendarBlocks(_ t: Date) {}

    // MARK: Away labelling (K6)

    func labelAway(_ prompt: AwayPrompt, template: BlockTemplate?, name: String?) {
        let b = BlockInstance(templateID: template?.id, name: template?.name ?? name ?? "Away", symbol: template?.symbol ?? "moon",
                              category: template?.category ?? .offline, rewarded: false, start: prompt.start, end: prompt.end,
                              plannedMin: nil, source: "away")
        _ = try? store.insert(b)
        awayPrompt = nil
        reloadBlocks()
        fillBlocks(upTo: prompt.end)
        recompute()
    }

    func discardAway() { awayPrompt = nil }

    // MARK: Classification (C3, C4)

    func setCategory(for item: TopItem, to category: ActivityCategory, applyToHistory: Bool) {
        let rule = item.host != nil
            ? ClassificationRule(kind: .host, pattern: item.host!, category: category)
            : ClassificationRule(kind: .app, pattern: item.bundleID, category: category)
        setRule(rule, applyToHistory: applyToHistory)
    }

    func setRule(_ rule: ClassificationRule, applyToHistory: Bool) {
        try? store.setRule(rule)
        rules = store.rules()
        if applyToHistory {
            try? store.rewriteCategories(itemKey: rule.pattern, to: rule.category, from: Date.distantPast)
            todaySlices = store.slices(from: dayCal.interval(containing: now).start, to: dayCal.interval(containing: now).end)
        }
        if newAppKeys.contains(rule.pattern) {
            newAppKeys.removeAll { $0 == rule.pattern }
            try? store.setValue(newAppKeys, for: "newApps", table: "meta")
        }
        classifiedToday += 1
        try? store.setValue(classifiedToday, for: "classified-\(dayKey)", table: "meta")
        recompute()
        updateMenuBar()
    }

    func removeRule(_ rule: ClassificationRule) {
        try? store.deleteRule(kind: rule.kind, pattern: rule.pattern)
        rules = store.rules()
        recompute()
    }

    /// "This is work" (C4): treat the current item as Productive for a while. The permanent rule is unchanged.
    func treatAsWork(minutes: Int?) {
        guard let bundle = frontBundleID else { return }
        let key = frontHost ?? bundle
        let t = clock.now()
        let end = minutes.map { t.addingTimeInterval(Double($0) * 60) } ?? dayCal.interval(containing: t).end
        tracker.flush(at: t)
        commitHeld()
        workOverrides.append(WorkOverride(interval: DateInterval(start: t, end: end), itemKey: key))
        coach.reclassified()
        presenter?.hideAll()
        recompute()
    }

    // MARK: Nudge responses (N2, N4)

    func backToWork() {
        let t = clock.now()
        coach.backToWork(now: t)
        presenter?.hideAll()
        if let id = lastProductiveBundleID, let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first {
            app.activate()
        }
    }

    func snoozeNudges() {
        coach.snooze(now: clock.now(), minutes: 10)
        presenter?.hideAll()
    }

    var extensionsLeft: Int { max(0, settings.extensionsPerDay - extensionsUsed) }

    func fiveMoreMinutes() {
        guard extensionsLeft > 0 else { return }
        extensionsUsed += 1
        try? store.setValue(extensionsUsed, for: "ext-\(dayKey)", table: "meta")
        coach.extend(now: clock.now(), minutes: 5)
        presenter?.hideAll()
    }

    func dismissCard() {
        coach.dismissCard(now: clock.now())
        presenter?.hideAll()
    }

    func hideFrontApp() {
        guard let id = frontBundleID else { return }
        NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.hide()
    }

    func evaluateCoach() {
        guard !demo else { return }
        let t = now
        let (_, meetings) = calendarWindows()
        let suppressed = isSuppressed(meetings: meetings)
        var meeting: UpcomingMeeting?
        if planActive, settings.calendarEnabled,
           let e = PlanLogic.upcomingMeeting(events: events, now: t, rules: planRules) {
            meeting = UpcomingMeeting(id: e.id, title: e.title, start: e.start)
        }
        let key = frontHost ?? frontBundleID
        let used = key.map { k in liveSlices.filter { $0.itemKey == k && $0.category != .offline }.reduce(0) { $0 + $1.duration } } ?? 0
        let cap = isPro ? key.flatMap { settings.appCaps[$0] } : nil
        var enabled = Set<BudgetThreshold>()
        if settings.notify50 { enabled.insert(.fifty) }
        if settings.notify80 { enabled.insert(.eighty) }
        if settings.notify100 { enabled.insert(.hundred) }
        let ctx = CoachContext(now: t, dayKey: dayKey, productiveMode: settings.productiveMode && status == .tracking,
                               suppressed: suppressed, frontKey: key, frontCategory: frontCategory, budget: budget,
                               level: effectiveLevel, graceDelay: Double(settings.graceDelaySec), enabledThresholds: enabled,
                               upcomingMeeting: meeting, frontItemMinutes: Int(used / 60), frontItemCapMin: cap)
        handle(coach.tick(ctx))
    }

    private func isSuppressed(meetings: [BlockWindow]) -> Bool {
        if activeBlock != nil { return true }
        if meetings.contains(where: { $0.interval.contains(now) }) { return true }
        if calendarWindows().blocks.contains(where: { $0.interval.contains(now) }) { return true }
        if let f = frontBundleID, settings.presentingBundleIDs.contains(f) { return true }
        if settings.respectDND, focusStatusAuthorized, INFocusStatusCenter.default.focusStatus.isFocused == true { return true }
        return false
    }

    private func handle(_ commands: [NudgeCommand]) {
        for c in commands {
            switch c {
            case .banner(let kind, let key):
                presenter?.showBanner(kind, itemKey: key)
            case .notify(let t):
                let left = budget.remainingMinutes
                switch t {
                case .fifty: notifier.post(id: "t50", title: "Half of today's budget used", body: "\(left) min left.", category: "budget")
                case .eighty: notifier.post(id: "t80", title: "80% of today's budget used", body: "\(left) min left.", category: "budget")
                case .hundred: notifier.post(id: "t100", title: "Budget used up", body: "Back to work?", category: "budget")
                }
            case .reminderCard:
                presenter?.showReminderCard()
            case .hideApp:
                hideFrontApp()
            }
        }
    }

    func notificationAction(_ a: Notifier.Action, ref: String) {
        switch a {
        case .extendBlock: extendBlock(minutes: 15)
        case .doneBlock: break
        case .backToWork: backToWork()
        case .snooze: snoozeNudges()
        case .openDashboard: break
        }
    }

    func trialNotices() {
        // One notification at the start of the last 3 days, only if notifications are on. None after the trial ends (P4).
        if case .trial(let left) = entitlements.status, left <= 3, entitlements.trial.lastDaysNotified != left, left == 3 {
            notifier.post(id: "trial3", title: "Pro trial ends in 3 days", body: "Your data and settings are kept either way.")
            entitlements.noteNotified(days: left)
        }
    }

    // MARK: Data controls (D4, S11)

    func deleteAllData() {
        tracker.flush(at: clock.now())
        held = nil
        try? store.deleteAllActivity()
        loadDay()
    }

    func deleteData(from: Date, to: Date) {
        held = nil
        try? store.deleteActivities(from: from, to: to)
        loadDay()
    }

    func deleteData(itemKey: String) {
        try? store.deleteActivities(itemKey: itemKey)
        loadDay()
    }

    func resetPlayful() {
        try? store.resetPlayfulLayer()
        streak = StreakState()
        loadRewards()
    }

    func exportFolderCSV(to url: URL, from: Date, to: Date, includeActivities: Bool) throws {
        try store.exportDailyCSV().write(to: url.appendingPathComponent("daily-summaries.csv"), atomically: true, encoding: .utf8)
        if includeActivities {
            try store.exportActivitiesCSV(from: from, to: to).write(to: url.appendingPathComponent("activities.csv"), atomically: true, encoding: .utf8)
        }
        try store.exportJSON(from: from, to: to).write(to: url.appendingPathComponent("focus-budget-export.json"))
    }

    // MARK: Pro gate (P2, P6)

    /// Turning on a Pro feature starts the trial the first time. Returns whether the feature may run.
    func unlock(_ feature: ProFeature) -> Bool {
        if entitlements.isPro { return true }
        return false
    }

    func startTrial() {
        entitlements.startTrialIfNeeded()
        applyTrackerConfig()
        recompute()
    }

    func requestFocusStatus() {
        Task {
            _ = await INFocusStatusCenter.default.requestAuthorization()
            focusStatusAuthorized = INFocusStatusCenter.default.authorizationStatus == .authorized
        }
    }
}

struct PauseRecord: Codable, Hashable { var start: Date; var end: Date }
