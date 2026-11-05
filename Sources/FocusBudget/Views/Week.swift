import SwiftUI
import Charts
import FBCore

/// Dashboard, Week (UI guideline 9.4): stacked daily bars, distraction against budget, a column of facts and insights.
struct WeekView: View {
    @Environment(AppModel.self) private var model
    let date: Date
    var onOpenDay: (Date) -> Void
    @State private var showTable = false

    var body: some View {
        let w = model.weekData(containing: date)
        GeometryReader { geo in
            ScrollView {
                let layout = geo.size.width > 1000 ? AnyLayout(HStackLayout(alignment: .top, spacing: 44)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 30))
                layout {
                    VStack(alignment: .leading, spacing: 26) {
                        headline(w)
                        if showTable { weekTable(w) } else {
                            timeChart(w)
                            budgetChart(w)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    aside(w).frame(width: geo.size.width > 1000 ? 250 : nil, alignment: .leading)
                }
                .padding(.horizontal, 32).padding(.vertical, 24)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
    }

    private func overDays(_ w: WeekData) -> [DaySummary] { w.days.filter { $0.tracked > 600 && $0.overBudget } }

    private func headline(_ w: WeekData) -> some View {
        let over = overDays(w)
        let names = over.map { dayName($0, long: true) }
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(w.daysWithData == 0 ? "No tracked days this week" : "You went over budget on \(over.count) of \(w.daysWithData) days").font(.title3.weight(.semibold))
                Spacer()
                Toggle("Show as table", isOn: $showTable).toggleStyle(.button).controlSize(.small)
            }
            if !names.isEmpty {
                Text(names.joined(separator: " and ") + ".").foregroundStyle(.secondary)
            }
        }
    }

    /// Noon of the calendar date, which is where a one-day mark is centred in a chart.
    private func dayDate(_ s: DaySummary) -> Date {
        let cal = model.dayCal.calendar
        let start = model.dayCal.dayStart(forKey: s.dayKey) ?? Date()
        return cal.startOfDay(for: start).addingTimeInterval(12 * 3600)
    }
    private func dayName(_ s: DaySummary, long: Bool) -> String {
        let f = DateFormatter(); f.dateFormat = long ? "EEEE" : "EEE d"; return f.string(from: dayDate(s))
    }

    private struct Bar: Identifiable { var id: String; var day: Date; var category: ActivityCategory; var hours: Double }

    private func timeChart(_ w: WeekData) -> some View {
        let bars = w.days.flatMap { d -> [Bar] in
            [Bar(id: d.dayKey + "p", day: dayDate(d), category: .productive, hours: d.productive / 3600),
             Bar(id: d.dayKey + "d", day: dayDate(d), category: .distracting, hours: d.distracting / 3600)]
        }
        let today = model.dayCal.dayKey(for: model.now)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Tracked time per day").font(.headline)
                Spacer()
                ForEach([ActivityCategory.productive, .distracting]) { c in
                    HStack(spacing: 6) { CategorySwatch(category: c); Image(systemName: c.symbol).font(.system(size: 11)); Text(c.label) }.font(.callout)
                }
            }
            Chart {
                ForEach(bars) { b in
                    BarMark(x: .value("Day", b.day, unit: .day), y: .value("Hours", b.hours), width: .fixed(38))
                        .foregroundStyle(by: .value("Category", b.category.label))
                        .cornerRadius(b.category == .distracting ? 4 : 0)
                }
                if let t = w.days.first(where: { $0.dayKey == today }) {
                    RectangleMark(x: .value("Day", dayDate(t), unit: .day), yStart: .value("a", 0), yEnd: .value("b", max(0.5, (t.productive + t.distracting) / 3600)), width: .fixed(46))
                        .foregroundStyle(.clear)
                        .annotation(position: .overlay) { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 2) }
                }
            }
            .chartForegroundStyleScale(domain: [ActivityCategory.productive.label, ActivityCategory.distracting.label],
                                       range: [FB.Data.productive, FB.Data.distracting])
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 5)) { v in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(Color.primary.opacity(0.15))
                AxisValueLabel { if let h = v.as(Double.self) { Text(h == 0 ? "0" : "\(Int(h))h") } }
            } }
            .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated).day(), centered: true) } }
            .chartLegend(.hidden)
            .chartOverlay { proxy in
                GeometryReader { _ in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .onTapGesture { location in
                            if let d: Date = proxy.value(atX: location.x) { onOpenDay(d) }
                        }
                }
            }
            .frame(height: 220)
            .accessibilityLabel("Stacked bars of productive and distracting hours for each day of the week")
            .accessibilityValue(w.days.map { "\(dayName($0, long: true)): \(FBFormat.spoken($0.productive)) productive, \(FBFormat.spoken($0.distracting)) distracting" }.joined(separator: ". "))
        }
    }

    private func budgetChart(_ w: WeekData) -> some View {
        let maxMin = max(100, (w.days.map { max($0.distracting, Double($0.budgetMin) * 60) }.max() ?? 0) / 60 * 1.15)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Distraction against budget").font(.headline)
                Spacer()
                HStack(spacing: 6) {
                    Rectangle().stroke(style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])).frame(width: 16, height: 1)
                    Text("Budget: \(model.settings.weekdayBudgetMin)m weekdays, \(model.settings.weekendBudgetMin)m weekend")
                }.font(.callout).foregroundStyle(.secondary)
            }
            Chart {
                ForEach(w.days) { d in
                    BarMark(x: .value("Day", dayDate(d), unit: .day), y: .value("Minutes", d.distracting / 60), width: .fixed(38))
                        .foregroundStyle(FB.Data.distracting).cornerRadius(4)
                        .annotation(position: .top, spacing: 3) {
                            if d.tracked > 600, d.overBudget {
                                Text("+\(Int((d.distracting - d.budgetSec) / 60))m").font(.system(size: 12, weight: .semibold))
                            }
                        }
                    if d.budgetMin > 0 {
                        RuleMark(xStart: .value("s", dayDate(d).addingTimeInterval(-0.42 * 86_400)), xEnd: .value("e", dayDate(d).addingTimeInterval(0.42 * 86_400)),
                                 y: .value("Budget", d.budgetMin))
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3])).foregroundStyle(Color.secondary)
                    }
                }
            }
            .chartYScale(domain: 0...maxMin)
            .chartYAxis { AxisMarks(position: .leading, values: [0, 50, 100]) { v in AxisValueLabel { if let m = v.as(Int.self) { Text(m == 0 ? "0" : "\(m)m") } } } }
            .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated).day(), centered: true) } }
            .frame(height: 140)
            .accessibilityLabel("Distracting minutes per day against the daily budget")
            .accessibilityValue(overDays(w).map { "\(dayName($0, long: true)) was \(Int(($0.distracting - $0.budgetSec) / 60)) minutes over" }.joined(separator: ". "))
        }
    }

    private func weekTable(_ w: WeekData) -> some View {
        VStack(spacing: 0) {
            HStack { Text("Day").frame(width: 90, alignment: .leading); Text("Productive").frame(width: 90, alignment: .trailing); Text("Distracting").frame(width: 90, alignment: .trailing); Text("Budget").frame(width: 70, alignment: .trailing); Text("Score").frame(width: 60, alignment: .trailing); Spacer() }
                .font(.callout).foregroundStyle(.secondary).padding(.vertical, 4)
            Hairline()
            ForEach(w.days) { d in
                HStack {
                    Text(dayName(d, long: false)).frame(width: 90, alignment: .leading)
                    Text(FBFormat.short(d.productive)).frame(width: 90, alignment: .trailing)
                    Text(FBFormat.short(d.distracting)).frame(width: 90, alignment: .trailing)
                    Text("\(d.budgetMin)m").frame(width: 70, alignment: .trailing)
                    Text(d.focusScore.map(String.init) ?? "—").frame(width: 60, alignment: .trailing)
                    Spacer()
                }.monospacedDigit().padding(.vertical, 5)
                Hairline()
            }
        }
    }

    private func aside(_ w: WeekData) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Weekly Focus Score").foregroundStyle(.secondary)
                Text(w.score.map(String.init) ?? "—").font(.hero(56)).tracking(-1.5)
                Text(scoreDelta(w)).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            VStack(spacing: 0) {
                FactRow(label: "Productive", value: FBFormat.short(w.productive)); Hairline()
                FactRow(label: "Distracting", value: FBFormat.short(w.distracting)); Hairline()
                FactRow(label: "Days under budget", value: "\(w.daysUnderBudget) of \(w.daysWithData)"); Hairline()
                FactRow(label: "Best focus day", value: w.bestDay.map { dayName($0, long: true) } ?? "—"); Hairline()
                FactRow(label: "Longest stretch", value: FBFormat.short(w.longestStretch)); Hairline()
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Insights").font(.headline)
                ForEach(model.weeklyInsights(w)) { i in Text(i.text).frame(maxWidth: 300, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
                if let best = bestHours(w) { Text(best).frame(maxWidth: 300, alignment: .leading).fixedSize(horizontal: false, vertical: true) }
                if w.daysWithData == 0 { Text("Not enough data yet. Use your Mac for a bit and check back.").foregroundStyle(.secondary) }
            }
        }
    }

    private func scoreDelta(_ w: WeekData) -> String {
        guard let s = w.score else { return "Not enough data yet" }
        guard let p = w.previousScore else { return "No earlier week to compare" }
        let d = s - p
        return d == 0 ? "Same as the week before" : "\(d > 0 ? "Up" : "Down") \(abs(d)) from the week before"
    }

    /// "You focus best between 09:00 and 11:30 on weekdays." from the hour buckets of the week.
    private func bestHours(_ w: WeekData) -> String? {
        let slices = model.store.slices(from: w.interval.start, to: w.interval.end)
        let cal = model.dayCal.calendar
        var byHour: [Int: (p: Double, d: Double)] = [:]
        for b in Aggregator.hourBuckets(slices, calendar: cal) {
            let h = cal.component(.hour, from: b.hourStart)
            var e = byHour[h] ?? (0, 0); e.p += b.productive; e.d += b.distracting; byHour[h] = e
        }
        let ranked = byHour.filter { $0.value.p + $0.value.d > 1800 }.mapValues { $0.p / ($0.p + $0.d) }
        guard let top = ranked.max(by: { $0.value < $1.value })?.key else { return nil }
        var lo = top, hi = top
        while let r = ranked[lo - 1], r >= (ranked[top] ?? 1) - 0.08 { lo -= 1 }
        while let r = ranked[hi + 1], r >= (ranked[top] ?? 1) - 0.08 { hi += 1 }
        return "You focus best between \(String(format: "%02d:00", lo)) and \(String(format: "%02d:00", hi + 1))."
    }
}

