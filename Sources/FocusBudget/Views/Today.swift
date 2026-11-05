import SwiftUI
import Charts
import FBCore

/// Dashboard, Today (UI guideline 9.3). Score, budget capsule and totals in one row, the day ribbon, a table, plain-sentence insights.
struct TodayView: View {
    @Environment(AppModel.self) private var model
    let date: Date
    var onSelectDay: (Date) -> Void = { _ in }
    @State private var ribbonMode: RibbonMode = .ribbon
    @State private var showTable = false
    @State private var sortKey: SortKey = .today
    @State private var sortAscending = false

    enum RibbonMode: String, CaseIterable, Identifiable { case ribbon = "Ribbon", hourly = "Hourly"; var id: String { rawValue } }
    enum SortKey { case name, category, today, average }

    var body: some View {
        let data = model.dayData(for: date)
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    notes(data)
                    if data.summary.isEmpty && !data.isToday {
                        EmptyDay().frame(maxWidth: .infinity, minHeight: 360)
                    } else {
                        hero(data, width: geo.size.width)
                        ribbonSection(data)
                        lower(data, width: geo.size.width)
                    }
                }
                .padding(.horizontal, 32).padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
    }

    // MARK: Notes (empty and error states, guideline 8.7)

    @ViewBuilder private func notes(_ d: DayData) -> some View {
        let cal = model.dayCal.calendar
        VStack(alignment: .leading, spacing: 6) {
            if d.isToday, let gap = model.trackingGap {
                note("Tracking was off from \(FBFormat.hhmm(gap.start, calendar: cal)) to \(FBFormat.hhmm(gap.end, calendar: cal)).", symbol: "info.circle")
            }
            if d.isToday, model.isPaused, let p = model.pausedUntil {
                note(p == .distantFuture ? "Tracking is paused until you resume." : "Tracking is paused until \(FBFormat.hhmm(p, calendar: cal)).", symbol: "pause.circle")
            }
            if d.isToday, model.browserAccessDenied, model.settings.websiteTracking {
                HStack {
                    note("Limited data: browser access off.", symbol: "globe")
                    Button("Open System Settings") { PlanService.openAutomationSettings() }.buttonStyle(.glass).controlSize(.small)
                }
            }
            if d.summary.macUsedDuringBlock > 60 {
                note("Used Mac during blocks: \(FBFormat.short(d.summary.macUsedDuringBlock)).", symbol: "laptopcomputer")
            }
        }
    }

    private func note(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.callout).foregroundStyle(.secondary)
    }

    // MARK: Hero row

    private func hero(_ d: DayData, width: CGFloat) -> some View {
        let wide = width > 1100
        return ViewThatFits(in: .horizontal) {
            heroRow(d, stacked: false)
            heroRow(d, stacked: true)
        }
        .animation(nil, value: wide)
    }

    private func heroRow(_ d: DayData, stacked: Bool) -> some View {
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 24)) : AnyLayout(HStackLayout(alignment: .top, spacing: 44))
        return layout {
            scoreBlock(d).frame(width: stacked ? nil : 170, alignment: .leading)
            budgetBlock(d).frame(maxWidth: .infinity, alignment: .leading)
            TotalsList(summary: d.summary).frame(width: stacked ? nil : 260)
        }
    }

    private func scoreBlock(_ d: DayData) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Focus Score").foregroundStyle(.secondary)
            if let s = d.summary.focusScore {
                Text("\(s)").font(.hero(64)).tracking(-1.5)
                Text(delta(d, score: s)).foregroundStyle(.secondary)
            } else {
                Text("—").font(.hero(64)).foregroundStyle(.secondary)
                Text("Not enough data yet").foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func delta(_ d: DayData, score: Int) -> String {
        let prev = d.isToday ? model.yesterdayScore : model.previousScore(before: date)
        guard let prev else { return "No earlier day to compare" }
        let diff = score - prev
        let ref = d.isToday ? "yesterday" : "the day before"
        if diff == 0 { return "Same as \(ref)" }
        return "\(diff > 0 ? "Up" : "Down") \(abs(diff)) from \(ref)"
    }

    private func budgetBlock(_ d: DayData) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Distraction budget").foregroundStyle(.secondary)
                Spacer()
                if d.isToday { Text("Resets in \(FBFormat.short(model.resetsIn))").foregroundStyle(.secondary).monospacedDigit() }
            }
            BudgetReadout(state: d.budget, size: 20).padding(.top, 6)
            BudgetCapsule(state: d.budget, height: 10).padding(.top, 14)
            ZStack(alignment: .leading) {
                GeometryReader { g in
                    Text("0").position(x: 4, y: 8)
                    Text("80%").position(x: g.size.width * 0.8, y: 8)
                    Text("\(d.budget.budgetMinutes)m").position(x: g.size.width - 14, y: 8)
                }
            }
            .font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 16).padding(.top, 6).accessibilityHidden(true)
            if let note = model.budgetNote, d.isToday { Text(note).font(.callout).foregroundStyle(.secondary).padding(.top, 2) }
        }
    }

    // MARK: Ribbon

    private func ribbonSection(_ d: DayData) -> some View {
        let cal = model.dayCal.calendar
        let first = d.ribbon.first?.start ?? d.interval.start
        let start = floorToHour(first, cal)
        let end = d.isToday ? max(model.now, start.addingTimeInterval(3600)) : (d.ribbon.last?.end ?? start.addingTimeInterval(3600))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your day so far").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if let f = d.ribbon.first { Text("Tracking since \(FBFormat.hhmm(f.start, calendar: cal))").foregroundStyle(.secondary) }
                Picker("View", selection: $ribbonMode) { ForEach(RibbonMode.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 140)
                Toggle("Show as table", isOn: $showTable).toggleStyle(.button).controlSize(.small)
            }
            if showTable {
                RibbonTable(segments: d.ribbon)
            } else if ribbonMode == .ribbon {
                DayRibbon(segments: d.ribbon, start: first, end: end, summaryLabel: ribbonSummary(d))
                HourTicks(start: first, end: end)
                if let lunch = d.ribbon.first(where: { $0.category == .offline && $0.label != nil }) {
                    Label("\(lunch.label ?? "Block") block \(FBFormat.short(lunch.duration))", systemImage: blockSymbol(lunch.label))
                        .font(.callout).fontWeight(.medium)
                }
            } else {
                HourlyChart(buckets: Aggregator.hourBuckets(d.slices, calendar: cal))
            }
            legend
        }
    }

    private func blockSymbol(_ name: String?) -> String {
        model.templates.first { $0.name == name }?.symbol ?? "figure.walk"
    }

    private func floorToHour(_ d: Date, _ cal: Calendar) -> Date { cal.dateInterval(of: .hour, for: d)?.start ?? d }

    private func ribbonSummary(_ d: DayData) -> String {
        let stretches = Aggregator.focusStretches(d.slices).count
        let dist = d.ribbon.filter { $0.category == .distracting }.count
        let cal = model.dayCal.calendar
        guard let f = d.ribbon.first, let l = d.ribbon.last else { return "No tracked time" }
        return "Day timeline from \(FBFormat.hhmm(f.start, calendar: cal)) to \(FBFormat.hhmm(l.end, calendar: cal)): \(stretches) focus stretches, \(dist) distraction periods, \(FBFormat.spoken(d.summary.offline)) offline, \(FBFormat.spoken(d.summary.neutral)) of neutral apps."
    }

    private var legend: some View {
        HStack(spacing: 22) {
            ForEach(ActivityCategory.allCases) { c in
                HStack(spacing: 6) { CategorySwatch(category: c); Image(systemName: c.symbol).font(.system(size: 11)); Text(c.label) }.font(.callout)
            }
            Spacer()
            Text("Gaps are time away or paused").font(.callout).foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }

    // MARK: Table and insights

    private func lower(_ d: DayData, width: CGFloat) -> some View {
        let sideBySide = width >= 1100
        let layout = sideBySide ? AnyLayout(HStackLayout(alignment: .top, spacing: 44)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 30))
        return layout {
            topApps(d).frame(maxWidth: .infinity, alignment: .leading)
            insights(d).frame(width: sideBySide ? 260 : nil, alignment: .leading)
        }
    }

    private func topApps(_ d: DayData) -> some View {
        let items = sorted(d.summary.topItems)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Top apps and sites").font(.headline).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
            HStack {
                header("Name", .name).frame(maxWidth: .infinity, alignment: .leading)
                header("Category", .category).frame(width: 110, alignment: .leading)
                header("Today", .today).frame(width: 76, alignment: .trailing)
                header("7-day avg", .average).frame(width: 84, alignment: .trailing)
            }
            .padding(.vertical, 6)
            Hairline()
            ForEach(items.prefix(10)) { item in
                HStack {
                    HStack(spacing: 10) {
                        AppIconView(bundleID: item.bundleID, host: item.host, name: model.name(for: item))
                        Text(model.name(for: item)).lineLimit(1).truncationMode(.tail).help(model.name(for: item))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    CategoryChip(category: item.category).frame(width: 110, alignment: .leading)
                    Text(FBFormat.short(item.seconds)).fontWeight(.medium).monospacedDigit().frame(width: 76, alignment: .trailing)
                        .accessibilityLabel(FBFormat.spoken(item.seconds))
                    Text(average(for: item)).foregroundStyle(.secondary).monospacedDigit().frame(width: 84, alignment: .trailing)
                }
                .frame(height: 31)
                .contextMenu {
                    ForEach(ActivityCategory.allCases.filter { $0 != .offline }) { c in
                        Button("Reclassify as \(c.label)") { model.setCategory(for: item, to: c, applyToHistory: false) }
                    }
                    Divider()
                    Button("Set a cap…") { model.dashboardSection = .apps }
                }
                Hairline()
            }
        }
    }

    private func header(_ title: String, _ key: SortKey) -> some View {
        Button { if sortKey == key { sortAscending.toggle() } else { sortKey = key; sortAscending = key == .name } } label: {
            HStack(spacing: 3) {
                Text(title)
                if sortKey == key { Image(systemName: sortAscending ? "chevron.up" : "chevron.down").font(.system(size: 9)) }
            }
        }
        .buttonStyle(.plain).font(.callout).foregroundStyle(.secondary)
    }

    private func sorted(_ items: [TopItem]) -> [TopItem] {
        let s: [TopItem]
        switch sortKey {
        case .name: s = items.sorted { model.name(for: $0).localizedCaseInsensitiveCompare(model.name(for: $1)) == .orderedAscending }
        case .category: s = items.sorted { $0.category.rawValue < $1.category.rawValue }
        case .today: s = items.sorted { $0.seconds < $1.seconds }
        case .average: s = items.sorted { (weekAverage[$0.key] ?? 0) < (weekAverage[$1.key] ?? 0) }
        }
        return sortAscending ? s : s.reversed()
    }

    private var weekAverage: [String: TimeInterval] { Dictionary(uniqueKeysWithValues: model.appRows().map { ($0.key, $0.average7) }) }
    private func average(for item: TopItem) -> String {
        let v = weekAverage[item.key] ?? 0
        return v < 60 ? "—" : FBFormat.short(v)
    }

    private func insights(_ d: DayData) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Insights").font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(Insights.today(slices: d.slices, summary: d.summary, calendar: model.dayCal.calendar)) { i in
                Text(i.text).frame(maxWidth: 300, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                if case .setCap(let key, let minutes)? = i.action {
                    ProCapButton(itemKey: key, minutes: minutes)
                }
            }
        }
    }
}

