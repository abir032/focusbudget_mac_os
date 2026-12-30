import SwiftUI
import AppKit
import FBCore

/// Menu-bar popover (UI guideline 9.1): the place, one message, minutes left, today's totals.
struct PopoverView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var startingBlock = false

    var body: some View {
        Group {
            if startingBlock { StartBlockView { startingBlock = false } }
            else if let prompt = model.awayPrompt { AwayPanel(prompt: prompt) }
            else { main }
        }
        .font(.system(size: 13)).foregroundStyle(FB.Ink.ink)
        .background(FB.Ink.paper)
        .task { model.refreshAuthorization() }
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 194)
            hero
            BudgetTape(state: model.budget, marker: marker).padding(.top, 14)
            if !model.isPaused, model.activeBlock == nil, model.planActive, let task = model.currentTask { nowRow(task) }
            VStack(spacing: 0) {
                Hairline()
                FactRow(label: "Productive", value: FBFormat.short(model.summary.productive), category: .productive)
                FactRow(label: "Distracting", value: FBFormat.short(model.summary.distracting), category: .distracting)
                FactRow(label: "Offline", value: FBFormat.short(model.summary.offline), category: .offline, last: true)
            }
            .padding(.top, 4)
            if model.activeBlock == nil { mode.padding(.top, 8) }
            if !model.newAppKeys.isEmpty {
                Button("\(model.newAppKeys.count) new \(model.newAppKeys.count == 1 ? "app" : "apps") to sort") { model.openAppsRequest = true; openDashboard() }
                    .buttonStyle(.quietLink).padding(.top, 10)
            }
            if model.settings.crewOn, let back = model.crewHiddenUntil, back > model.now {
                Button("Bring \(model.settings.crewLook.name) back") { model.hideCrewForAnHour() }.buttonStyle(.quietLink).padding(.top, 10).help("Hidden until \(FBFormat.hhmm(back))")
            }
            Spacer(minLength: 10)
            actions
            Button("Open the dashboard") { openDashboard() }.buttonStyle(.inkLink).fontWeight(.medium).frame(maxWidth: .infinity).padding(.top, 12)
        }
        .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 16)
        .frame(width: 380, height: 660)
        .overlay(alignment: .top) { scene.padding(8) }
    }

    // MARK: Scene and message

    private var message: (act: CrewAct, title: String, detail: String, button: String?, action: () -> Void) {
        if let b = model.activeBlock {
            return (model.crewAlongside, b.name, b.plannedEnd.map { "Until \(FBFormat.hhmm($0))" } ?? "Until you stop it", nil, {})
        }
        if model.isPaused {
            let until = model.pausedUntil.flatMap { $0 == .distantFuture ? nil : "Paused until \(FBFormat.hhmm($0))" } ?? "Paused until you resume"
            return (.gesture(.stand), "Nothing is recorded.", until, "Resume", { model.resume() })
        }
        if model.budget.level == .exceeded {
            let next = model.dayCal.interval(containing: model.now).end
            return (.gesture(.turnOver), "That’s today’s \(model.budget.budgetMinutes).", "Starts again at \(FBFormat.hhmm(next, calendar: model.dayCal.calendar))", nil, {})
        }
        if let a = model.suggestedActivity {
            let w = model.activityWords(a), worked = Int(model.workedWithoutBreak / 60)
            return (.gesture(a.gesture), w.title, a == .task || worked < 5 ? w.detail : "You’re \(worked) minutes in", "Start", { model.startActivity(a) })
        }
        return (model.crewAlongside, model.settings.productiveMode ? "Carry on." : "Only counting.", model.settings.productiveMode ? "Nothing needs you" : "Reminders are off", nil, {})
    }

    private var scene: some View {
        let m = message
        return CrewStage(act: m.act, figure: 138, x: 0.775, pierWidth: 120, pierHeight: 52, pierShows: 30, radius: FB.Radius.sheet, focus: CGPoint(x: 0.5, y: 0.56), calm: model.activeBlock == nil && !model.isPaused, showsCrew: model.settings.crewOn, wordsTop: 42)
            .overlay(alignment: .top) {
                HStack {
                    Text("Focus Budget").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Button { NSApp.activate(ignoringOtherApps: true); openWindow(id: "settings") } label: { Image(systemName: "gearshape").font(.system(size: 14)).frame(width: 28, height: 28).contentShape(Rectangle()) }
                        .buttonStyle(.plain).help("Settings").accessibilityLabel("Settings")
                }
                .padding(.leading, 16).padding(.trailing, 12).padding(.top, 10)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.title).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
                    Text(m.detail).fixedSize(horizontal: false, vertical: true)
                    if let b = m.button { Button(b, action: m.action).buttonStyle(.ink(height: 28)).padding(.top, 9) }
                }
                .padding(.horizontal, 13).padding(.vertical, 11).frame(width: 176, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(FB.Ink.paper.opacity(0.86)))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.35)))
                .padding(10)
            }
            .frame(height: 196)
    }

    // MARK: Numbers

    @ViewBuilder private var hero: some View {
        let b = model.budget
        if let block = model.activeBlock {
            if let end = block.plannedEnd {
                Hero(number: "\(max(0, Int((end.timeIntervalSince(model.now) / 60).rounded(.up))))", title: "minutes of \(block.name) left", detail: "reminders are off", size: 56)
            } else { Hero(number: "\(Int(model.now.timeIntervalSince(block.start) / 60))", title: "minutes of \(block.name)", detail: "reminders are off", size: 56) }
        } else if b.level == .exceeded {
            let over = Int(b.overBySec / 60)
            Hero(number: "\(over)", title: over == 1 ? "minute over" : "minutes over", detail: "\(b.usedMinutes) used of \(b.budgetMinutes)", size: 56)
        } else {
            Hero(number: "\(b.remainingMinutes)", title: b.remainingMinutes == 1 ? "minute left" : "minutes left", detail: model.isPaused ? "waiting for you" : "of today’s \(b.budgetMinutes)", size: 56)
        }
    }

    private var marker: TapeMarker {
        if let b = model.activeBlock { return .block(b.symbol) }
        return model.isPaused ? .paused : .needle
    }

    private func nowRow(_ task: ReminderItem) -> some View {
        HStack(spacing: 12) {
            Circle().strokeBorder(FB.Ink.ink2, lineWidth: 1.3).frame(width: 18, height: 18).accessibilityHidden(true)
            Text(task.title).fontWeight(.semibold).lineLimit(1)
            Spacer(minLength: 8)
            if let w = model.currentWindow { Text("until \(FBFormat.hhmm(w.end))").foregroundStyle(FB.Ink.ink2) }
        }
        .frame(height: 38).accessibilityElement(children: .combine)
    }

    private var mode: some View {
        Toggle(isOn: model.binding(\.productiveMode)) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Productive Mode").fontWeight(.semibold)
                Text(modeCaption).foregroundStyle(FB.Ink.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.ink).disabled(model.isPaused)
    }

    private var modeCaption: String {
        if model.isPaused { return "Off while paused" }
        guard model.settings.productiveMode else { return "Off, only counting" }
        return model.settings.scope == .workHours ? "On until \(FBFormat.hhmm(model.workEnd))" : "On all day"
    }

    @ViewBuilder private var actions: some View {
        HStack(spacing: 10) {
            if model.activeBlock != nil {
                Button("15 more minutes") { model.extendBlock(minutes: 15) }.buttonStyle(.raised(height: 38, wide: true)).disabled(model.activeBlock?.plannedMin == nil)
                Button("I’m back") { model.breakSession == nil ? model.endBlock() : model.endBreak() }.buttonStyle(.ink(height: 38, wide: true))
            } else if model.isPaused {
                Button("Until tomorrow") { model.pauseUntilTomorrow() }.buttonStyle(.raised(height: 38, wide: true))
                Button("Until I resume") { model.pauseUntilResumed() }.buttonStyle(.raised(height: 38, wide: true))
            } else {
                Button("Start a block") { startingBlock = true }.buttonStyle(.raised(height: 38, wide: true))
                Button("Pause") { model.pause(minutes: 60) }.buttonStyle(.raised(height: 38, wide: true)).help("Pauses for an hour. You can make it longer.")
            }
        }
    }

    private func openDashboard() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "dashboard")
    }
}

