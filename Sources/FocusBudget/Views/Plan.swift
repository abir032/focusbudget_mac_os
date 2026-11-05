import SwiftUI
import FBCore

/// Plan screen (UI guideline 9.8): three lanes on one time axis, the focus list, protected focus time.
/// Events are neutral gray, windows are outlines, only productive time inside a window is filled.
struct PlanView: View {
    @Environment(AppModel.self) private var model
    @State private var showTable = false
    @State private var showAdd = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if !model.settings.calendarEnabled && !model.settings.remindersEnabled {
                    ContentUnavailableView {
                        Label("Connect Calendar or Reminders", systemImage: "calendar.badge.clock")
                    } description: {
                        Text("Focus Budget reads your calendar to find free stretches and your reminders to name the task to return to. Nothing is requested until you press the button.")
                    } actions: {
                        Button("Open plan settings") { model.settingsTab = .plan; model.dashboardSection = .settings }.buttonStyle(.glass)
                    }
                } else {
                    if model.settings.calendarEnabled {
                        if model.calendarAccess != .granted && !model.demo { accessOff("Calendar", calendar: true) } else { lanes }
                    }
                    HStack(alignment: .top, spacing: 44) {
                        if model.settings.remindersEnabled {
                            if model.remindersAccess != .granted && !model.demo { accessOff("Reminders", calendar: false).frame(maxWidth: .infinity, alignment: .leading) }
                            else { focusList.frame(maxWidth: .infinity, alignment: .leading) }
                        } else { Spacer() }
                        protected.frame(width: 270, alignment: .leading)
                    }
                    taskHistory
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 24)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 32) {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.settings.calendarEnabled ? model.planHeadline : "Your focus list").font(.title3.weight(.semibold))
                if !model.planSubline.isEmpty { Text(model.planSubline).foregroundStyle(.secondary) }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 14) {
                    if model.settings.calendarEnabled { Text("Calendar: \(calendarNames)").foregroundStyle(.secondary) }
                    if model.settings.remindersEnabled { Text("Reminders: \(listNames)").foregroundStyle(.secondary) }
                    Button("Manage") { model.settingsTab = .plan; model.dashboardSection = .settings }.buttonStyle(.plain).foregroundStyle(Color.accentColor).fontWeight(.medium)
                }
                Label("Read-only. Titles are never stored.", systemImage: "lock").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var calendarNames: String {
        if model.demo { return "Work, Personal" }
        let names = model.planService.calendars().filter { model.settings.calendarIDs.contains($0.id) }.map(\.title)
        return names.isEmpty ? "none chosen" : names.joined(separator: ", ")
    }
    private var listNames: String {
        if model.demo { return "Work" }
        let names = model.planService.reminderLists().filter { model.settings.listIDs.contains($0.id) }.map(\.title)
        return names.isEmpty ? "none chosen" : names.joined(separator: ", ")
    }

    private func accessOff(_ name: String, calendar: Bool) -> some View {
        HStack {
            Text("\(name) access is off").foregroundStyle(.secondary)
            Button("Open System Settings") { PlanService.openPrivacySettings(calendar: calendar) }.buttonStyle(.glass)
        }
    }

    // MARK: Lanes

    private var axis: (start: Date, end: Date) {
        let cal = model.dayCal.calendar
        var start = model.workStart.addingTimeInterval(-3600)
        var end = model.workEnd.addingTimeInterval(3600)
        if let e = model.events.filter({ !$0.isAllDay }).map(\.start).min() { start = min(start, e) }
        if let e = model.events.filter({ !$0.isAllDay }).map(\.end).max() { end = max(end, e.addingTimeInterval(1800)) }
        if let f = model.liveSlices.first?.start { start = min(start, f) }
        let s = cal.dateInterval(of: .hour, for: start)?.start ?? start
        let e = cal.dateInterval(of: .hour, for: end).map { $0.end } ?? end
        return (s, max(e, s.addingTimeInterval(4 * 3600)))
    }

    private var lanes: some View {
        let (start, end) = axis
        return VStack(alignment: .leading, spacing: 6) {
            HStack { Spacer(); Toggle("Show as table", isOn: $showTable).toggleStyle(.button).controlSize(.small) }
            if showTable { laneTable } else {
                HStack(alignment: .top, spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        Text("Calendar").offset(y: 28)
                        Text("Focus windows").offset(y: 100)
                        Text("Your day").offset(y: 166)
                    }
                    .font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 96, height: 215, alignment: .topLeading)
                    GeometryReader { g in laneContent(W: g.size.width, start: start, end: end) }
                    .frame(height: 220)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(laneAccessibility)
                }
            }
        }
    }

    private func laneContent(W: CGFloat, start: Date, end: Date) -> some View {
        let span = end.timeIntervalSince(start)
        func x(_ d: Date) -> CGFloat { W * d.timeIntervalSince(start) / span }
        func w(_ a: Date, _ b: Date) -> CGFloat { max(2, W * b.timeIntervalSince(a) / span) }
        return ZStack(alignment: .topLeading) {
            ticks(start: start, end: end, width: W)
            calendarLane(x: x, w: w)
            windowsLane(x: x, w: w)
            ribbonLane(start: start, end: end, width: W, x: x, w: w)
            // Now line through all three lanes.
            if model.now >= start && model.now <= end {
                Rectangle().fill(Color.primary).frame(width: 1.5, height: 180).offset(x: x(model.now), y: 18)
                Text("Now \(FBFormat.hhmm(model.now))").font(.system(size: 11, weight: .semibold)).monospacedDigit()
                    .offset(x: min(max(0, x(model.now) - 28), W - 60), y: 202)
            }
        }
    }

    private func ticks(start: Date, end: Date, width: CGFloat) -> some View {
        let span = end.timeIntervalSince(start)
        let hours = Array(stride(from: start, to: end, by: 3600))
        return ZStack(alignment: .topLeading) {
            ForEach(hours, id: \.self) { h in
                let x = width * h.timeIntervalSince(start) / span
                Text(String(format: "%02d", Calendar.current.component(.hour, from: h))).font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                    .frame(width: 28).offset(x: x - 14)
                Rectangle().fill(FB.hairline).frame(width: 0.5, height: 190).offset(x: x, y: 18)
            }
        }
    }

    private func calendarLane(x: @escaping (Date) -> CGFloat, w: @escaping (Date, Date) -> CGFloat) -> some View {
        let events = model.events.filter { !$0.isAllDay && PlanLogic.isBusy($0, rules: model.planRules) }
        var rows: [String: Int] = [:]
        var lastEnd: [CGFloat] = [-100, -100]
        for e in events.sorted(by: { $0.start < $1.start }) {
            let left = x(e.start)
            let r = left > lastEnd[0] ? 0 : 1
            rows[e.id] = r
            lastEnd[r] = left + CGFloat(max(e.title.count, 14)) * 6.6 + 10
        }
        return ZStack(alignment: .topLeading) {
            ForEach(events) { e in
                let rule = PlanLogic.matchingRule(title: e.title, rules: model.calendarRules)
                let tpl = rule.flatMap { r in model.templates.first { $0.id == r.templateID } }
                Capsule().fill(FB.eventGray).frame(width: w(e.start, e.end) - 2, height: 26)
                    .overlay(alignment: .leading) {
                        if let tpl, w(e.start, e.end) > 36 { Image(systemName: tpl.symbol).font(.system(size: 12)).foregroundStyle(.white).padding(.leading, 9) }
                    }
                    .offset(x: x(e.start), y: 24)
                    .help("\(e.title), \(FBFormat.hhmm(e.start)) to \(FBFormat.hhmm(e.end))")
                VStack(alignment: .leading, spacing: 0) {
                    Text(e.title).fontWeight(.medium).lineLimit(1).frame(maxWidth: 150, alignment: .leading)
                    Text("\(FBFormat.hhmm(e.start)) to \(FBFormat.hhmm(e.end))").font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                }
                .font(.system(size: 12)).offset(x: x(e.start), y: 54 + CGFloat(rows[e.id] ?? 0) * 0)
                .opacity((rows[e.id] ?? 0) == 0 ? 1 : 0.0)
                if (rows[e.id] ?? 0) == 1 {
                    Text(e.title).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 110, alignment: .leading)
                        .offset(x: x(e.start), y: 74 - 2)
                }
            }
        }
    }

    private func windowsLane(x: @escaping (Date) -> CGFloat, w: @escaping (Date, Date) -> CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(model.windows) { win in
                let accepted = win.state == .accepted
                windowOutline(accepted: accepted)
                    .frame(width: w(win.start, win.end), height: 26).offset(x: x(win.start), y: 96)
                    .help("\(accepted ? "Protected" : "Suggested") focus window, \(FBFormat.hhmm(win.start)) to \(FBFormat.hhmm(win.end))")
                    .contextMenu { if accepted { Button("Release window") { model.releaseWindow(win) } } else { Button("Ignore") { model.ignoreWindow(win) } } }
                if accepted {
                    ForEach(productiveInside(win), id: \.0) { a, b in
                        Capsule().fill(FB.Data.productive).frame(width: w(a, b) - 1, height: 16).offset(x: x(a), y: 101)
                    }
                } else {
                    Button("Protect \(FBFormat.hhmm(win.start)) to \(FBFormat.hhmm(win.end))") { model.acceptWindow(win) }
                        .buttonStyle(.glass).controlSize(.small).offset(x: x(win.start), y: 126)
                }
            }
        }
    }

    @ViewBuilder private func windowOutline(accepted: Bool) -> some View {
        if accepted { Capsule().strokeBorder(Color.primary, lineWidth: 1.5) }
        else { Capsule().strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) }
    }

    private func productiveInside(_ win: FocusWindow) -> [(Date, Date)] {
        model.liveSlices.filter { $0.category == .productive }.compactMap { s in
            let a = max(s.start, win.start), b = min(s.end, win.end, model.now)
            return b > a ? (a, b) : nil
        }
    }

    private func ribbonLane(start: Date, end: Date, width: CGFloat, x: @escaping (Date) -> CGFloat, w: @escaping (Date, Date) -> CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Aggregator.ribbon(model.liveSlices)) { s in
                RoundedRectangle(cornerRadius: 3).fill(FB.Data.color(s.category)).frame(width: w(s.start, s.end) - 2, height: 22)
                    .offset(x: x(s.start), y: 158)
                    .help("\(s.label ?? s.category.label), \(FBFormat.hhmm(s.start)) to \(FBFormat.hhmm(s.end))")
            }
        }
    }

    private var laneAccessibility: String {
        let ev = model.events.filter { !$0.isAllDay }.map { "\($0.title) \(FBFormat.hhmm($0.start)) to \(FBFormat.hhmm($0.end))" }.joined(separator: ", ")
        let win = model.windows.map { w -> String in
            let f = PlanLogic.productiveFraction(window: w, slices: model.liveSlices, now: model.now)
            return w.state == .accepted ? "focus window \(FBFormat.hhmm(w.start)) to \(FBFormat.hhmm(w.end)), protected, \(Int(f * 100)) percent productive"
                                        : "suggested focus window \(FBFormat.hhmm(w.start)) to \(FBFormat.hhmm(w.end))"
        }.joined(separator: ", ")
        return "Calendar. \(model.events.count) events. \(ev). Focus windows: \(win). Now is \(FBFormat.hhmm(model.now))."
    }

    private var laneTable: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(model.events.filter { !$0.isAllDay }) { e in tableRow("Calendar", e.title, e.start, e.end) }
            ForEach(model.windows) { w in tableRow("Window, \(w.state.rawValue)", "Focus window", w.start, w.end) }
            ForEach(Aggregator.ribbon(model.liveSlices)) { s in tableRow("Your day", s.label ?? s.category.label, s.start, s.end) }
        }
    }

    private func tableRow(_ lane: String, _ name: String, _ a: Date, _ b: Date) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(lane).foregroundStyle(.secondary).frame(width: 150, alignment: .leading)
                Text(name).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Text("\(FBFormat.hhmm(a)) to \(FBFormat.hhmm(b))").monospacedDigit()
                Text(FBFormat.short(b.timeIntervalSince(a))).monospacedDigit().frame(width: 70, alignment: .trailing)
            }.padding(.vertical, 3)
            Hairline()
        }
    }

    // MARK: Focus list (W7)

    private var focusList: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Focus list").font(.headline)
                Spacer()
                Button("Add from Reminders") { showAdd = true }.buttonStyle(.glass).controlSize(.small)
                    .popover(isPresented: $showAdd) { AddFromReminders(isPresented: $showAdd) }
            }
            if model.focusList.isEmpty {
                Text("Pick one to three reminders that matter today. The first is your current task.").foregroundStyle(.secondary).padding(.vertical, 6)
            }
            List {
                ForEach(model.focusList) { e in focusRow(e).listRowInsets(EdgeInsets()).listRowSeparator(.visible) }
                    .onMove { model.moveFocusItem(from: $0, to: $1) }
            }
            .listStyle(.plain).scrollDisabled(true).scrollContentBackground(.hidden)
            .frame(height: CGFloat(max(model.focusList.count, 0)) * 46 + 4)
        }
    }

    private func focusRow(_ e: AppModel.FocusListEntry) -> some View {
        HStack(spacing: 10) {
            Button { model.markDone(e.id) } label: {
                Circle().strokeBorder(Color.secondary, lineWidth: 1.5).frame(width: 18, height: 18).frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(!model.settings.markDoneEnabled)
            .help(model.settings.markDoneEnabled ? "Mark done in Reminders" : "Mark-done is off in Settings")
            .accessibilityLabel(model.settings.markDoneEnabled ? "Mark done" : "Task")
            VStack(alignment: .leading, spacing: 0) {
                Text(e.item?.title ?? "Removed task").fontWeight(.medium).lineLimit(1).truncationMode(.tail).help(e.item?.title ?? "")
                Text(subtitle(e.item)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if e.isNow { Text("Now").font(.system(size: 12, weight: .semibold)).padding(.horizontal, 9).padding(.vertical, 2).background(Capsule().fill(Color.primary.opacity(0.07))) }
            Text(e.focusSec > 0 ? FBFormat.short(Double(e.focusSec)) : "Not started").fontWeight(e.focusSec > 0 ? .medium : .regular)
                .foregroundStyle(e.focusSec > 0 ? Color.primary : Color.secondary).monospacedDigit().frame(width: 76, alignment: .trailing)
        }
        .frame(height: 44)
        .contextMenu { Button("Remove from focus list") { model.removeFromFocusList(e.id) } }
    }

    private func subtitle(_ r: ReminderItem?) -> String {
        guard let r else { return "Counted time stays under Removed task" }
        guard let due = r.due else { return r.listName }
        let cal = model.dayCal.calendar
        if due < cal.startOfDay(for: model.now) {
            let d = cal.dateComponents([.day], from: cal.startOfDay(for: due), to: cal.startOfDay(for: model.now)).day ?? 1
            return "\(r.listName), overdue by \(d) \(d == 1 ? "day" : "days")"
        }
        return cal.isDate(due, inSameDayAs: model.now) ? "\(r.listName), due today" : r.listName
    }

    // MARK: Protected focus time

    private var protected: some View {
        let p = model.protectedTime
        let acceptedCount = model.windows.filter { $0.state == .accepted }.count
        return VStack(alignment: .leading, spacing: 4) {
            Text("Protected focus time").font(.headline)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(FBFormat.short(p.protected)).font(.system(size: 34, weight: .semibold)).tracking(-0.8).monospacedDigit()
                Text("of \(FBFormat.short(p.elapsed)) so far").foregroundStyle(.secondary).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            Text("Productive time inside your accepted windows.").foregroundStyle(.secondary)
            VStack(spacing: 0) {
                FactRow(label: "Windows protected", value: "\(acceptedCount) of \(model.windows.count)"); Hairline()
                FactRow(label: "Current window ends", value: model.currentWindow.map { FBFormat.hhmm($0.end) } ?? "—"); Hairline()
                FactRow(label: "Next event", value: model.nextEvent.map { "\($0.title.prefix(18)), \(FBFormat.hhmm($0.start))" } ?? "—")
            }.padding(.top, 10)
        }
    }

    private var taskHistory: some View {
        let items = model.taskHistory()
        return Group {
            if !items.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Time per task, last 14 days").font(.headline)
                    ForEach(Array(items.prefix(6).enumerated()), id: \.offset) { _, t in
                        HStack { Text(t.title).lineLimit(1); Spacer(); Text(FBFormat.short(Double(t.seconds))).monospacedDigit().fontWeight(.medium) }.padding(.vertical, 3)
                        Hairline()
                    }
                }
            }
        }
    }
}

struct AddFromReminders: View {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool
    @State private var picked = Set<String>()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add from Reminders").font(.headline)
            let items = model.suggestedReminders
            if items.isEmpty {
                Text("Nothing overdue, due today or flagged in your chosen lists.").foregroundStyle(.secondary)
            }
            ForEach(items) { r in
                Toggle(isOn: Binding(get: { picked.contains(r.id) }, set: { if $0 { picked.insert(r.id) } else { picked.remove(r.id) } })) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(r.title).lineLimit(1).frame(maxWidth: 300, alignment: .leading)
                        Text(r.listName).font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                Text("Up to 3 tasks").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { isPresented = false }
                Button("Add") { items.filter { picked.contains($0.id) }.forEach { model.addToFocusList($0) }; isPresented = false }
                    .buttonStyle(.glassProminent).disabled(picked.isEmpty)
            }
        }.padding(16).frame(width: 360)
    }
}
