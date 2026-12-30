import AppKit
import FBCore
import FBStore

// MARK: - Commands typed to the character (spec CH15, CH16). Every row says what it does before it does it.

struct CommandRow { var title: String; var detail: String; var command: Command }

/// One short line. A button can lead to another line.
struct CommandAnswer {
    var text: String
    var seconds = 4.0
    var feeling = CrewFeeling.happy
    var buttons: [(title: String, act: () -> CommandAnswer?)] = []
    /// When the line has been read.
    var after: (() -> Void)?
}

extension AppModel {
    private var commandFacts: CommandFacts { CommandFacts(blocks: templates, running: activeBlock != nil, paused: isPaused, companion: settings.crewOn) }
    private func time(_ d: Date) -> String { FBFormat.hhmm(d, calendar: dayCal.calendar) }
    private func count(_ n: Int, _ one: String) -> String { "\(n) \(one)\(n == 1 ? "" : "s")" }

    func commandRows(_ text: String) -> [CommandRow] {
        CommandParser.parse(text, commandFacts).filter { $0 != .hide || settings.crewOn }.map { c in
            let (title, detail) = words(c)
            return CommandRow(title: title, detail: detail, command: c)
        }
    }

    private func words(_ c: Command) -> (String, String) {
        let t = clock.now()
        switch c {
        case .block(let b, let m): return ("Start \(b.name)", "\(FBFormat.spoken(Double(m) * 60)), until \(time(t.addingTimeInterval(Double(m) * 60)))")
        case .stop: return activeBlock.map { ("End \($0.name)", "Started at \(time($0.start))") } ?? ("End what is running", "Nothing is running")
        case .pause(let m): return ("Pause tracking", m.map { "Until \(time(t.addingTimeInterval(Double($0) * 60)))" } ?? "Until you say resume")
        case .resume: return ("Resume tracking", isPaused ? "" : "Not paused")
        case .left: return ("How much is left?", "Distraction budget")
        case .next: return ("What’s next?", planActive ? "From your plan" : "")
        case .task(let s): return ("Add “\(s)”", !planActive ? "Needs the plan" : focusList.count < 3 ? "To today’s list" : "Today’s list is full")
        case .more(let m): return ("Add \(count(m, "minute")) to today", "Makes it \(budgetMinToday + m)")
        case .hide: return crewHidden ? ("Bring \(settings.crewLook.name) back", "") : ("Hide for an hour", "Back at \(time(t.addingTimeInterval(3600)))")
        case .go(.sit): return ("Sit down", "On a window")
        case .go(.work): return ("Work next to me", "Laptop out")
        case .go(.come): return ("Come here", "Nearest place to stand")
        case .go(.elsewhere): return ("Go somewhere else", "")
        case .stay: return ("Stay there", "Stops moving around")
        case .open(let s): return ("Open \(DashboardSection(rawValue: s)?.title ?? s)", "")
        }
    }

    /// The only place that carries out a command.
    func carryOut(_ c: Command) -> CommandAnswer {
        switch c {
        case .block(let b, let m): return begin(b, m)
        case .stop:
            guard let name = activeBlock?.name else { return CommandAnswer(text: "Nothing is running.", feeling: .calm) }
            breakSession == nil ? endBlock() : endBreak()
            return CommandAnswer(text: "\(name) is done.", feeling: .proud)
        case .pause(let m):
            let before = pausedUntil
            m.map { pause(minutes: $0) } ?? pauseUntilResumed()
            return CommandAnswer(text: m == nil ? "Paused. Say “resume” when you’re back." : "Paused until \(time(pausedUntil ?? now)).", seconds: 6, feeling: .calm,
                                 buttons: [undo("Tracking again.") { [weak self] in if let before, before > Date() { self?.pausedUntil = before } else { self?.resume() } }])
        case .resume:
            guard isPaused, let until = pausedUntil else { return CommandAnswer(text: "It isn’t paused.", feeling: .calm) }
            resume()
            return CommandAnswer(text: "Tracking again.", seconds: 6, buttons: [undo("Paused again.") { [weak self] in self?.pauseAgain(until: until) }])
        case .left:
            let over = Int(budget.overBySec / 60)
            if budget.level == .exceeded { return CommandAnswer(text: over < 1 ? "That’s all \(budget.budgetMinutes) used." : "\(count(over, "minute")) over today’s \(budget.budgetMinutes).", seconds: 5, feeling: .calm) }
            return CommandAnswer(text: "\(count(budget.remainingMinutes, "minute")) left of \(budget.budgetMinutes).", seconds: 5)
        case .next: return CommandAnswer(text: whatIsNext, seconds: 6)
        case .task(let s): return addTask(s)
        case .more(let m): return more(m)
        case .hide:
            if crewHidden { hideCrewForAnHour(); return CommandAnswer(text: "Back.", seconds: 2) }
            return CommandAnswer(text: "See you at \(time(clock.now().addingTimeInterval(3600))).", seconds: 1.4, feeling: .calm, after: { [weak self] in if self?.crewHidden == false { self?.hideCrewForAnHour() } })
        case .go(let w):
            if crewHidden { hideCrewForAnHour() }
            let go: () -> Void = { [weak self] in self?.crew?.go(w) }
            guard settings.crewRange.staysOnScreen else {
                return CommandAnswer(text: "I only come out for reminders.", seconds: 6, feeling: .calm, buttons: [("Keep me on screen", { [weak self] in
                    self?.update { $0.crewRange = .perch }
                    return CommandAnswer(text: "I’ll stay on screen.", seconds: 1.6, after: go)
                })])
            }
            // It says something itself when it is there.
            return CommandAnswer(text: "", after: go)
        case .stay:
            let before = settings.crewPace
            update { $0.crewPace = .never }
            return CommandAnswer(text: "I’ll stay here.", seconds: 5, feeling: .calm, buttons: before == .never ? [] : [undo("I’ll move around again.") { [weak self] in self?.update { $0.crewPace = before } }])
        case .open(let s):
            guard let section = DashboardSection(rawValue: s) else { return CommandAnswer(text: CommandParser.example) }
            dashboardSection = section
            NotificationCenter.default.post(name: .fbOpenDashboard, object: nil)
            return CommandAnswer(text: "Opening \(section.title).", seconds: 2.5)
        }
    }