// MARK: - Month (Pro): calendar heatmap, one-hue ramp (guideline 5.5)

struct MonthView: View {
    @Environment(AppModel.self) private var model
    let date: Date
    var onOpenDay: (Date) -> Void
    @State private var showTable = false

    var body: some View {
        if !model.isPro {
            LockedScreen(feature: .monthView)
        } else {
            content
        }
    }

    private var content: some View {
        let days = model.monthDays(containing: date)
        let cal = model.dayCal.calendar
        let month = cal.dateInterval(of: .month, for: date)
        let first = month?.start ?? date
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let scored = days.compactMap { $0?.focusScore }
        let avg = scored.isEmpty ? nil : scored.reduce(0, +) / scored.count
        let under = days.compactMap { $0 }.filter { $0.tracked > 600 && !$0.overBudget }.count
        let tracked = days.compactMap { $0 }.filter { $0.tracked > 600 }.count
        return ScrollView {
            HStack(alignment: .top, spacing: 44) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(avg.map { "Your average Focus Score was \($0)" } ?? "No tracked days this month").font(.title3.weight(.semibold))
                        Spacer()
                        Toggle("Show as table", isOn: $showTable).toggleStyle(.button).controlSize(.small)
                    }
                    if showTable { table(days) } else {
                        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                            GridRow {
                                ForEach(0..<7, id: \.self) { i in
                                    Text(cal.shortStandaloneWeekdaySymbols[(cal.firstWeekday - 1 + i) % 7]).font(.callout).foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            ForEach(0..<weeks(lead, days.count), id: \.self) { w in
                                GridRow {
                                    ForEach(0..<7, id: \.self) { c in
                                        let idx = w * 7 + c - lead
                                        if idx >= 0 && idx < days.count { cell(idx + 1, days[idx], first) } else { Color.clear.frame(height: 56) }
                                    }
                                }
                            }
                        }
                        legend
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    FactRow(label: "Average score", value: avg.map(String.init) ?? "—"); Hairline()
                    FactRow(label: "Days under budget", value: "\(under) of \(tracked)"); Hairline()
                    FactRow(label: "Productive", value: FBFormat.short(days.compactMap { $0?.productive }.reduce(0, +))); Hairline()
                    FactRow(label: "Distracting", value: FBFormat.short(days.compactMap { $0?.distracting }.reduce(0, +))); Hairline()
                    FactRow(label: "Best streak", value: "\(model.streak.best) days"); Hairline()
                }.frame(width: 250)
            }
            .padding(.horizontal, 32).padding(.vertical, 24)
        }
    }

    private func weeks(_ lead: Int, _ n: Int) -> Int { (lead + n + 6) / 7 }

    private func cell(_ day: Int, _ s: DaySummary?, _ first: Date) -> some View {
        let d = model.dayCal.calendar.date(byAdding: .day, value: day - 1, to: first) ?? first
        return Button { onOpenDay(d) } label: {
            ZStack {
                if let score = s?.focusScore {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Heat.color(score))
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05))
                        .overlay { Hatch().clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous)) }
                }
                Text("\(day)").font(.system(size: 12, weight: .medium)).monospacedDigit()
                    .foregroundStyle(s?.focusScore.map { Heat.text($0) } ?? Color.secondary)
            }
            .frame(height: 56)
        }
        .buttonStyle(.plain)
        .help(s.flatMap { sum in sum.focusScore.map { "Score \($0), \(FBFormat.short(sum.productive)) productive, \(FBFormat.short(sum.distracting)) distracting" } } ?? "No data")
        .accessibilityLabel("Day \(day)")
        .accessibilityValue(s?.focusScore.map { "Focus Score \($0)" } ?? "No data")
    }

    private var legend: some View {
        HStack(spacing: 8) {
            Text("Lower").font(.callout).foregroundStyle(.secondary)
            ForEach([20, 40, 60, 80, 100], id: \.self) { s in RoundedRectangle(cornerRadius: 3).fill(Heat.color(s)).frame(width: 22, height: 10) }
            Text("Higher").font(.callout).foregroundStyle(.secondary)
            Spacer()
            RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.05)).overlay { Hatch() }.frame(width: 22, height: 10).clipShape(RoundedRectangle(cornerRadius: 3))
            Text("No data").font(.callout).foregroundStyle(.secondary)
        }
    }

    private func table(_ days: [DaySummary?]) -> some View {
        VStack(spacing: 0) {
            ForEach(days.compactMap { $0 }) { d in
                HStack { Text(d.dayKey); Spacer(); Text(d.focusScore.map(String.init) ?? "—"); Text(FBFormat.short(d.productive)).frame(width: 80, alignment: .trailing) }
                    .monospacedDigit().padding(.vertical, 4)
                Hairline()
            }
        }
    }
}

