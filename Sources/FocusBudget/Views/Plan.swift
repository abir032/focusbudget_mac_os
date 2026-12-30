import SwiftUI
import FBCore

/// Plan screen (UI guideline 9.8): calendar, focus windows and your day on one hour axis, then the focus list.
struct PlanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.room) private var room
    @State private var showTable = false
    @State private var showAdd = false

    var body: some View {
        if !model.isPro { LockedScreen(feature: .todayPlan) } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    if !model.settings.calendarEnabled && !model.settings.remindersEnabled { connect } else {
                        VStack(alignment: .leading, spacing: 2) { ForEach(headline, id: \.self) { Text($0) } }.font(.system(size: 22, weight: .semibold))
                        if model.settings.calendarEnabled {
                            if model.calendarAccess != .granted && !model.demo { accessOff("Calendar", calendar: true) } else { lanes }
                        }
                        room.row(spacing: room == .wide ? 50 : 32) {
                            if model.settings.remindersEnabled {
                                if model.remindersAccess != .granted && !model.demo { accessOff("Reminders", calendar: false).frame(maxWidth: .infinity, alignment: .leading) }
                                else { focusList.frame(maxWidth: .infinity, alignment: .leading) }
                            } else if room != .narrow { Spacer() }
                            if model.settings.calendarEnabled { protected.frame(width: 256, alignment: .leading) }
                        }
                        taskHistory
                    }
                }
                .padding(.horizontal, 32).padding(.top, 36).padding(.bottom, 28)
            }
        }
    }

    private var connect: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connect Calendar or Reminders").font(.system(size: 22, weight: .semibold))
            Text("Focus Budget reads your calendar to find free stretches and your reminders to name the task to return to. Nothing is requested until you press a button.").frame(maxWidth: 460, alignment: .leading)
            HStack(spacing: 10) {
                Button("Connect Calendar") { Task { await model.connectCalendar() } }.buttonStyle(.ink)
                Button("Connect Reminders") { Task { await model.connectReminders() } }.buttonStyle(.outline(height: 34))
            }.padding(.top, 8)
        }
    }

    private var headline: [String] {
        var out: [String] = []
        if let e = model.nextEvent { out.append("Your \(e.title) starts at \(FBFormat.hhmm(e.start, calendar: model.dayCal.calendar)).") }
        if let w = model.currentWindow {
            let m = max(1, Int(w.end.timeIntervalSince(model.now) / 60))
            out.append("This focus window ends in \(m) \(m == 1 ? "minute" : "minutes").")
        }
        return out.isEmpty ? [model.settings.calendarEnabled ? "Nothing else is planned today." : "Your focus list for today."] : out
    }

    private func accessOff(_ name: String, calendar: Bool) -> some View {
        HStack {
            Text("\(name) access is off.")
            // macOS asks only once. After a no, only System Settings can change it.
            if (calendar ? model.calendarAccess : model.remindersAccess) == .notDetermined {
                Button("Allow") { Task { calendar ? await model.connectCalendar() : await model.connectReminders() } }.buttonStyle(.ink)
            } else { Button("Open System Settings") { PlanService.openPrivacySettings(calendar: calendar) }.buttonStyle(.outline) }
        }
    }

    // MARK: Lanes

    private var axis: (start: Date, end: Date) {
        let timed = model.events.filter { !$0.isAllDay }
        let first = ([model.workStart.addingTimeInterval(-3600), model.liveSlices.first?.start].compactMap { $0 } + timed.map(\.start)).min()!
        let last = ([model.workEnd.addingTimeInterval(3600)] + timed.map(\.end)).max()!
        return HourAxis.range(first, last, calendar: model.dayCal.calendar)
    }

    private var lanes: some View {
        let (start, end) = axis
        return VStack(alignment: .trailing, spacing: 6) {
            if showTable { laneTable } else {
                HStack(alignment: .top, spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        Text("Calendar").offset(y: 47)
                        Text("Focus windows").fixedSize().offset(y: 107)
                        Text("Your day").offset(y: 185)
                    }
                    .foregroundStyle(FB.Ink.ink2).frame(width: 96, height: 224, alignment: .topLeading)
                    GeometryReader { g in LaneChart(start: start, end: end, width: g.size.width) }
                        .frame(height: 224)
                        .accessibilityElement(children: .contain).accessibilityLabel(laneAccessibility)
                }
            }
            TableToggle(on: $showTable)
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
        func row(_ lane: String, _ name: String, _ a: Date, _ b: Date) -> [String] { [name, lane, "\(FBFormat.hhmm(a)) to \(FBFormat.hhmm(b))", FBFormat.short(b.timeIntervalSince(a))] }
        return PaperTable(columns: ["Name", "Lane", "Time", "Length"],
                          rows: model.events.filter { !$0.isAllDay }.map { row("Calendar", $0.title, $0.start, $0.end) }
                              + model.windows.map { row($0.state == .accepted ? "Protected" : "Suggested", "Focus window", $0.start, $0.end) }
                              + Aggregator.ribbon(model.liveSlices).map { row("Your day", $0.label ?? $0.category.label, $0.start, $0.end) })
    }

    // MARK: Focus list (W7)

    private var focusList: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Focus list").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Add from Reminders") { showAdd = true }.buttonStyle(.raised(height: 30))
                    .popover(isPresented: $showAdd) { AddFromReminders(isPresented: $showAdd) }
            }
            if model.focusList.isEmpty { Text("Pick one to three reminders that matter today. The first is your current task.").foregroundStyle(FB.Ink.ink2).padding(.vertical, 6) }
            List {
                ForEach(model.focusList) { e in focusRow(e).listRowInsets(EdgeInsets()).listRowSeparator(.hidden).listRowBackground(Color.clear) }
                    .onMove { model.moveFocusItem(from: $0, to: $1) }
            }
            .listStyle(.plain).scrollDisabled(true).scrollContentBackground(.hidden)
            .frame(height: CGFloat(model.focusList.count) * 50 + 4)
        }
    }

    private func focusRow(_ e: AppModel.FocusListEntry) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { model.markDone(e.id) } label: { Circle().strokeBorder(FB.Ink.ink2, lineWidth: 1.3).frame(width: 18, height: 18).contentShape(Rectangle()) }
                    .buttonStyle(.plain).disabled(!model.settings.markDoneEnabled)
                    .help(model.settings.markDoneEnabled ? "Mark done in Reminders" : "Marking done is off in Settings")
                    .accessibilityLabel(model.settings.markDoneEnabled ? "Mark done" : "Task")
                VStack(alignment: .leading, spacing: 1) {
                    Text(e.item?.title ?? "Removed task").fontWeight(.semibold).lineLimit(1).help(e.item?.title ?? "")
                    Text(subtitle(e)).font(.system(size: 12)).foregroundStyle(FB.Ink.ink2).lineLimit(1)
                }
                Spacer(minLength: 8)
                if e.focusSec >= 60 { Text(FBFormat.short(Double(e.focusSec))).fontWeight(.semibold).monospacedDigit() }
            }
            .frame(height: 49)
            Hairline()
        }
        .contextMenu { Button("Remove from focus list") { model.removeFromFocusList(e.id) } }
    }

    private func subtitle(_ e: AppModel.FocusListEntry) -> String {
        guard let r = e.item else { return "Counted time stays under Removed task" }
        let cal = model.dayCal.calendar
        var words = r.listName
        if let due = r.due {
            let d = cal.dateComponents([.day], from: cal.startOfDay(for: due), to: cal.startOfDay(for: model.now)).day ?? 0
            words = d == 0 ? "Due today" : d == 1 ? "Due yesterday" : d > 1 ? "Due \(d) days ago" : r.listName
        }
        return e.isNow ? "Now, \(words.prefix(1).lowercased() + words.dropFirst())" : words
    }

    private var protected: some View {
        let p = model.protectedTime
        return VStack(alignment: .leading, spacing: 12) {
            Text("Protected so far").font(.system(size: 15, weight: .semibold))
            Hero(number: "\(Int(p.protected / 60))", title: "minutes", detail: "of \(Int(p.elapsed / 60)) in your windows", size: 64)
            Text("Solid black inside a window is productive time.").foregroundStyle(FB.Ink.ink2).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var taskHistory: some View {
        let items = model.taskHistory()
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Time per task, last 14 days").font(.system(size: 15, weight: .semibold))
                ForEach(Array(items.prefix(6).enumerated()), id: \.offset) { _, t in FactRow(label: t.title, value: FBFormat.short(Double(t.seconds))) }
            }
        }
    }
}