// MARK: - Start a block

struct StartBlockView: View {
    @Environment(AppModel.self) private var model
    @State private var chosen = "gym"
    @State private var minutes = 90.0
    @State private var open = false
    @State private var counts: ActivityCategory = .offline
    var close: () -> Void

    private var template: BlockTemplate? { model.templates.first { $0.id == chosen } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Start a block").font(.system(size: 15, weight: .semibold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: 4), spacing: 9) {
                ForEach(model.templates.prefix(12)) { t in tile(t) }
            }
            .padding(.top, 16)
            HStack {
                if open { Hero(number: "0", title: "minutes so far", detail: "until you stop it", size: 56) }
                else { Hero(number: "\(Int(minutes))", title: "minutes", detail: "until \(FBFormat.hhmm(model.now.addingTimeInterval(minutes * 60)))", size: 56) }
            }
            .padding(.top, 22)
            GeometryReader { g in
                Tape(value: open ? 0 : minutes, scale: TapeScale(max: 180, minor: 15, major: 30), label: "Length, \(Int(minutes)) minutes")
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                        open = false
                        minutes = min(180, max(5, ((v.location.x - 6) / (g.size.width - 12) * 180 / 5).rounded() * 5))
                    })
            }
            .frame(height: 48).padding(.top, 14)
            .accessibilityElement().accessibilityLabel("Length").accessibilityValue("\(Int(minutes)) minutes")
            .accessibilityAdjustableAction { minutes = min(180, max(5, minutes + ($0 == .increment ? 5 : -5))) }
            Hairline().padding(.top, 6)
            Toggle(isOn: $open) { Text("Until I stop it").frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(.ink).frame(height: 42)
            Hairline()
            HStack {
                Text("Counts as"); Spacer()
                Picker("Counts as", selection: $counts) { ForEach([ActivityCategory.offline, .productive, .neutral], id: \.self) { Text($0.label).tag($0) } }.labelsHidden().fixedSize()
            }
            .frame(height: 42)
            Hairline()
            HStack(spacing: 10) {
                Button("Cancel", action: close).buttonStyle(.outline(height: 38, wide: true)).keyboardShortcut(.cancelAction)
                Button("Start \(template?.name ?? "")") {
                    guard var t = template else { return }
                    t.category = counts
                    model.startBlock(t, minutes: open ? nil : Int(minutes))
                    close()
                }
                .buttonStyle(.ink(height: 38, wide: true)).keyboardShortcut(.defaultAction).disabled(template == nil)
            }
            .padding(.top, 20)
        }
        .padding(24).frame(width: 380).background(FB.Ink.paper).foregroundStyle(FB.Ink.ink).font(.system(size: 13))
        .onAppear { if let t = template ?? model.templates.first { pick(t) } }
    }

    private func pick(_ t: BlockTemplate) { chosen = t.id; minutes = Double(min(180, max(5, t.defaultMin))); counts = t.category }

    private func tile(_ t: BlockTemplate) -> some View {
        let on = t.id == chosen
        return Button { pick(t) } label: {
            VStack(spacing: 8) { Image(systemName: t.symbol).font(.system(size: 15, weight: .medium)).frame(height: 18); Text(t.name).fontWeight(.medium).lineLimit(1) }
                .frame(maxWidth: .infinity).frame(height: 66)
                .foregroundStyle(on ? FB.Ink.paper : FB.Ink.ink)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(on ? FB.Ink.ink : .clear))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(on ? .clear : FB.Ink.rule))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Away time (K6)

