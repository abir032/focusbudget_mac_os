import SwiftUI
import FBCore

enum WeekMeasure: String, CaseIterable, Identifiable {
    case distracting = "Distracting", productive = "Productive", score = "Focus Score", longest = "Longest stretch"
    var id: String { rawValue }

    func value(_ s: DaySummary) -> Double {
        switch self {
        case .distracting: s.distracting
        case .productive: s.productive
        case .score: Double(s.focusScore ?? 0)
        case .longest: s.longestFocus
        }
    }
    func text(_ s: DaySummary) -> String {
        guard s.tracked > 0 else { return "–" }
        return self == .score ? (s.focusScore.map(String.init) ?? "–") : FBFormat.short(value(s))
    }
}

/// Week (UI guideline 9.4): one hero, one measure at a time, last week as an outline behind.
struct WeekView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.room) private var room
    let date: Date
    var onOpenDay: (Date) -> Void
    @State private var measure = WeekMeasure.distracting
    @State private var table = false
    @State private var review = false

    var body: some View {
        let w = model.weekData(containing: date)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                room.row(alignment: .bottom, spacing: 32) {
                    hero(w).frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 2) {
                        ForEach(WeekMeasure.allCases) { m in LiveRow(label: m.rawValue, value: total(w, m), selected: measure == m) { measure = m } }
                    }.frame(maxWidth: room == .narrow ? .infinity : room.side - (room == .medium ? 26 : 0))
                }
                Group {
                    if table { weekTable(w) } else {
                        WeekBars(week: w, previous: w.previousDays, measure: measure, dayDate: dayDate, onOpenDay: onOpenDay)
                    }
                }.padding(.top, table ? 28 : 52)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(sentence(w))
                        if measure == .distracting {
                            Text("The heavy line is that day’s budget: \(model.settings.weekdayBudgetMin) minutes on weekdays, \(model.settings.weekendBudgetMin) at weekends.").foregroundStyle(FB.Ink.ink2)
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        if !table {
                            HStack(spacing: 8) {
                                UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3).stroke(FB.Ink.stone, lineWidth: 1.5).frame(width: 14, height: 10)
                                Text("Week before").foregroundStyle(FB.Ink.ink2)
                            }.accessibilityElement(children: .combine)
                        }
                        TableToggle(on: $table)
                    }
                }.padding(.top, 14)
                if w.daysWithData > 0 {
                    Button("Read the weekly review") { review = true }.buttonStyle(.inkLink).padding(.top, 18)
                }
            }
            .padding(.horizontal, 32).padding(.top, 36).padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .sheet(isPresented: $review) { WeeklyReview(week: w) }
        .onChange(of: model.openReviewRequest, initial: true) { _, on in if on { review = true; model.openReviewRequest = false } }
    }

    @ViewBuilder private func hero(_ w: WeekData) -> some View {
        switch measure {
        case .distracting:
            Hero(number: "\(w.daysUnderBudget)", title: w.daysUnderBudget == 1 ? "day inside your budget" : "days inside your budget", detail: w.daysWithData == 0 ? "nothing tracked yet" : "out of \(w.daysWithData)")
        case .productive:
            Hero(number: "\(Int(w.productive / 3600))", title: "productive hours", detail: "week before \(FBFormat.short(w.previousProductive))")
        case .score:
            Hero(number: w.score.map(String.init) ?? "–", title: "Focus Score", detail: w.previousScore.map { "week before \($0)" } ?? "no earlier week")
        case .longest:
            Hero(number: "\(Int(w.longestStretch / 60))", title: "minutes, your longest stretch",
                 detail: w.days.max { $0.longestFocus < $1.longestFocus }.flatMap { $0.longestFocus > 0 ? "on \(name($0, "EEEE"))" : nil } ?? "none yet")
        }
    }

    private func total(_ w: WeekData, _ m: WeekMeasure) -> String {
        switch m {
        case .distracting: FBFormat.short(w.distracting)
        case .productive: FBFormat.short(w.productive)
        case .score: w.score.map(String.init) ?? "–"
        case .longest: FBFormat.short(w.longestStretch)
        }
    }

    private func sentence(_ w: WeekData) -> String {
        guard w.daysWithData > 0 else { return "Use your Mac for a bit and check back." }
        let before = w.previousDays.contains { $0.tracked > 600 }
        switch measure {
        case .distracting:
            let over = w.days.filter { $0.tracked > 600 && $0.overBudget }.map { name($0, "EEEE") }
            let first = over.isEmpty ? "No day went over." : "\(ChartWords.list(over)) went over."
            return before ? "\(first) In total, \(lower(ChartWords.change(w.distracting, from: w.previousDistracting, than: "the week before")))." : first
        case .productive:
            let best = w.days.max { $0.productive < $1.productive }!
            return "\(name(best, "EEEE")) had the most, \(FBFormat.short(best.productive))." + (before ? " In total, \(lower(ChartWords.change(w.productive, from: w.previousProductive, than: "the week before")))." : "")
        case .score:
            return w.bestDay.map { "\(name($0, "EEEE")) was the most focused day, at \($0.focusScore ?? 0)." } ?? "Not enough data yet."
        case .longest:
            let n = w.days.filter { $0.longestFocus >= 3600 }.count
            return n == 0 ? "No stretch reached an hour." : "\(n) \(n == 1 ? "day" : "days") had a stretch of an hour or more."
        }
    }
    private func lower(_ s: String) -> String { s.prefix(1).lowercased() + s.dropFirst() }

    private func dayDate(_ s: DaySummary) -> Date { (model.dayCal.dayStart(forKey: s.dayKey) ?? model.now).addingTimeInterval(8 * 3600) }
    private func name(_ s: DaySummary, _ format: String) -> String { let f = DateFormatter(); f.dateFormat = format; return f.string(from: dayDate(s)) }

    private func weekTable(_ w: WeekData) -> some View {
        PaperTable(columns: ["Day", "Distracting", "Budget", "Productive", "Focus Score", "Longest stretch"],
                   rows: w.days.map { d in
                       [name(d, "EEE d"), WeekMeasure.distracting.text(d), "\(d.budgetMin) min", WeekMeasure.productive.text(d), WeekMeasure.score.text(d), WeekMeasure.longest.text(d)]
                   })
    }
}