    private func undo(_ text: String = "Undone.", _ act: @escaping () -> Void) -> (title: String, act: () -> CommandAnswer?) {
        ("Undo", { act(); return CommandAnswer(text: text, seconds: 2, feeling: .calm) })
    }

    private func begin(_ b: BlockTemplate, _ m: Int) -> CommandAnswer {
        if breakSession != nil { endBreak() }
        let before = activeBlock, pause = isPaused ? pausedUntil : nil
        if pause != nil { resume() }
        startBlock(b, minutes: m)
        guard let made = activeBlock, let end = made.plannedEnd else { return CommandAnswer(text: "That didn’t start. Try it in Blocks.", feeling: .calm) }
        return CommandAnswer(text: "\(b.name) until \(time(end)).", seconds: 6, buttons: [undo(before == nil ? "Stopped. Nothing was saved." : "Back to \(before!.name).") { [weak self] in
            self?.takeBack(made, restoring: before)
            if let pause { self?.pauseAgain(until: pause) }
        }])
    }

    private func more(_ m: Int) -> CommandAnswer {
        // In Strict the character is no way around the daily limit of the button.
        let limited = effectiveLevel == .strict, was = budgetMinToday
        guard !limited || extensionsLeft > 0 else { return CommandAnswer(text: "No more extensions today.", feeling: .calm) }
        return CommandAnswer(text: "That makes \(was + m) minutes today, instead of \(was). Add them?", seconds: 14, feeling: .curious, buttons: [
            ("Add \(m)", { [weak self] in
                guard let self else { return nil }
                self.addToBudget(m, extension: limited ? 1 : 0)
                return CommandAnswer(text: "\(self.count(self.budget.remainingMinutes, "minute")) left now.", seconds: 6, feeling: .calm, buttons: [self.undo { [weak self] in self?.addToBudget(-m, extension: limited ? -1 : 0) }])
            }),
            ("Keep \(was)", { CommandAnswer(text: "Staying at \(was).", seconds: 2.5, feeling: .calm) })])
    }
    /// For today only.
    private func addToBudget(_ m: Int, extension n: Int) {
        extraBudgetMin = max(0, extraBudgetMin + m)
        try? store.setValue(extraBudgetMin, for: "extra-\(dayKey)", table: "meta")
        if n != 0 { extensionsUsed = max(0, extensionsUsed + n); try? store.setValue(extensionsUsed, for: "ext-\(dayKey)", table: "meta") }
        recompute(); updateMenuBar()
    }

    private func addTask(_ title: String) -> CommandAnswer {
        guard planActive else { return CommandAnswer(text: "Today’s list is part of the plan. Set it up under Plan.", seconds: 6, feeling: .calm, buttons: [("Open Plan", { [weak self] in self?.carryOut(.open("plan")) })]) }
        guard focusList.count < 3 else { return CommandAnswer(text: "Today’s list holds three. Take one off first.", feeling: .calm) }
        let item = ReminderItem(id: "own-\(UUID().uuidString)", title: title, listName: "", due: nil)
        ownTasks.append(item)
        addToFocusList(item)
        return CommandAnswer(text: "Added. \(focusList.count) on today’s list.", seconds: 6, buttons: [undo("Taken off the list.") { [weak self] in self?.removeFromFocusList(item.id) }])
    }

    private var whatIsNext: String {
        let event = planActive ? nextEvent.map { "\($0.title) at \(time($0.start))." } : nil, task = planActive ? currentTask?.title : nil
        return switch (event, task) {
        case (let e?, let t?): "\(e) Until then: \(t)."
        case (let e?, nil): e
        case (nil, let t?): "First on the list: \(t)."
        default: "Nothing planned for the rest of today."
        }
    }
}
