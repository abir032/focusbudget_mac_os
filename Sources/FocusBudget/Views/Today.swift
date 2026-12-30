import SwiftUI
import FBCore

/// What the hero and the tape show. The budget is the default; choosing a row changes it.
enum DayMeasure: Hashable { case budget, category(ActivityCategory), score }

/// One day (UI guideline 9.3): a hero with its tape, selectable rows, the day strip, then the apps.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.room) private var room
    let date: Date
    @State private var measure = DayMeasure.budget
    @State private var table = false
    @State private var hovered: RibbonSegment?

    var body: some View {
        let data = model.dayData(for: date)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if data.isToday || !data.summary.isEmpty {
                    room.row(alignment: data.isToday ? .top : .bottom, spacing: 32, stacked: 18) {
                        measureBlock(data).frame(maxWidth: room == .narrow ? .infinity : 500, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
                        rows(data).frame(maxWidth: room == .narrow ? .infinity : room.side - (room == .medium ? 26 : 0))
                    }
                    strip(data).padding(.top, 28)
                }
                if data.summary.isEmpty { empty(today: data.isToday).padding(.top, 26) }
                else if data.isToday { lower(data).padding(.top, 26) }
                else { DayItemsTable(data: data).padding(.top, 22) }
            }
            .padding(.horizontal, 32).padding(.top, 30).padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onChange(of: date) { measure = .budget; hovered = nil }
    }

    // MARK: Hero

    private func measureBlock(_ d: DayData) -> some View {
        let s = d.summary, b = d.budget
        return VStack(alignment: .leading, spacing: 0) {
            switch measure {
            case .budget:
                if b.overBySec >= 60 {
                    Hero(number: "\(Int(b.overBySec / 60))", title: "minutes over", detail: "\(b.usedMinutes) used of \(b.budgetMinutes)")
                } else {
                    let left = Int((b.remainingSec / 60).rounded(.up))
                    Hero(number: "\(left)", title: left == 1 ? "minute left" : "minutes left",
                         detail: b.usedSec < 1 ? "all of \(d.isToday ? "today’s" : "the") budget" : "of \(d.isToday ? "today’s" : "that day’s") \(b.budgetMinutes)")
                }
            case .category(let c):
                let sec = s.seconds(c)
                if sec < 100 * 60 { Hero(number: "\(Int(sec / 60))", title: "\(c.label.lowercased()) minutes", detail: share(sec, s)) }
                else { Hero(number: String(format: "%.1f", sec / 3600), title: "\(c.label.lowercased()) hours", detail: share(sec, s)) }
            case .score:
                Hero(number: s.focusScore.map(String.init) ?? "–", title: "Focus Score", detail: scoreChange(d))
            }
            if d.isToday {
                tape(d).padding(.top, 20)
                Text(measure == .budget ? paceLine(d) : meaning).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private func tape(_ d: DayData) -> some View {
        switch measure {
        case .budget: BudgetTape(state: d.budget)
        case .category(let c):
            let sec = d.summary.seconds(c), day = Double(max(60, model.settings.workHours.lengthMinutes))
            Tape(value: sec / 3600, scale: TapeScale(max: day / 60, minor: 0.5, major: 1),
                 label: "\(FBFormat.spoken(sec)) \(c.label.lowercased()), on a \(FBFormat.spoken(day * 60)) work day", needleIsLive: false)
        case .score: Tape(value: Double(d.summary.focusScore ?? 0), scale: .score, label: "Focus Score \(d.summary.focusScore ?? 0) of 100", needleIsLive: false)
        }
    }

    private var meaning: String {
        switch measure {
        case .score: "Productive time as a share of productive and distracting time."
        case .category(.productive): "The tape is your work day, in hours."
        case .category(.offline): "Blocks and labelled time away. The tape is your work day, in hours."
        case .category(.neutral): "Counts for nothing either way. The tape is your work day, in hours."
        default: "All distracting time today, in or out of work hours. The tape is your work day, in hours."
        }
    }

    private func paceLine(_ d: DayData) -> String {
        let end = model.settings.scope == .workHours ? model.workEnd : d.interval.end
        let line = ChartWords.pace(d.budget, first: d.ribbon.first?.start, now: model.now, dayEnd: end, calendar: model.dayCal.calendar)
        return model.budgetNote.map { "\(line) \($0)." } ?? line
    }

    private func share(_ sec: TimeInterval, _ s: DaySummary) -> String {
        s.tracked > 0 ? "\(Int((sec / s.tracked * 100).rounded())) percent of tracked time" : "nothing tracked yet"
    }

    private func scoreChange(_ d: DayData) -> String {
        guard let s = d.summary.focusScore else { return "appears after ten minutes" }
        guard let p = d.isToday ? model.yesterdayScore : model.previousScore(before: date) else { return "out of 100" }
        let than = d.isToday ? "yesterday" : "the day before"
        return s == p ? "same as \(than)" : "\(abs(s - p)) \(s > p ? "more" : "less") than \(than)"
    }

    // MARK: Rows: legend and tabs in one

    private func rows(_ d: DayData) -> some View {
        VStack(spacing: 0) {
            ForEach([ActivityCategory.productive, .distracting, .offline, .neutral]) { c in
                let sec = d.summary.seconds(c)
                if d.isToday || sec >= 60 { row(c.label, sec < 60 ? "–" : FBFormat.short(sec), spoken: FBFormat.spoken(sec), c, .category(c)) }
            }
            row("Focus Score", d.summary.focusScore.map(String.init) ?? "–", spoken: d.summary.focusScore.map(String.init) ?? "not enough data yet", nil, .score)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain).accessibilityLabel("Measures")
    }

    private func row(_ label: String, _ value: String, spoken: String, _ c: ActivityCategory?, _ m: DayMeasure) -> some View {
        MeasureRow(label: label, value: value, category: c, selected: measure == m) { measure = measure == m ? .budget : m }
            .accessibilityLabel("\(label), \(spoken)")
    }

    // MARK: Strip

    private func strip(_ d: DayData) -> some View {
        let cal = model.dayCal.calendar
        let first = d.ribbon.first?.start ?? model.workStart
        let last = d.isToday ? max(model.now, d.ribbon.last?.end ?? model.now) : (d.ribbon.last?.end ?? first)
        let axis = HourAxis.range(first, last, calendar: cal)
        return VStack(alignment: .leading, spacing: 6) {
            if table {
                PaperTable(columns: ["Category", "Start", "End", "Length"],
                           rows: d.ribbon.map { [$0.label ?? $0.category.label, FBFormat.hhmm($0.start, calendar: cal), FBFormat.hhmm($0.end, calendar: cal), FBFormat.short($0.duration)] })
            } else {
                DayStrip(segments: d.ribbon, start: axis.start, end: axis.end, now: d.isToday && !d.ribbon.isEmpty ? model.now : nil, pauses: model.pauses(d.dayKey),
                         label: stripSummary(d), hovered: $hovered)
            }
            if !d.summary.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    if let h = hovered, !table {
                        Text("\(h.label ?? h.category.label), \(FBFormat.hhmm(h.start, calendar: cal)) to \(FBFormat.hhmm(h.end, calendar: cal)), \(FBFormat.short(h.duration))").monospacedDigit()
                    } else { Text(stripLine(d)) }
                    Spacer()
                    TableToggle(on: $table)
                }
            }
        }
    }

    private func stripLine(_ d: DayData) -> String {
        let cal = model.dayCal.calendar
        let part = d.isToday ? nil : ChartWords.distractionPart(d.slices, calendar: cal)
        return [part, ChartWords.longest(d.summary, calendar: cal)].compactMap { $0 }.joined(separator: " ")
    }

    private func stripSummary(_ d: DayData) -> String {
        guard let f = d.ribbon.first, let l = d.ribbon.last else { return "Nothing tracked yet" }
        let cal = model.dayCal.calendar
        return "Your day from \(FBFormat.hhmm(f.start, calendar: cal)) to \(FBFormat.hhmm(l.end, calendar: cal)): \(FBFormat.spoken(d.summary.productive)) productive, \(FBFormat.spoken(d.summary.distracting)) distracting, \(FBFormat.spoken(d.summary.offline)) offline."
    }

    // MARK: Lower half

    private func lower(_ d: DayData) -> some View {
        room.row(spacing: 32) {
            VStack(alignment: .leading, spacing: 24) {
                DayNotes()
                TopItems(items: d.summary.topItems)
            }
            .frame(maxWidth: room == .narrow ? .infinity : 500, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 20) {
                if !model.pauses(d.dayKey).isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Why there’s a gap").font(.system(size: 15, weight: .semibold))
                        Text("Paused time is never recorded, so it isn’t in your totals or your score.").fixedSize(horizontal: false, vertical: true)
                    }
                }
                ActivityCorner()
            }
            .frame(width: room.side, alignment: .leading)
        }
    }

    private func empty(today: Bool) -> some View {
        room.row(spacing: 32) {
            VStack(alignment: .leading, spacing: 10) {
                Text(today ? "Nothing to show yet." : "Nothing was tracked on this day.").font(.system(size: 22, weight: .semibold))
                if today {
                    Text("Use your Mac for a bit and check back. Your score appears after ten minutes.").font(.system(size: 15)).frame(maxWidth: 380, alignment: .leading)
                    HStack(spacing: 10) {
                        if !model.settings.productiveMode { Button("Turn on Productive Mode") { model.toggleProductiveMode() }.buttonStyle(.ink) }
                        Button("Start a block") { model.dashboardSection = .blocks }.buttonStyle(.outline(height: 34))
                    }.padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if today { ActivityCorner(quiet: true).frame(width: room.side, alignment: .leading) }
        }
    }
}

/// A row that names a category, shows its value, and can be chosen.
struct MeasureRow: View {
    @Environment(\.live) private var live
    let label: String
    let value: String
    let category: ActivityCategory?
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let category { CategorySwatch(category: category).background { if selected { RoundedRectangle(cornerRadius: 4).fill(FB.Ink.paper).padding(-2) } } }
                Text(label); Spacer(minLength: 8); Text(value).fontWeight(.semibold).monospacedDigit()
            }
            .foregroundStyle(selected ? live.onFill : FB.Ink.ink)
            .frame(height: 34)
            .background { if selected { Capsule().fill(live.fill).padding(.horizontal, -12) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) { if category != nil && !selected { Hairline() } }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Things that explain the numbers, each with the one action that helps (guideline 8.7).
struct DayNotes: View {
    @Environment(AppModel.self) private var model

    private struct Note: Identifiable { var id: String; var symbol: String; var text: String; var button: String?; var action: () -> Void = {} }

    private var notes: [Note] {
        let cal = model.dayCal.calendar
        func t(_ d: Date) -> String { FBFormat.hhmm(d, calendar: cal) }
        var out: [Note] = []
        if model.isPaused, let p = model.pausedUntil {
            out.append(Note(id: "paused", symbol: "pause", text: p == .distantFuture ? "Tracking is paused until you resume." : "Tracking is paused until \(t(p)).", button: "Resume") { model.resume() })
        }
        if let gap = model.trackingGap { out.append(Note(id: "gap", symbol: "info.circle", text: "Tracking was off from \(t(gap.start)) to \(t(gap.end)).")) }
        for p in model.pauses(model.dayKey).suffix(2) where p.duration >= 300 && !model.isLabelled(p) {
            out.append(Note(id: "pause-\(p.start)", symbol: "pause", text: "Tracking was paused from \(t(p.start)) to \(t(p.end)).", button: "Label it") { model.awayPrompt = AwayPrompt(start: p.start, end: p.end) })
        }
        if model.browserAccessDenied, model.settings.websiteTracking {
            out.append(Note(id: "browser", symbol: "globe", text: "Browser sites aren’t recorded. Their time shows as the browser.", button: "Allow") { PlanService.openAutomationSettings() })
        }
        if model.summary.macUsedDuringBlock > 60 { out.append(Note(id: "mac", symbol: "laptopcomputer", text: "Used the Mac during blocks for \(FBFormat.short(model.summary.macUsedDuringBlock)).")) }
        if !model.newAppKeys.isEmpty {
            out.append(Note(id: "new", symbol: "square.grid.2x2", text: model.newAppKeys.count == 1 ? "One new app to sort." : "\(model.newAppKeys.count) new apps to sort.", button: "Sort") { model.dashboardSection = .apps })
        }
        return out
    }

    var body: some View {
        let all = notes
        if !all.isEmpty || model.awayPrompt != nil {
            VStack(alignment: .leading, spacing: 0) {
                Text("Good to know").font(.system(size: 15, weight: .semibold)).padding(.bottom, 4)
                if let prompt = model.awayPrompt { AwayQuestion(prompt: prompt).padding(.vertical, 10); Hairline() }
                ForEach(all) { n in
                    HStack(spacing: 12) {
                        Image(systemName: n.symbol).frame(width: 18).accessibilityHidden(true)
                        Text(n.text).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if let b = n.button { Button(b, action: n.action).buttonStyle(.outline(height: 28)) }
                    }
                    .frame(minHeight: 44)
                    Hairline()
                }
            }
        }
    }
}

/// The day's longest apps and sites as bars on one scale.
struct TopItems: View {
    @Environment(AppModel.self) private var model
    let items: [TopItem]

    var body: some View {
        let most = items.first?.seconds ?? 1
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Top apps and sites").font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Show all") { model.dashboardSection = .apps }.buttonStyle(.quietLink)
            }.padding(.bottom, 8)
            ForEach(items.prefix(6)) { item in
                HStack(spacing: 10) {
                    AppIconView(bundleID: item.bundleID, host: item.host, name: model.name(for: item))
                    Text(model.name(for: item)).lineLimit(1).truncationMode(.tail).help(model.name(for: item)).frame(minWidth: 80, maxWidth: 184, alignment: .leading)
                    ShareBar(category: item.category, fraction: item.seconds / most).frame(minWidth: 40, maxWidth: .infinity)
                    Text(FBFormat.short(item.seconds)).fontWeight(.medium).monospacedDigit().frame(width: 74, alignment: .trailing)
                }
                .frame(height: 33)
                .contentShape(Rectangle())
                .contextMenu { ItemMenu(item: item) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(model.name(for: item)), \(item.category.label.lowercased()), \(FBFormat.spoken(item.seconds))")
            }
        }
    }
}