/// Seven bars from one baseline, with the week before as an outline behind each.
struct WeekBars: View {
    let week: WeekData
    let previous: [DaySummary]
    let measure: WeekMeasure
    let dayDate: (DaySummary) -> Date
    let onOpenDay: (Date) -> Void

    private var top: Double {
        let all = (week.days + previous).map { measure.value($0) } + (measure == .distracting ? week.days.map(\.budgetSec) : [])
        return measure == .score ? 100 : max(all.max() ?? 0, 1800) * 1.05
    }

    var body: some View {
        GeometryReader { g in
            let slot = g.size.width / 7
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in draw(ctx, size) }
                ForEach(Array(week.days.enumerated()), id: \.offset) { i, d in
                    Button { onOpenDay(dayDate(d)) } label: { Color.clear.contentShape(Rectangle()) }
                        .buttonStyle(.plain).frame(width: slot, height: g.size.height).offset(x: slot * CGFloat(i))
                        .help("\(label(d)): \(measure.text(d))").disabled(d.tracked == 0)
                        .accessibilityLabel("\(label(d)), \(measure.rawValue), \(measure.text(d))\(measure == .distracting && d.overBudget ? ", over budget" : "")")
                        .accessibilityHint("Opens the day")
                }
            }
        }
        .frame(height: 300)
    }

    private func label(_ d: DaySummary) -> String { let f = DateFormatter(); f.dateFormat = "EEE d"; return f.string(from: dayDate(d)) }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        let slot = size.width / 7, base: CGFloat = 250, width = min(40, slot * 0.6)
        func y(_ v: Double) -> CGFloat { base - (base - 10) * v / top }
        func bar(_ x: CGFloat, _ v: Double) -> Path {
            Path(roundedRect: CGRect(x: x, y: y(v), width: width, height: base - y(v)), cornerRadii: RectangleCornerRadii(topLeading: 3, topTrailing: 3))
        }
        for (i, d) in week.days.enumerated() {
            let mid = slot * (CGFloat(i) + 0.5), v = measure.value(d)
            if previous.indices.contains(i), measure.value(previous[i]) > 0 { ctx.stroke(bar(mid - width / 2 - 14, measure.value(previous[i])), with: .color(FB.Ink.stone), lineWidth: 1.5) }
            if v > 0 {
                let p = bar(mid - width / 2, v)
                ctx.fill(p, with: .color(FB.Ink.paper))
                ctx.fillCategory(p, measure == .distracting ? .distracting : .productive)
            }
            if measure == .distracting, d.budgetMin > 0 { ctx.fill(Path(CGRect(x: max(mid - width / 2 - 20, mid - slot / 2 + 3), y: y(d.budgetSec) - 1, width: min(width + 34, slot - 6), height: 2)), with: .color(FB.Ink.ink)) }
            ctx.fill(Path(CGRect(x: mid - 0.5, y: base + 4, width: 1, height: 5)), with: .color(FB.Ink.stone))
            ctx.draw(Text(label(d)).font(.system(size: 12)).foregroundStyle(FB.Ink.ink2), at: CGPoint(x: mid, y: 272))
            ctx.draw(Text(measure.text(d)).font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(FB.Ink.ink), at: CGPoint(x: mid, y: 290))
        }
        ctx.fill(Path(CGRect(x: 0, y: base, width: size.width, height: 1)), with: .color(FB.Ink.ink))
    }
}