struct PlanAccessNote: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if model.isPro {
            HStack(spacing: 10) {
                Text("Calendar and Reminders, read-only").foregroundStyle(FB.Ink.ink2).lineLimit(1)
                Button("Manage") { model.settingsTab = .privacy; model.dashboardSection = .settings }.buttonStyle(.inkLink).fontWeight(.medium)
            }
        }
    }
}

/// The three lanes with one live needle through all of them.
private struct LaneChart: View {
    @Environment(AppModel.self) private var model
    @Environment(\.live) private var live
    let start: Date, end: Date
    let width: CGFloat

    private func x(_ d: Date) -> CGFloat { width * d.timeIntervalSince(start) / end.timeIntervalSince(start) }
    private var events: [PlanEvent] { model.events.filter { !$0.isAllDay && PlanLogic.isBusy($0, rules: model.planRules) }.sorted { $0.start < $1.start } }
    private func nameWidth(_ s: String) -> CGFloat { CGFloat(s.count) * 6.4 + 14 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, size in
                HourAxis.draw(ctx, width: size.width, start: start, end: end, top: 22, labelsAbove: true)
                var lastName = -CGFloat.infinity
                for e in events {
                    let r = CGRect(x: x(e.start) + 0.5, y: 44, width: max(11, x(e.end) - x(e.start) - 1), height: 24)
                    let pill = Path(roundedRect: r, cornerRadius: 7)
                    ctx.fill(pill, with: .color(FB.Ink.tape)); ctx.stroke(pill, with: .color(FB.Ink.stone), lineWidth: 1)
                    let name = Text(e.title).font(.system(size: 12, weight: .medium)).foregroundStyle(FB.Ink.ink), w = nameWidth(e.title)
                    if w < r.width { ctx.draw(name, at: CGPoint(x: r.midX, y: r.midY)) }
                    else {
                        let c = min(size.width - w / 2, max(w / 2, r.midX))
                        if c - w / 2 > lastName { ctx.draw(name, at: CGPoint(x: c, y: 79)); lastName = c + w / 2 }
                    }
                }
                for w in model.windows {
                    let r = CGRect(x: x(w.start) + 1, y: 101, width: max(12, x(w.end) - x(w.start) - 2), height: 28), shape = Path(roundedRect: r, cornerRadius: 9)
                    if w.state == .accepted {
                        ctx.stroke(shape, with: .color(FB.Ink.ink), lineWidth: 1.6)
                        for s in model.liveSlices where s.category == .productive {
                            let a = max(s.start, w.start), b = min(s.end, w.end, model.now)
                            if b.timeIntervalSince(a) > 60 { ctx.fill(Path(roundedRect: CGRect(x: max(r.minX + 3, x(a) + 1), y: 105, width: max(2, min(r.maxX - 3, x(b)) - max(r.minX + 3, x(a) + 1)), height: 20), cornerRadius: 5), with: .color(FB.Ink.ink)) }
                        }
                    } else { ctx.stroke(shape, with: .color(FB.Ink.ink), style: StrokeStyle(lineWidth: 1.5, dash: [3, 4])) }
                }
                for s in Aggregator.ribbon(model.liveSlices) {
                    ctx.fillCategory(Path(roundedRect: CGRect(x: x(s.start) + 1, y: 177, width: max(1.5, x(s.end) - x(s.start) - 2), height: 32), cornerRadius: 3), s.category)
                }
                if model.now >= start, model.now <= end { ctx.needle(x: x(model.now), top: 32, height: 184, color: live.mark) }
            }
            ForEach(model.windows) { w in
                let mid = (x(w.start) + x(w.end)) / 2, times = "\(FBFormat.hhmm(w.start)) to \(FBFormat.hhmm(w.end))"
                Color.clear.contentShape(Rectangle()).frame(width: max(12, x(w.end) - x(w.start)), height: 28).offset(x: x(w.start), y: 101)
                    .help("\(w.state == .accepted ? "Protected" : "Suggested") focus window, \(times)")
                    .contextMenu { if w.state == .accepted { Button("Release window") { model.releaseWindow(w) } } else { Button("Ignore") { model.ignoreWindow(w) } } }
                if w.state != .accepted {
                    Button("Protect") { model.acceptWindow(w) }.buttonStyle(.outline(height: 24)).fixedSize().frame(width: 90).offset(x: mid - 45, y: 135)
                        .accessibilityLabel("Protect \(times)")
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
                Text("Nothing overdue, due today or flagged in your chosen lists.").foregroundStyle(FB.Ink.ink2)
            }
            ForEach(items) { r in
                Toggle(isOn: Binding(get: { picked.contains(r.id) }, set: { if $0 { picked.insert(r.id) } else { picked.remove(r.id) } })) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(r.title).lineLimit(1).frame(maxWidth: 300, alignment: .leading)
                        Text(r.listName).font(.callout).foregroundStyle(FB.Ink.ink2)
                    }
                }
            }
            HStack {
                Text("Up to 3 tasks").font(.callout).foregroundStyle(FB.Ink.ink2)
                Spacer()
                Button("Cancel") { isPresented = false }.buttonStyle(.outline)
                Button("Add") { items.filter { picked.contains($0.id) }.forEach { model.addToFocusList($0) }; isPresented = false }
                    .buttonStyle(.ink).disabled(picked.isEmpty)
            }
        }.padding(16).frame(width: 360)
    }
}
