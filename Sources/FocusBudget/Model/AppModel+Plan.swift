import Foundation
import AppKit
import FBCore
import FBStore

// MARK: - Today plan (spec 5.9): calendar lane, focus windows, focus list, current task

extension AppModel {
    var currentTask: ReminderItem? { focusList.first(where: { $0.isNow })?.item }

    /// The accepted window that contains now, or the next one today.
    var currentWindow: FocusWindow? { windows.first { $0.state == .accepted && $0.start <= now && $0.end > now } }
    var nextEvent: PlanEvent? { events.filter { PlanLogic.isBusy($0, rules: planRules) && $0.start > now }.min { $0.start < $1.start } }

    func refreshPlan() {
        refreshAuthorization()
        planRefreshTask?.cancel()
        planRefreshTask = Task { [weak self] in
            guard let self else { return }
            await self.loadPlan()
        }
    }

    private func loadPlan() async {
        if demo { loadDemoPlan(); return }
        guard isPro else { events = []; reminders = []; windows = []; focusList = []; return }
        let interval = dayCal.interval(containing: now)
        if settings.calendarEnabled, calendarAccess == .granted {
            events = planService.events(in: interval, calendarIDs: settings.calendarIDs)
        } else { events = [] }
        await refreshReminders()
        recomputePlan()
        planLoaded = true
    }

    func refreshReminders() async {
        guard !demo, isPro, settings.remindersEnabled, remindersAccess == .granted else {
            if !demo { reminders = [] }
            return
        }
        reminders = await planService.incompleteReminders(listIDs: settings.listIDs)
        rebuildFocusList()
    }

    /// Windows: accepted ones from the store (shortened if events cut in), plus fresh suggestions (up to 3).
    func recomputePlan() {
        guard planActive, settings.calendarEnabled else { windows = []; return }
        let accepted = store.focusWindows(dayKey: dayKey).filter { $0.state == .accepted }
        var kept: [FocusWindow] = []
        for w in accepted {
            if let c = PlanLogic.clip(w, events: events, rules: planRules) { kept.append(c) }
        }
        if kept != accepted { try? store.replaceFocusWindows(dayKey: dayKey, windows: kept) }
        let ignored = Set(store.focusWindows(dayKey: dayKey).filter { $0.state == .ignored }.map(\.start))
        var suggestions = PlanLogic.suggestions(events: events, workStart: workStart, workEnd: workEnd, rules: planRules)
        suggestions = suggestions.filter { s in
            !ignored.contains(s.start) && !kept.contains { $0.interval.intersection(with: s.interval) != nil }
        }
        windows = (kept + suggestions).sorted { $0.start < $1.start }
        rebuildFocusList()
    }

    func acceptWindow(_ w: FocusWindow) {
        var all = store.focusWindows(dayKey: dayKey)
        all.removeAll { $0.start == w.start }
        all.append(FocusWindow(start: w.start, end: w.end, state: .accepted))
        try? store.replaceFocusWindows(dayKey: dayKey, windows: all)
        recomputePlan()
    }

    func ignoreWindow(_ w: FocusWindow) {
        var all = store.focusWindows(dayKey: dayKey)
        all.removeAll { $0.start == w.start }
        all.append(FocusWindow(start: w.start, end: w.end, state: .ignored))
        try? store.replaceFocusWindows(dayKey: dayKey, windows: all)
        recomputePlan()
    }

    func releaseWindow(_ w: FocusWindow) {
        var all = store.focusWindows(dayKey: dayKey)
        all.removeAll { $0.start == w.start }
        try? store.replaceFocusWindows(dayKey: dayKey, windows: all)
        recomputePlan()
    }

    /// An accepted window can turn Productive Mode on at its start (W2).
    func autoStartWindows(_ t: Date) {
        guard planActive, settings.autoProductiveMode else { return }
        for w in windows where w.state == .accepted && t >= w.start && t < w.start.addingTimeInterval(120) && !autoStartedWindows.contains(w.start) {
            autoStartedWindows.insert(w.start)
            if !settings.productiveMode { update { $0.productiveMode = true } }
        }
    }

    // MARK: Focus list (W7)

    var protectedTime: (protected: TimeInterval, elapsed: TimeInterval) {
        PlanLogic.protectedTime(windows: windows, slices: liveSlices, now: now)
    }

    var suggestedReminders: [ReminderItem] {
        let inList = Set(focusList.map(\.id))
        return ReminderItem.suggestions(reminders.filter { !inList.contains($0.id) }, now: now, calendar: dayCal.calendar)
    }

    func rebuildFocusList() {
        let rows = store.planItems(dayKey: dayKey).filter { $0.state == "open" }.sorted { $0.position < $1.position }
        var entries: [FocusListEntry] = []
        for (i, r) in rows.enumerated() {
            let item = (reminders + ownTasks).first { $0.id == r.reminderID } ?? (demo ? demoReminder(r.reminderID) : nil)
            entries.append(FocusListEntry(id: r.reminderID, item: item, focusSec: r.focusSec, isNow: i == 0))
        }
        // A completed or deleted reminder leaves the list within a few seconds; its counted time stays.
        let live = planLoaded
        if live, entries.contains(where: { $0.item == nil }) {
            let removed = rows.filter { r in !entries.contains { $0.id == r.reminderID && $0.item != nil } }
            var keep = rows.filter { r in entries.contains { $0.id == r.reminderID && $0.item != nil } }
            for (i, _) in keep.enumerated() { keep[i].position = i }
            let gone = removed.map { Store.PlanItemRow(reminderID: $0.reminderID, position: 99, focusSec: $0.focusSec, state: "removed") }
            try? store.savePlanItems(dayKey: dayKey, items: keep + gone)
            entries = keep.enumerated().map { i, r in
                FocusListEntry(id: r.reminderID, item: (reminders + ownTasks).first { $0.id == r.reminderID } ?? (demo ? demoReminder(r.reminderID) : nil), focusSec: r.focusSec, isNow: i == 0)
            }
        }
        focusList = entries
    }