// MARK: - Weekly review (spec I6)

struct WeeklyReview: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let week: WeekData

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.system(size: 17, weight: .semibold))
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 28, height: 28).contentShape(Rectangle()) }.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("Close")
            }
            Hero(number: week.score.map(String.init) ?? "–", title: "Focus Score", detail: scoreChange).padding(.top, 24).padding(.bottom, 26)
            pair("Productive", week.productive, week.previousProductive, scale: max(week.productive, week.previousProductive))
            pair("Distracting", week.distracting, week.previousDistracting, scale: max(week.distracting, week.previousDistracting) * 1.6)
            pair("Longest stretch", week.longestStretch, week.previousLongest, scale: max(week.longestStretch, week.previousLongest) * 1.6)
            Text("Solid is this week. The outline is the week before.").foregroundStyle(FB.Ink.ink2).padding(.top, 14)
            if let tip {
                Text("One thing to try").font(.system(size: 15, weight: .semibold)).padding(.top, 24)
                Text(tip.text).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
            }
            Spacer(minLength: 28)
            HStack(spacing: 10) {
                Spacer()
                Button(tip == nil ? "Close" : "Not this week") { dismiss() }.buttonStyle(.outline(height: 36))
                if let tip, model.isPro { Button("Set a \(tip.minutes)-minute cap") { model.setCap(tip.key, minutes: tip.minutes); dismiss() }.buttonStyle(.ink(height: 36)).keyboardShortcut(.defaultAction) }
            }
        }
        .padding(28).frame(width: 520).frame(minHeight: 600)
        .foregroundStyle(FB.Ink.ink).background(FB.Ink.paper)
    }

    private var title: String {
        let f = DateFormatter(); f.dateFormat = "d MMMM"
        return "Your week, \(f.string(from: week.interval.start)) to \(f.string(from: week.interval.end.addingTimeInterval(-6 * 3600)))"
    }
    private var scoreChange: String {
        guard let s = week.score, let p = week.previousScore else { return "no earlier week to compare" }
        return s == p ? "same as the week before" : "\(abs(s - p)) \(s > p ? "more" : "less") than the week before"
    }

    private func pair(_ label: String, _ now: TimeInterval, _ before: TimeInterval, scale: TimeInterval) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(label); Spacer(); Text(FBFormat.short(now)).fontWeight(.semibold).monospacedDigit() }.padding(.bottom, 4)
            GeometryReader { g in
                VStack(alignment: .leading, spacing: 3) {
                    Capsule().fill(FB.Ink.ink).frame(width: max(8, g.size.width * now / max(1, scale)), height: 8)
                    Capsule().strokeBorder(FB.Ink.stone, lineWidth: 1.5).frame(width: max(8, g.size.width * before / max(1, scale)), height: 8)
                }
            }.frame(height: 20)
            Hairline().padding(.top, 8)
        }
        .padding(.bottom, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(FBFormat.spoken(now)), \(ChartWords.change(now, from: before, than: "the week before"))")
    }

    /// The longest distracting item of the week, with a cap a little under its worst day.
    private var tip: (text: String, key: String, minutes: Int)? {
        var totals: [String: TimeInterval] = [:], worst: [String: (sec: TimeInterval, day: DaySummary)] = [:]
        for d in week.days { for i in d.topItems where i.category == .distracting {
            totals[i.key, default: 0] += i.seconds
            if i.seconds > worst[i.key]?.sec ?? 0 { worst[i.key] = (i.seconds, d) }
        } }
        guard let top = totals.max(by: { $0.value < $1.value })?.key, let w = worst[top], w.sec >= 20 * 60, model.settings.appCaps[top] == nil else { return nil }
        let cap = max(10, Int(w.sec * 0.7 / 300) * 5), saved = Int(w.sec / 60) - cap
        let f = DateFormatter(); f.dateFormat = "EEEE"
        let day = f.string(from: (model.dayCal.dayStart(forKey: w.day.dayKey) ?? model.now).addingTimeInterval(8 * 3600))
        return ("\(Insights.prettyName(top)) took the most distracting time. A \(cap)-minute cap would have saved \(saved) minutes on \(day).", top, cap)
    }
}

