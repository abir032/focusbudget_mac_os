import Foundation
import AppKit
import FBCore
import FBStore

// The Crew: facts for the director, messages in, answers out.

@MainActor
protocol CrewPresenter: AnyObject {
    func say(_ m: CrewMessage)
    func showCard(_ m: CrewMessage)
    func hideAll()
    func refresh()
    func openBreak()
    func openStartBlock()
    func openCommands()
    /// Asked to go somewhere.
    func go(_ w: CrewWish)
    /// Just switched on.
    func greet()
    func closeBreak()
}

extension AppModel {
    // MARK: Activity corner (CH12)

    var workedWithoutBreak: TimeInterval { ActivityPicker.workedWithoutBreak(liveSlices, now: now) }
    var minutesToMeeting: Double? {
        guard planActive, settings.calendarEnabled else { return nil }
        return events.filter { !$0.isAllDay && $0.start > now && PlanLogic.isBusy($0, rules: planRules) }.map { $0.start.timeIntervalSince(now) / 60 }.min()
    }
    var suggestionsOff: Bool { !settings.activityCorner || notTodayKey == dayKey }
    var suggestedActivity: CrewActivity? {
        guard !suggestionsOff, activeBlock == nil else { return nil }
        return ActivityPicker.pick(worked: workedWithoutBreak, minutesToMeeting: minutesToMeeting, hasFocusList: currentTask != nil)
    }
    func noSuggestionsToday() { notTodayKey = dayKey; try? store.setValue(dayKey, for: "notToday", table: "meta") }

    func activityWords(_ a: CrewActivity?) -> (title: String, detail: String) {
        let worked = max(1, Int(workedWithoutBreak / 60)), work = "You’ve been working for \(FBFormat.spoken(Double(worked) * 60))."
        switch a {
        case .stretch: return ("Stretch for two minutes?", work)
        case .water:
            if let m = minutesToMeeting, m <= 10 { return ("Get some water?", "Your next meeting starts in \(Int(m.rounded(.up))) minutes.") }
            return ("Get some water?", work)
        case .walk:
            let title = settings.crewLook.wheelchair ? "Ten minutes of air?" : "Walk for ten minutes?"
            if let e = nextEvent { return (title, "You’d be back before \(FBFormat.hhmm(e.start, calendar: dayCal.calendar)).") }
            return (title, work)
        case .task: return (currentTask.map { "Next: \($0.title)" } ?? "Next task", currentWindow.map { "This focus window ends at \(FBFormat.hhmm($0.end, calendar: dayCal.calendar))." } ?? "First on your focus list.")
        case nil: return (activeBlock.map { "\($0.name) is running" } ?? "Nothing to suggest", activeBlock == nil ? "Carry on." : "Reminders are off until it ends.")
        }
    }

    // MARK: Guided break (CH13)

    func startActivity(_ a: CrewActivity) {
        if a == .task { backToWork(); return }
        if activeBlock != nil { endBlock() }
        breakSession = BreakSession(a, wheelchair: settings.crewLook.wheelchair)
        startBlock(BlockTemplate(id: "activity-\(a.rawValue)", name: a.label(wheelchair: settings.crewLook.wheelchair), symbol: a.symbol, defaultMin: a.minutes ?? 1), minutes: nil)
        crew?.openBreak()
    }
    /// Ends without a word about it.
    func endBreak() {
        guard breakSession != nil else { return }
        breakSession = nil
        if activeBlock?.templateID?.hasPrefix("activity-") == true { endBlock() }
        crew?.closeBreak()
    }

    // MARK: Messages

    /// Facts at this moment. Reads only how long ago a key or button was pressed, never which.
    func crewFacts() -> CrewFacts {
        let any = CGEventType(rawValue: ~0)!
        let typed = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
        return CrewFacts(now: now, dayKey: dayKey, crewOn: settings.crewOn, range: settings.crewRange, topics: Set(settings.crewTopics),
                         mayAppear: PresencePolicy.mayBeSeen(presenceFacts) && !DeskSurfaces.fullScreenAppInFront && !calendarMeeting && !Power.saving
                            && (activeBlock == nil || director.queue.first?.kind == .blockDone),
                         secondsSinceInput: typed)
    }

