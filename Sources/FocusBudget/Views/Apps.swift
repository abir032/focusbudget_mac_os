import SwiftUI
import FBCore

/// Apps & Sites (UI guideline 9.5): what each app counts as, today, the usual, and a daily cap.
struct AppsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.live) private var live
    @Environment(\.room) private var room
    var search: String
    @State private var tab: Tab = .distracting
    @State private var selection = Set<String>()
    @State private var pending: (keys: Set<String>, category: ActivityCategory)?
    @State private var capSheet: AppRow?
    @State private var proSheet = false

    enum Tab: String, CaseIterable, Identifiable {
        case productive = "Productive", distracting = "Distracting", neutral = "Neutral", unsorted = "To sort"
        var id: String { rawValue }
        func holds(_ r: AppRow) -> Bool {
            switch self {
            case .productive: r.category == .productive && !r.unclassified
            case .distracting: r.category == .distracting && !r.unclassified
            case .neutral: r.category == .neutral && !r.unclassified
            case .unsorted: r.unclassified
            }
        }
    }

    var body: some View {
        let all = model.appRows()
        // A search looks everywhere, whatever tab is open.
        let rows = all.filter { search.isEmpty ? tab.holds($0) : $0.name.localizedCaseInsensitiveContains(search) }.sorted { ($0.today, $0.average7, $1.name) > ($1.today, $1.average7, $0.name) }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(Tab.allCases) { t in tabPill(t, count: all.filter(t.holds).count) }
                Spacer()
            }
            .padding(.leading, -12)
            Text(headline(rows)).font(.system(size: 22, weight: .semibold)).padding(.top, 24)
            columns.padding(.top, 24)
            ScrollView {
                LazyVStack(spacing: 0) { ForEach(rows) { row($0) } }
            }
            footer(rows).frame(height: 44)
        }
        .padding(.horizontal, 32).padding(.top, 20).padding(.bottom, 6)
        .confirmationDialog("Recalculate past days?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button("From today") { apply(history: false) }
            Button("Recalculate the past too") { apply(history: true) }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: { Text("Past days can use the new category, or stay as they were recorded.") }
        .sheet(item: $capSheet) { CapSheet(row: $0) }
        .sheet(isPresented: $proSheet) { ProSheet(feature: .caps) }
        .onAppear { if !model.newAppKeys.isEmpty, !model.demo { tab = .unsorted } }
        .onChange(of: tab) { selection = [] }
    }

    private func tabPill(_ t: Tab, count: Int) -> some View {
        let on = tab == t && search.isEmpty
        return Button { tab = t } label: {
            HStack(spacing: 4) { Text(t.rawValue).fontWeight(.semibold); Text("\(count)").monospacedDigit() }
                .padding(.horizontal, 13).frame(height: 30)
                .foregroundStyle(on ? live.onFill : FB.Ink.ink).background(Capsule().fill(on ? live.fill : .clear)).contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func headline(_ rows: [AppRow]) -> String {
        if !search.isEmpty { return rows.isEmpty ? "Nothing matches “\(search)”." : "\(rows.count) \(rows.count == 1 ? "match" : "matches") for “\(search)”." }
        if tab == .unsorted { return rows.isEmpty ? "Everything is sorted." : "\(rows.count == 1 ? "One is" : "\(ChartWords.word(rows.count)) are") new. What do they count as?" }
        let used = rows.filter { $0.today >= 60 }, total = Int(used.reduce(0) { $0 + $1.today } / 60), kind = tab.rawValue.lowercased()
        if rows.isEmpty { return "Nothing here counts as \(kind) yet." }
        if used.isEmpty { return "None of these were used today." }
        return "\(used.count == 1 ? "One" : ChartWords.word(used.count)) of these used all \(total) \(kind) minutes today."
    }

    /// Column widths. A narrow window goes without the average.
    private var widths: (category: CGFloat, today: CGFloat, average: CGFloat, cap: CGFloat, gap: CGFloat) {
        switch room { case .wide: (160, 90, 110, 150, 34); case .medium: (134, 76, 100, 112, 24); case .narrow: (134, 72, 0, 104, 22) }
    }

    private var columns: some View {
        HStack(spacing: 0) {
            Text("App or site").padding(.leading, 28).frame(maxWidth: .infinity, alignment: .leading)
            Text("Category").frame(width: widths.category, alignment: .leading)
            Text("Today").frame(width: widths.today, alignment: .trailing)
            if room != .narrow { Text("7-day average").lineLimit(1).frame(width: widths.average, alignment: .trailing) }
            Text("Daily cap").padding(.leading, widths.gap).frame(width: widths.cap, alignment: .leading)
        }
        .foregroundStyle(FB.Ink.ink2).padding(.bottom, 6).accessibilityHidden(true)
    }

    private func row(_ r: AppRow) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 10) {
                    Toggle(r.name, isOn: Binding(get: { selection.contains(r.key) }, set: { if $0 { selection.insert(r.key) } else { selection.remove(r.key) } })).toggleStyle(.checkbox).labelsHidden().tint(FB.Ink.ink)
                    AppIconView(bundleID: r.bundleID, host: r.host, name: r.name)
                    Text(r.name).fontWeight(.medium).lineLimit(1).help(r.name)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Picker("Category", selection: Binding(get: { r.category }, set: { pending = ([r.key], $0) })) {
                    ForEach([ActivityCategory.productive, .neutral, .distracting]) { Text($0.label).tag($0) }
                }
                .labelsHidden().frame(width: 124).frame(width: widths.category, alignment: .leading)
                Text(r.today < 60 ? "–" : FBFormat.short(r.today)).fontWeight(.semibold).frame(width: widths.today, alignment: .trailing)
                if room != .narrow { Text(r.average7 < 60 ? "–" : FBFormat.short(r.average7)).foregroundStyle(FB.Ink.ink2).frame(width: widths.average, alignment: .trailing) }
                Button { if model.isPro { capSheet = r } else { proSheet = true } } label: { capLabel(r) }.buttonStyle(.plain).padding(.leading, widths.gap).frame(width: widths.cap, alignment: .leading)
            }
            .monospacedDigit().frame(height: 44)
            Hairline()
        }
        .contextMenu {
            Button("Set a daily cap…") { if model.isPro { capSheet = r } else { proSheet = true } }
            Button("Exclude from tracking") { exclude([r]) }
            if r.host == nil {
                let on = model.settings.countWhileIdleBundleIDs.contains(r.bundleID)
                Button(on ? "Stop counting while idle" : "Count as active while idle") {
                    model.update { s in if on { s.countWhileIdleBundleIDs.removeAll { $0 == r.bundleID } } else { s.countWhileIdleBundleIDs.append(r.bundleID) } }
                }
            }
            Divider()
            Button("Delete recorded time", role: .destructive) { model.deleteData(itemKey: r.key) }
        }
    }

    private func capLabel(_ r: AppRow) -> some View {
        let used = Int(r.today / 60)
        return VStack(alignment: .leading, spacing: 0) {
            Text(r.capMin.map { "\($0) min" } ?? "No cap").fontWeight(.medium)
            if let c = r.capMin { Text(used > c ? "\(used - c) min over" : "\(c - used) min left").font(.system(size: 12)).foregroundStyle(FB.Ink.ink2) }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder private func footer(_ rows: [AppRow]) -> some View {
        HStack(spacing: 10) {
            if selection.isEmpty { Text("Tick a few to move them together. Changes apply from today; you can also recalculate the past.").foregroundStyle(FB.Ink.ink2) } else {
                Text("Move \(selection.count) to").foregroundStyle(FB.Ink.ink2)
                ForEach([ActivityCategory.productive, .neutral, .distracting]) { c in Button(c.label) { pending = (selection, c) }.buttonStyle(.outline(height: 28)) }
            }
            Spacer()
        }
    }

    private func apply(history: Bool) {
        guard let p = pending else { return }
        let rows = model.appRows().filter { p.keys.contains($0.key) }
        for r in rows {
            let rule = r.host != nil ? ClassificationRule(kind: .host, pattern: r.host!, category: p.category)
                                     : ClassificationRule(kind: .app, pattern: r.bundleID, category: p.category)
            model.setRule(rule, applyToHistory: history)
        }
        selection = []
        pending = nil
    }

    private func exclude(_ rows: [AppRow]) {
        model.update { s in
            for r in rows {
                if let h = r.host { if !s.excludedHosts.contains(h) { s.excludedHosts.append(h) } }
                else if !s.excludedBundleIDs.contains(r.bundleID) { s.excludedBundleIDs.append(r.bundleID) }
            }
        }
    }
}

struct CapSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let row: AppRow
    @State private var minutes = 15

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Cap for \(row.name)").font(.title3.weight(.semibold))
            Text("You get a reminder once \(row.name) passes this many minutes in a day.").foregroundStyle(FB.Ink.ink2)
            Stepper("\(minutes) min a day", value: $minutes, in: 5...480, step: 5)
            HStack {
                if row.capMin != nil { Button("Remove cap", role: .destructive) { model.setCap(row.key, minutes: nil); dismiss() } }
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(.outline)
                Button("Set cap") { model.setCap(row.key, minutes: minutes); dismiss() }.buttonStyle(.ink).keyboardShortcut(.defaultAction)
            }
        }
        .padding(22).frame(width: 380)
        .onAppear { minutes = row.capMin ?? 15 }
    }
}