struct ItemMenu: View {
    @Environment(AppModel.self) private var model
    let item: TopItem
    var body: some View {
        ForEach(ActivityCategory.allCases.filter { $0 != .offline }) { c in
            Button("Count as \(c.label.lowercased())") { model.setCategory(for: item, to: c, applyToHistory: false) }
        }
        Divider()
        Button("Set a cap…") { model.dashboardSection = .apps }
    }
}

/// All items of a finished day.
struct DayItemsTable: View {
    @Environment(AppModel.self) private var model
    @Environment(\.room) private var room
    let data: DayData
    var body: some View {
        let total = max(1, data.summary.tracked)
        VStack(spacing: 0) {
            line { Text("App or site") } category: { Text("Category") } time: { Text("Time") } share: { Text("Share") }.foregroundStyle(FB.Ink.ink2)
            ForEach(data.summary.topItems) { item in
                line {
                    HStack(spacing: 10) { AppIconView(bundleID: item.bundleID, host: item.host, name: model.name(for: item)); Text(model.name(for: item)).lineLimit(1) }
                } category: { CategoryLabel(category: item.category) } time: { Text(FBFormat.short(item.seconds)).fontWeight(.semibold) } share: {
                    Text("\(Int((item.seconds / total * 100).rounded()))%").foregroundStyle(FB.Ink.ink2)
                }
                .contentShape(Rectangle()).contextMenu { ItemMenu(item: item) }
                Hairline()
            }
        }
        .monospacedDigit()
    }

    private func line<A: View, B: View, C: View, D: View>(@ViewBuilder _ name: () -> A, @ViewBuilder category: () -> B, @ViewBuilder time: () -> C, @ViewBuilder share: () -> D) -> some View {
        HStack(spacing: 0) {
            name().frame(maxWidth: .infinity, alignment: .leading)
            category().frame(width: room == .narrow ? 120 : 200, alignment: .leading)
            time().frame(width: room == .narrow ? 90 : 110, alignment: .trailing)
            share().frame(width: room == .narrow ? 60 : 80, alignment: .trailing)
        }.frame(height: 32)
    }
}