    func addToFocusList(_ item: ReminderItem) {
        guard focusList.count < 3 else { toast = "The focus list holds up to 3 tasks."; return }
        var rows = store.planItems(dayKey: dayKey)
        guard !rows.contains(where: { $0.reminderID == item.id && $0.state == "open" }) else { return }
        rows.removeAll { $0.reminderID == item.id }
        rows.append(.init(reminderID: item.id, position: focusList.count, focusSec: 0, state: "open"))
        try? store.savePlanItems(dayKey: dayKey, items: rows)
        if demo { demoExtraReminders.append(item) }
        rebuildFocusList()
    }

    func removeFromFocusList(_ id: String) {
        var rows = store.planItems(dayKey: dayKey)
        rows.removeAll { $0.reminderID == id }
        for i in rows.indices { rows[i].position = i }
        try? store.savePlanItems(dayKey: dayKey, items: rows)
        rebuildFocusList()
    }

    func moveFocusItem(from: IndexSet, to: Int) {
        var rows = store.planItems(dayKey: dayKey).filter { $0.state == "open" }.sorted { $0.position < $1.position }
        rows.move(fromOffsets: from, toOffset: to)
        for i in rows.indices { rows[i].position = i }
        let others = store.planItems(dayKey: dayKey).filter { $0.state != "open" }
        try? store.savePlanItems(dayKey: dayKey, items: rows + others)
        rebuildFocusList()
    }

    func markDone(_ id: String) {
        if ownTasks.contains(where: { $0.id == id }) { removeFromFocusList(id); return }
        guard settings.markDoneEnabled, planService.markDone(id: id) else { return }
        removeFromFocusList(id)
        reminders.removeAll { $0.id == id }
    }

    /// W9: productive time accrues to the current task while Productive Mode is on. Stored as identifier plus seconds.
    func accrueTaskTime(_ slices: [TimeSlice]) {
        guard planActive, settings.productiveMode, let id = focusList.first?.id else { return }
        let sec = Int(slices.filter { $0.category == .productive }.reduce(0) { $0 + $1.duration })
        guard sec > 0 else { return }
        try? store.addFocusSeconds(dayKey: dayKey, reminderID: id, seconds: sec)
        if let i = focusList.firstIndex(where: { $0.id == id }) { focusList[i].focusSec += sec }
    }

    /// Time per task for the last 14 days (W9).
    func taskHistory() -> [(title: String, seconds: Int)] {
        let since = dayCal.key(dayKey, offsetBy: -14)
        var totals: [String: Int] = [:]
        for r in store.recentPlanItems(since: since) { totals[r.reminderID, default: 0] += r.focusSec }
        return totals.map { id, sec in
            let title = reminders.first { $0.id == id }?.title ?? focusList.first { $0.id == id }?.item?.title ?? "Removed task"
            return (title, sec)
        }.sorted { $0.seconds > $1.seconds }
    }

    var planHeadline: String {
        let accepted = windows.filter { $0.state == .accepted }.count
        let total = windows.count
        if total == 0 { return "No focus windows left today." }
        return "You have \(total) focus \(total == 1 ? "window" : "windows") today. \(accepted) \(accepted == 1 ? "is" : "are") protected."
    }

    var planSubline: String {
        var parts: [String] = []
        if let e = nextEvent { parts.append("Your \(e.title) starts at \(FBFormat.hhmm(e.start, calendar: dayCal.calendar)).") }
        if let w = currentWindow {
            let m = max(1, Int(w.end.timeIntervalSince(now) / 60))
            parts.append("Your current window ends in \(m) \(m == 1 ? "minute" : "minutes").")
        }
        return parts.joined(separator: " ")
    }

    // MARK: Permission flows (Q4)

    func connectCalendar() async {
        // macOS asks only once. After a no, only System Settings can change it.
        if planService.calendarAccess() == .denied { refreshAuthorization(); PlanService.openPrivacySettings(calendar: true); return }
        let ok = await PermissionAsk.run { await planService.requestCalendar() }
        refreshAuthorization()
        if ok {
            let cals = planService.calendars()
            update { s in
                s.calendarEnabled = true
                if s.calendarIDs.isEmpty { s.calendarIDs = cals.map(\.id) }
            }
            startTrialIfFirstProUse()
        }
        refreshPlan()
    }

    func connectReminders() async {
        if planService.remindersAccess() == .denied { refreshAuthorization(); PlanService.openPrivacySettings(calendar: false); return }
        let ok = await PermissionAsk.run { await planService.requestReminders() }
        refreshAuthorization()
        if ok {
            let lists = planService.reminderLists()
            update { s in
                s.remindersEnabled = true
                if s.listIDs.isEmpty { s.listIDs = lists.map(\.id) }
            }
            startTrialIfFirstProUse()
        }
        refreshPlan()
    }

    /// Back from System Settings, perhaps with another answer.
    func recheckPermissions() {
        guard !demo, calendarAccess != planService.calendarAccess() || remindersAccess != planService.remindersAccess() else { return refreshAuthorization() }
        refreshPlan()
    }

    func startTrialIfFirstProUse() { startTrial() }

    func reloadCalendarRules() { calendarRules = store.calendarRules() }

    func disconnectCalendar() { update { $0.calendarEnabled = false }; events = []; windows = [] }
    func disconnectReminders() { update { $0.remindersEnabled = false }; reminders = []; focusList = [] }
}