// MARK: - Blocks (UI guideline 9.6)

struct NewBlockButton: View {
    @State private var open = false
    var body: some View {
        Button("New block") { open = true }.buttonStyle(.ink)
            .popover(isPresented: $open, arrowEdge: .bottom) { StartBlockView { open = false } }
    }
}

struct BlocksView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.room) private var room
    @State private var showScheduled = false
    @State private var proSheet = false
    @State private var showTable = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(headline).font(.system(size: 22, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                if let b = model.activeBlock {
                    HStack(spacing: 10) {
                        Button("15 more minutes") { model.extendBlock() }.buttonStyle(.outline).disabled(b.plannedMin == nil)
                        Button("End \(b.name)") { model.endBlock() }.buttonStyle(.ink)
                    }.padding(.top, 14)
                }
                templates.padding(.top, 22)
                week.padding(.top, 38)
                scheduled.padding(.top, 34)
            }
            .padding(.horizontal, 32).padding(.top, 28).padding(.bottom, 28)
        }
        .sheet(isPresented: $showScheduled) { ScheduledBlockForm() }
        .sheet(isPresented: $proSheet) { ProSheet(feature: .scheduledBlocks) }
    }

    private var headline: String {
        if let b = model.activeBlock { return "\(b.name) is running\(b.plannedEnd.map { " until \(FBFormat.hhmm($0))" } ?? "")." }
        let cal = model.dayCal.calendar, day = cal.component(.weekday, from: model.now), minute = cal.component(.hour, from: model.now) * 60 + cal.component(.minute, from: model.now)
        let next = model.isPro ? model.scheduledBlocks.filter { $0.weekdays.contains(day) && $0.startMinute > minute }.min { $0.startMinute < $1.startMinute } : nil
        guard let next, let t = model.templates.first(where: { $0.id == next.templateID }) else { return "Time away counts too." }
        return "Time away counts too. Next up: \(t.name) at \(clock(next.startMinute))."
    }

    private func clock(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }
    private func days(_ s: ScheduledBlock) -> String {
        ChartWords.list(s.weekdays.sorted { ($0 + 5) % 7 < ($1 + 5) % 7 }.map { Calendar.current.shortWeekdaySymbols[$0 - 1] })
    }

    private var templates: some View {
        let all = model.templates, half = (all.count + 1) / 2
        return room.row(spacing: room == .wide ? 48 : 28, stacked: 0) {
            ForEach([Array(all.prefix(half)), Array(all.dropFirst(half))], id: \.self) { column in
                VStack(spacing: 0) { ForEach(column) { template($0) } }.frame(maxWidth: .infinity)
            }
        }
    }

    private func template(_ t: BlockTemplate) -> some View {
        let plan = model.scheduledBlocks.first { $0.templateID == t.id }
        let note = plan.map { ". \(days($0)) at \(clock($0.startMinute))" } ?? (model.calendarRules.contains { $0.templateID == t.id } ? ". Starts with your calendar" : "")
        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: t.symbol).font(.system(size: 14, weight: .medium)).frame(width: 20).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.name).fontWeight(.semibold)
                    Text(t.category.label + note).font(.system(size: 12)).foregroundStyle(FB.Ink.ink2).lineLimit(1)
                }
                Spacer(minLength: 6)
                Text(FBFormat.short(Double(t.defaultMin) * 60)).foregroundStyle(FB.Ink.ink2)
                Button("Start") { model.startBlock(t, minutes: t.defaultMin) }.buttonStyle(.outline(height: 30)).accessibilityLabel("Start \(t.name)")
            }
            .frame(height: 51)
            Hairline()
        }
    }

    // MARK: The last seven days

    private var week: some View {
        let cal = model.dayCal.calendar, now = model.now
        let list = model.blockHistory(days: 7).filter { $0.effectiveEnd(now: now).timeIntervalSince($0.start) >= 60 }
        let byDay = Dictionary(grouping: list) { model.dayCal.dayStart(containing: $0.start) }
        let dates = byDay.keys.sorted(), total = list.reduce(0) { $0 + $1.effectiveEnd(now: now).timeIntervalSince($1.start) }
        let f = DateFormatter(); f.dateFormat = "EEE d"
        return VStack(alignment: .leading, spacing: 12) {
            Text(list.isEmpty ? "No blocks in the last week" : "Last 7 days, \(FBFormat.short(total)) in blocks").font(.system(size: 15, weight: .semibold))
            if showTable {
                PaperTable(columns: ["Block", "Day", "Time", "Length"], rows: list.map { [$0.name, f.string(from: $0.start), "\(FBFormat.hhmm($0.start)) to \(FBFormat.hhmm($0.effectiveEnd(now: now)))", FBFormat.short($0.effectiveEnd(now: now).timeIntervalSince($0.start))] })
            } else if !list.isEmpty {
                Canvas { ctx, size in
                    func hours(_ d: Date, from day: Date) -> Double { d.timeIntervalSince(cal.startOfDay(for: day.addingTimeInterval(6 * 3600))) / 3600 }
                    let all = dates.flatMap { d in byDay[d]!.map { (hours($0.start, from: d), hours($0.effectiveEnd(now: now), from: d)) } }
                    let lo = min(8, (all.map(\.0).min() ?? 8).rounded(.down)), hi = min(28, max(20, (all.map(\.1).max() ?? 20).rounded(.up)))
                    let left = 78.0, w = size.width - left - 34
                    func x(_ h: Double) -> CGFloat { left + w * (h - lo) / (hi - lo) }
                    for (i, d) in dates.enumerated() {
                        let y = Double(i) * 26 + 10
                        ctx.draw(Text(f.string(from: d)).font(.system(size: 13)).foregroundStyle(FB.Ink.ink2), at: CGPoint(x: 0, y: y), anchor: .leading)
                        ctx.fill(Path(CGRect(x: left, y: y, width: w, height: 1)), with: .color(FB.Ink.rule))
                        for b in byDay[d]!.sorted(by: { $0.start < $1.start }) {
                            let a = x(hours(b.start, from: d)), e = max(a + 3, x(hours(b.effectiveEnd(now: now), from: d)))
                            ctx.fillCategory(Path(roundedRect: CGRect(x: a, y: y - 9, width: e - a, height: 18), cornerRadius: 3), b.category)
                            let name = ctx.resolve(Text(b.name).font(.system(size: 12, weight: .medium)).foregroundStyle(FB.Ink.ink)), s = name.measure(in: size)
                            ctx.fill(Path(CGRect(x: e + 3, y: y - 8, width: s.width + 8, height: 16)), with: .color(FB.Ink.paper))
                            ctx.draw(name, at: CGPoint(x: e + 7, y: y), anchor: .leading)
                        }
                    }
                    let base = Double(dates.count) * 26 + 6
                    for h in stride(from: lo, through: hi, by: hi - lo > 14 ? 4 : 2) { ctx.tick(x: x(h), top: base, major: true); ctx.axisLabel(String(format: "%02d", Int(h) % 24), x: x(h), y: base + 20) }
                }
                .frame(height: CGFloat(dates.count) * 26 + 36)
                .accessibilityElement(children: .ignore).accessibilityLabel(list.map { "\($0.name), \(f.string(from: $0.start)), \(FBFormat.spoken($0.effectiveEnd(now: now).timeIntervalSince($0.start)))" }.joined(separator: ". "))
            }
            if !list.isEmpty { TableToggle(on: $showTable) }
        }
    }

    private var scheduled: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Start by themselves").font(.system(size: 15, weight: .semibold))
                Spacer()
                Button("Add a time") { if model.isPro { showScheduled = true } else { proSheet = true } }.buttonStyle(.outline(height: 30))
            }
            if model.scheduledBlocks.isEmpty { Text("Give a block its days and time, such as Gym on Monday, Wednesday and Friday at 18:00. Part of Pro.").foregroundStyle(FB.Ink.ink2) }
            ForEach(model.scheduledBlocks) { s in
                HStack {
                    Text(model.templates.first { $0.id == s.templateID }?.name ?? "Block").fontWeight(.medium)
                    Text("\(days(s)) at \(clock(s.startMinute)), \(FBFormat.short(Double(s.durationMin) * 60))").foregroundStyle(FB.Ink.ink2)
                    Spacer()
                    Button("Remove") { model.saveScheduledBlocks(model.scheduledBlocks.filter { $0.id != s.id }) }.buttonStyle(.quietLink)
                }.frame(height: 34)
                Hairline()
            }
        }
    }
}