// MARK: - Month (Pro): a capsule for each day, filled to its score (guideline 5.5)

struct MonthView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.live) private var live
    @Environment(\.room) private var room
    let date: Date
    var onOpenDay: (Date) -> Void
    @State private var table = false
    @State private var picked: Int?

    var body: some View {
        if model.isPro { content } else { LockedScreen(feature: .monthView) }
    }

    private var content: some View {
        let days = model.monthDays(containing: date), cal = model.dayCal.calendar
        let first = cal.dateInterval(of: .month, for: date)?.start ?? date
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let real = days.compactMap { $0 }.filter { $0.tracked > 600 }
        let scores = real.compactMap(\.focusScore), average = scores.isEmpty ? nil : scores.reduce(0, +) / scores.count
        let choice = picked.flatMap { days.indices.contains($0 - 1) && days[$0 - 1] != nil ? $0 : nil } ?? days.lastIndex { $0 != nil }.map { $0 + 1 }
        return ScrollView {
            // Seven columns need the whole width of a smaller window, so the facts go under them.
            let layout = room == .wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 42)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 30))
            layout {
                VStack(alignment: .leading, spacing: 14) {
                    if table {
                        PaperTable(columns: ["Day", "Focus Score", "Productive", "Distracting"],
                                   rows: days.enumerated().compactMap { i, d in d.map { ["\(i + 1)", $0.focusScore.map(String.init) ?? "–", FBFormat.short($0.productive), FBFormat.short($0.distracting)] } })
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 58), spacing: room == .wide ? 8 : 4, alignment: .leading), count: 7), alignment: .leading, spacing: 6) {
                            // Names, blanks and days need ids of their own, or the grid drops the first seven days.
                            ForEach((0..<7).map { "name\($0)" }, id: \.self) { id in
                                let i = Int(id.dropFirst(4))!
                                Text(cal.shortStandaloneWeekdaySymbols[(cal.firstWeekday - 1 + i) % 7]).foregroundStyle(FB.Ink.ink2).padding(.leading, 9)
                            }
                            ForEach((0..<lead).map { "blank\($0)" }, id: \.self) { _ in Color.clear.frame(height: 78) }
                            ForEach(days.indices.map { "day\($0)" }, id: \.self) { id in
                                let i = Int(id.dropFirst(3))!
                                cell(i + 1, days[i], ring: choice == i + 1)
                            }
                        }
                    }
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(steadiest(days, lead: lead, first: first))
                            Text("Each capsule is a day, filled to its Focus Score. The ring marks the day you picked.").foregroundStyle(FB.Ink.ink2)
                        }.fixedSize(horizontal: false, vertical: true)
                        Spacer(); TableToggle(on: $table)
                    }
                }.frame(maxWidth: 620, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
                let facts = room == .wide ? AnyLayout(VStackLayout(alignment: .leading, spacing: 26)) : AnyLayout(HStackLayout(alignment: .top, spacing: 48))
                facts {
                    Hero(number: average.map(String.init) ?? "–", title: "average", detail: "Focus Score", size: 72)
                    VStack(alignment: .leading, spacing: 0) {
                    let inside = real.filter { !$0.overBudget }.count
                    FactRow(label: "Inside budget", value: "\(inside) \(inside == 1 ? "day" : "days")")
                    FactRow(label: "Longest stretch", value: FBFormat.short(real.map(\.longestFocus).max() ?? 0))
                    if let choice, let d = cal.date(byAdding: .day, value: choice - 1, to: first) {
                        FactRow(label: "Picked", value: format(d, "EEE d"), last: true)
                        Button("Open \(format(d, "EEEE d"))") { onOpenDay(d.addingTimeInterval(12 * 3600)) }.buttonStyle(.inkLink).fontWeight(.medium).padding(.top, 10)
                    }
                    }.frame(maxWidth: 320)
                }.frame(width: room == .wide ? 190 : nil, alignment: .leading)
            }
            .padding(.horizontal, 32).padding(.top, 30).padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onChange(of: date) { picked = nil }
    }

    private func format(_ d: Date, _ s: String) -> String { let f = DateFormatter(); f.dateFormat = s; return f.string(from: d) }

    private func cell(_ day: Int, _ s: DaySummary?, ring: Bool) -> some View {
        Button { picked = day } label: {
            HStack(spacing: 9) {
                ScoreCapsule(score: s?.focusScore)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(day)").font(.system(size: 12)).foregroundStyle(FB.Ink.ink2)
                    Text(s?.focusScore.map(String.init) ?? " ").font(.system(size: 15, weight: .semibold))
                }.monospacedDigit()
            }
            .padding(.horizontal, 8).frame(height: 78)
            .overlay { if ring { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(live.mark, lineWidth: 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(s == nil)
        .help(s.map { "\(FBFormat.short($0.productive)) productive, \(FBFormat.short($0.distracting)) distracting" } ?? "Nothing tracked")
        .accessibilityLabel("Day \(day), \(s?.focusScore.map { "Focus Score \($0), \(FBFormat.spoken(s?.distracting ?? 0)) distracting" } ?? "nothing tracked")")
        .accessibilityAddTraits(ring ? .isSelected : [])
    }

    /// The week whose scores differ the least.
    private func steadiest(_ days: [DaySummary?], lead: Int, first: Date) -> String {
        var best: (spread: Int, start: Int)?
        for w in 0...((lead + days.count) / 7) {
            let r = max(0, w * 7 - lead)..<max(0, min(days.count, w * 7 - lead + 7))
            let s = r.isEmpty ? [] : days[r].compactMap { $0?.focusScore }
            guard s.count >= 4, let hi = s.max(), let lo = s.min() else { continue }
            if hi - lo < best?.spread ?? .max { best = (hi - lo, r.lowerBound + 1) }
        }
        guard let best else { return days.contains { $0 != nil } ? "Not enough days yet to compare weeks." : "Nothing was tracked this month." }
        let d = model.dayCal.calendar.date(byAdding: .day, value: best.start - 1, to: first) ?? first
        return "Your steadiest week started on \(format(d, "EEEE d")). Its scores stayed within \(best.spread) points."
    }
}

struct ScoreCapsule: View {
    let score: Int?
    var body: some View {
        Capsule().fill(score == nil ? .clear : FB.Ink.paperRaised)
            .overlay(Capsule().strokeBorder(score == nil ? FB.Ink.stone : FB.Ink.ink, lineWidth: 1.2))
            .overlay(alignment: .bottom) {
                if let score, score > 0 { Capsule().fill(FB.Ink.ink).frame(width: 13, height: max(4, 47 * CGFloat(score) / 100)).padding(.bottom, 3.5) }
            }
            .frame(width: 20, height: 54)
    }
}