struct ProCapButton: View {
    @Environment(AppModel.self) private var model
    let itemKey: String
    let minutes: Int
    @State private var showSheet = false
    var body: some View {
        Button("Set a cap for \(Insights.prettyName(itemKey))") {
            if model.isPro { model.setCap(itemKey, minutes: minutes) } else { showSheet = true }
        }
        .buttonStyle(.plain).foregroundStyle(Color.accentColor).fontWeight(.medium)
        .sheet(isPresented: $showSheet) { ProSheet(feature: .caps) }
    }
}

struct HourlyChart: View {
    let buckets: [HourBucket]
    private struct Point: Identifiable { var id = UUID(); var hour: Date; var category: ActivityCategory; var minutes: Double }

    var body: some View {
        let points = buckets.flatMap { b in
            ActivityCategory.allCases.map { c -> Point in
                let s: TimeInterval
                switch c { case .productive: s = b.productive; case .distracting: s = b.distracting; case .neutral: s = b.neutral; case .offline: s = b.offline }
                return Point(hour: b.hourStart, category: c, minutes: s / 60)
            }
        }
        Chart(points) { p in
            BarMark(x: .value("Hour", p.hour, unit: .hour), y: .value("Minutes", p.minutes), width: .ratio(0.7))
                .foregroundStyle(by: .value("Category", p.category.label))
                .cornerRadius(2)
        }
        .chartForegroundStyleScale(domain: ActivityCategory.allCases.map(\.label), range: ActivityCategory.allCases.map { FB.Data.color($0) })
        .chartYScale(domain: 0...60)
        .chartYAxis { AxisMarks(values: [0, 15, 30, 45, 60]) { v in AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)); AxisValueLabel("\(v.as(Int.self) ?? 0)m") } }
        .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 2)) { _ in AxisValueLabel(format: .dateTime.hour()) } }
        .chartLegend(.hidden)
        .frame(height: 110)
        .accessibilityLabel("Hourly minutes by category")
    }
}

struct RibbonTable: View {
    let segments: [RibbonSegment]
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("Start").frame(width: 70, alignment: .leading); Text("End").frame(width: 70, alignment: .leading); Text("Length").frame(width: 70, alignment: .trailing); Text("Category").padding(.leading, 20); Spacer() }
                .font(.callout).foregroundStyle(.secondary).padding(.vertical, 4)
            Hairline()
            ForEach(segments) { s in
                HStack {
                    Text(FBFormat.hhmm(s.start)).frame(width: 70, alignment: .leading)
                    Text(FBFormat.hhmm(s.end)).frame(width: 70, alignment: .leading)
                    Text(FBFormat.short(s.duration)).frame(width: 70, alignment: .trailing)
                    HStack { Image(systemName: s.category.symbol); Text(s.label ?? s.category.label) }.padding(.leading, 20)
                    Spacer()
                }.monospacedDigit().padding(.vertical, 3)
            }
        }
    }
}