struct ScheduledBlockForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var templateID = "gym"
    @State private var days: Set<Int> = [2, 4, 6]
    @State private var time = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date())!
    @State private var minutes = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Scheduled block").font(.title3.weight(.semibold))
            Picker("Block", selection: $templateID) { ForEach(model.templates) { Text($0.name).tag($0.id) } }
            HStack {
                ForEach(1...7, id: \.self) { d in
                    Toggle(Calendar.current.shortWeekdaySymbols[d - 1], isOn: Binding(get: { days.contains(d) }, set: { if $0 { days.insert(d) } else { days.remove(d) } })).toggleStyle(.button).tint(FB.Ink.stone)
                }
            }
            DatePicker("Starts at", selection: $time, displayedComponents: .hourAndMinute)
            Stepper("\(minutes) min", value: $minutes, in: 10...480, step: 10)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(.outline)
                Button("Add") {
                    let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                    model.saveScheduledBlocks(model.scheduledBlocks + [ScheduledBlock(templateID: templateID, weekdays: Array(days), startMinute: (c.hour ?? 0) * 60 + (c.minute ?? 0), durationMin: minutes)])
                    dismiss()
                }.buttonStyle(.ink).disabled(days.isEmpty)
            }
        }.padding(22).frame(width: 440)
    }
}