enum Heat {
    /// One-hue blue ramp, light #CDE2FB to dark #0D366B (light mode); dark mode steps from deep to bright (guideline 5.5).
    static func color(_ score: Int) -> Color {
        let t = Double(max(0, min(100, score))) / 100
        func mix(_ a: UInt32, _ b: UInt32) -> Color {
            func ch(_ v: UInt32, _ s: UInt32) -> Double { Double((v >> s) & 0xFF) }
            return Color(.sRGB, red: (ch(a, 16) + (ch(b, 16) - ch(a, 16)) * t) / 255, green: (ch(a, 8) + (ch(b, 8) - ch(a, 8)) * t) / 255,
                         blue: (ch(a, 0) + (ch(b, 0) - ch(a, 0)) * t) / 255)
        }
        return Color.fb(light: mix(0xCDE2FB, 0x0D366B), dark: mix(0x1B2F4A, 0x7DB4F5))
    }
    static func text(_ score: Int) -> Color { score >= 55 ? Color.fb(light: .white, dark: Color(hex: 0x0B1E36)) : Color.fb(light: Color(hex: 0x0D2B52), dark: .white) }
}

struct Hatch: View {
    var body: some View {
        Canvas { ctx, size in
            var x: CGFloat = -size.height
            while x < size.width {
                var p = Path(); p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + size.height, y: 0))
                ctx.stroke(p, with: .color(.secondary.opacity(0.25)), lineWidth: 1)
                x += 7
            }
        }.allowsHitTesting(false)
    }
}