    /// A block for concentrated work at the Mac.
    var focusing: Bool { activeBlock.map { b in ["focus", "reading", "study"].contains(b.templateID) } ?? false }

    /// What decides whether it may move by itself. Reads only how long ago a key, the wheel or a drag was used.
    func roamFacts(seated: Bool, laptop: Bool, still: Bool) -> RoamFacts {
        let used = [CGEventType.keyDown, .scrollWheel, .leftMouseDragged].map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
        return RoamFacts(now: Date(), pace: settings.crewPace, secondsSinceInput: used, quiet: inMeeting || inDoNotDisturb, saving: still, focusing: focusing, seated: seated, laptop: laptop)
    }

    /// Everything that decides whether it may be on screen.
    var presenceFacts: PresenceFacts {
        var f = PresenceFacts()
        f.crewOn = settings.crewOn; f.range = settings.crewRange; f.hidden = crewHidden
        f.fullScreen = DeskSurfaces.fullScreenAppInFront; f.overFullScreen = settings.crewOverFullScreen
        f.presenting = NSWorkspace.shared.frontmostApplication?.bundleIdentifier.map(settings.presentingBundleIDs.contains) ?? false
        f.guidedBreak = breakSession != nil; f.shownInApp = StageCrewNSView.inFront
        return f
    }

    var crewHidden: Bool { (crewHiddenUntil ?? .distantPast) > now }
    func hideCrewForAnHour() { crewHiddenUntil = crewHidden ? nil : now.addingTimeInterval(3600); crew?.refresh() }

    func send(_ m: CrewMessage) { director.add(m); runDirector() }

    func runDirector() {
        guard !director.queue.isEmpty else { return }
        for d in director.next(crewFacts()) {
            switch d {
            case .inPerson(let m): log(m, "sent"); crew?.say(m)
            case .card(let m): crew?.showCard(m)
            case .notification(let m): notify(m)
            }
        }
    }

    private func notify(_ m: CrewMessage) {
        let b = budget
        switch m.kind {
        case .threshold: notifier.post(id: "budget", title: "\(b.remainingMinutes) minutes left today", body: "\(b.usedMinutes) of \(b.budgetMinutes) used.", category: "open")
        case .usedUp: notifier.post(id: "budget", title: "That’s today’s \(b.budgetMinutes) minutes", body: m.lines.dropFirst().joined(separator: " "), category: "budget")
        case .meeting:
            let mins = max(1, Int((minutesToMeeting ?? 10).rounded(.up)))
            notifier.post(id: "meeting", title: String(m.lines[0].dropLast()), body: "It starts in \(mins) \(mins == 1 ? "minute" : "minutes").", category: "ok")
        case .blockDone: notifier.post(id: "block", title: m.lines[0].replacingOccurrences(of: "’s done.", with: " finished"), body: "Ready to get back?", category: "blockEnd")
        case .drift, .cap: notifier.post(id: "drift", title: m.lines[0], body: m.lines.dropFirst().joined(separator: " "), category: "budget")
        default: notifier.post(id: "crew", title: m.lines[0], body: m.lines.dropFirst().joined(separator: " "), category: "ok")
        }
    }

    /// Counts only, for 14 days (spec 5.10, Privacy).
    private func log(_ m: CrewMessage, _ what: String) { store.countDelivery(dayKey: dayKey, topic: m.kind.topic.rawValue, event: what) }

    func crewFinished(_ m: CrewMessage, _ e: CrewDirector.Ending) {
        director.finished(e)
        if e != .cancelled { log(m, e.rawValue) }
        if e == .ignored, m.kind == .usedUp { coach.dismissCard(now: clock.now()) }
    }