struct AwayPanel: View {
    @Environment(AppModel.self) private var model
    let prompt: AwayPrompt
    var body: some View {
        HStack(spacing: 0) {
            CrewStage(act: .gesture(.wave), figure: 220, pierWidth: 158, pierHeight: 56, pierShows: 50, radius: 0, showsCrew: model.settings.crewOn).frame(width: 170)
            VStack(alignment: .leading, spacing: 0) {
                Text("You were away for \(FBFormat.short(prompt.duration)).").font(.system(size: 21, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Text("\(FBFormat.hhmm(prompt.start)) to \(FBFormat.hhmm(prompt.end)). What was it?").font(.system(size: 15)).padding(.top, 6)
                AwayChoices(prompt: prompt).padding(.top, 18)
                Spacer(minLength: 16)
                Button("Leave it blank") { model.discardAway() }.buttonStyle(.inkLink).font(.system(size: 14))
            }
            .padding(26).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 560, height: 304)
    }
}

/// The same question as one line on Today.
struct AwayQuestion: View {
    @Environment(AppModel.self) private var model
    let prompt: AwayPrompt
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("You were away from \(FBFormat.hhmm(prompt.start)) to \(FBFormat.hhmm(prompt.end)). What was it?").fontWeight(.semibold)
                Spacer()
                Button("Leave it blank") { model.discardAway() }.buttonStyle(.quietLink)
            }
            AwayChoices(prompt: prompt)
        }
    }
}

private struct AwayChoices: View {
    @Environment(AppModel.self) private var model
    let prompt: AwayPrompt
    @State private var naming = false
    @State private var name = ""
    var body: some View {
        if naming {
            HStack {
                TextField("What was it?", text: $name).textFieldStyle(.roundedBorder).onSubmit(save)
                Button("Save", action: save).buttonStyle(.ink)
            }
        } else {
            Wrap(spacing: 8) {
                ForEach(["lunch", "gym", "walk", "meeting", "break"], id: \.self) { id in
                    if let t = model.templates.first(where: { $0.id == id }) {
                        Button { model.labelAway(prompt, template: t, name: nil) } label: { Label(t.name, systemImage: t.symbol) }.buttonStyle(.outline(height: 34))
                    }
                }
                Button("Other…") { naming = true }.buttonStyle(.outline(height: 34))
            }
        }
    }
    private func save() { model.labelAway(prompt, template: nil, name: name.isEmpty ? "Away" : name) }
}

/// Lays its children in rows and wraps.
struct Wrap: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(b.width, subviews).points) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) }
    }
    private func place(_ width: CGFloat, _ views: Subviews) -> (points: [CGPoint], size: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0, out: [CGPoint] = []
        for v in views {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { x = 0; y += row + spacing; row = 0 }
            out.append(CGPoint(x: x, y: y)); x += s.width + spacing; row = max(row, s.height); widest = max(widest, x - spacing)
        }
        return (out, CGSize(width: widest, height: y + row))
    }
}