    func answer(_ m: CrewMessage, _ a: CrewAnswer) {
        if director.current?.id == m.id { crewFinished(m, .answered) }
        crew?.hideAll()
        switch a {
        case .backToWork, .startTask: backToWork()
        case .thisIsWork: treatAsWork(minutes: 60)
        case .fiveMore: fiveMoreMinutes()
        case .fifteenMore: extendBlock(minutes: 15)
        case .takeBreak: startActivity(.stretch)
        case .gotIt, .notNow, .later: break
        }
    }

    func dismiss(_ m: CrewMessage) {
        if director.current?.id == m.id { crewFinished(m, .ignored) } else if m.kind == .usedUp { coach.dismissCard(now: clock.now()) }
        crew?.hideAll()
    }

    /// Productive Mode comes on when work hours begin. Turning it off by hand lasts until the next morning.
    func modeByWorkHours() {
        let inside = inWorkHours && !dayCal.calendar.isDateInWeekend(now)
        defer { wasInWorkHours = inside }
        if settings.modeInWorkHours, wasInWorkHours == false, inside, !settings.productiveMode { update { $0.productiveMode = true } }
    }

    /// Break, task and focus window messages that no other part of the app makes.
    func crewMinute() {
        guard !demo, settings.productiveMode, status == .tracking, activeBlock == nil else { return }
        if settings.breakReminders, workedWithoutBreak >= 90 * 60, breakSaidAt.map({ now.timeIntervalSince($0) > 90 * 60 }) ?? true, (minutesToMeeting ?? 60) > 5 {
            breakSaidAt = now
            send(CrewLines.breakDue(minutes: Int(workedWithoutBreak / 60), now: now))
        }
        // In a meeting the end of the window is no news.
        if !inMeeting, let w = windows.last(where: { $0.state == .accepted && $0.end <= now && now.timeIntervalSince($0.end) < 180 }), windowEndSaidFor.insert(w.end).inserted {
            send(CrewLines.windowEnd(now: now))
        }
        if let w = currentWindow, let t = currentTask, now.timeIntervalSince(w.start) < 180, !taskSaidFor.contains(w.start) {
            taskSaidFor.insert(w.start)
            send(CrewLines.task(t.title, until: FBFormat.hhmm(w.end, calendar: dayCal.calendar), now: now))
        }
    }

    private var calendarMeeting: Bool { calendarWindows().meetings.contains { $0.interval.contains(now) } }
    /// A meeting in the calendar, or a Meeting or Call block. Another block means you are somewhere else.
    var inMeeting: Bool { activeBlock.map { ["meeting", "call"].contains($0.templateID) } ?? calendarMeeting }

    /// What runs now and the seconds left, or the seconds so far when it has no end (CH17).
    var runningNow: (name: String, seconds: Double)? {
        if let b = activeBlock { return (b.name, b.plannedEnd.map { $0.timeIntervalSince(now) } ?? now.timeIntervalSince(b.start)) }
        let calendar = calendarWindows()
        return (calendar.meetings + calendar.blocks).first { $0.interval.contains(now) }.map { ($0.name, $0.interval.end.timeIntervalSince(now)) }
    }

    /// Follows what you are doing: laptop while you focus, headphones in a meeting, away with a bag in a block, asleep after hours (CH7).
    var crewAlongside: CrewAct {
        if inMeeting { return .gesture(.sit) }
        if let b = activeBlock { return .gesture(b.templateID == "walk" ? .walk : .bag) }
        if status == .paused { return .gesture(.sit) }
        if settings.workHours.endMinute > 0, now > workEnd.addingTimeInterval(3600) || now < workStart.addingTimeInterval(-3600) { return .gesture(.sleep) }
        if settings.productiveMode, frontCategory == .productive { return .gesture(.work) }
        return .gesture(.stand)
    }
}
