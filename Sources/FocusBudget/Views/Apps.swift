import SwiftUI
import FBCore

/// Apps & Sites (UI guideline 9.5): tabs by category, an editable category column, today, 7-day average and cap.
struct AppsView: View {
    @Environment(AppModel.self) private var model
    var search: String
    @State private var tab: Tab = .distracting
    @State private var selection = Set<String>()
    @State private var sortOrder = [KeyPathComparator(\AppRow.today, order: .reverse)]
    @State private var pending: (keys: Set<String>, category: ActivityCategory)?
    @State private var capSheet: AppRow?
    @State private var proSheet = false

    enum Tab: String, CaseIterable, Identifiable {
        case productive = "Productive", distracting = "Distracting", neutral = "Neutral", unclassified = "Unclassified"
        var id: String { rawValue }
    }

    var body: some View {
        let all = model.appRows()
        let rows = all.filter { r in
            let inTab: Bool = switch tab {
            case .productive: r.category == .productive && !r.unclassified
            case .distracting: r.category == .distracting
            case .neutral: r.category == .neutral && !r.unclassified
            case .unclassified: r.unclassified
            }
            return inTab && (search.isEmpty || r.name.localizedCaseInsensitiveContains(search))
        }.sorted(using: sortOrder)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Category", selection: $tab) {
                    ForEach(Tab.allCases) { t in
                        Text(t == .unclassified && !model.newAppKeys.isEmpty ? "\(t.rawValue) (\(model.newAppKeys.count))" : t.rawValue).tag(t)
                    }
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 480)
                Spacer()
                Menu("Move selected to") {
                    ForEach(ActivityCategory.allCases.filter { $0 != .offline }) { c in
                        Button(c.label) { pending = (selection, c) }
                    }
                }.disabled(selection.isEmpty)
            }
            if rows.isEmpty {
                ContentUnavailableView(tab == .unclassified ? "Nothing to classify" : "No \(tab.rawValue.lowercased()) apps or sites yet",
                                       systemImage: "square.grid.2x2",
                                       description: Text(tab == .unclassified ? "New apps you use for more than 2 minutes show up here." : "Use your Mac for a bit, then check back."))
            } else {
                Table(rows, selection: $selection, sortOrder: $sortOrder) {
                    TableColumn("Name", value: \.name) { r in
                        HStack(spacing: 10) {
                            AppIconView(bundleID: r.bundleID, host: r.host, name: r.name)
                            Text(r.name).lineLimit(1).help(r.name)
                            if r.unclassified { Text("New").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    TableColumn("Category") { r in
                        Menu {
                            ForEach(ActivityCategory.allCases.filter { $0 != .offline }) { c in
                                Button { pending = ([r.key], c) } label: { Label(c.label, systemImage: c.symbol) }
                            }
                        } label: { CategoryChip(category: r.category) }
                            .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
                    }.width(min: 130, ideal: 150)
                    TableColumn("Today", value: \.today) { r in
                        Text(FBFormat.short(r.today)).fontWeight(.medium).monospacedDigit().accessibilityLabel(FBFormat.spoken(r.today))
                    }.width(80)
                    TableColumn("7-day avg", value: \.average7) { r in
                        Text(r.average7 < 60 ? "—" : FBFormat.short(r.average7)).foregroundStyle(.secondary).monospacedDigit()
                    }.width(90)
                    TableColumn("Cap") { r in
                        Button(r.capMin.map { "\($0)m" } ?? "Set a cap") {
                            if model.isPro { capSheet = r } else { proSheet = true }
                        }
                        .buttonStyle(.plain).foregroundStyle(r.capMin == nil ? Color.accentColor : Color.primary)
                    }.width(90)
                }
                .contextMenu(forSelectionType: String.self) { keys in
                    let target = all.filter { keys.contains($0.key) }
                    Menu("Reclassify") {
                        ForEach(ActivityCategory.allCases.filter { $0 != .offline }) { c in Button(c.label) { pending = (keys, c) } }
                    }
                    if let one = target.first, keys.count == 1 {
                        Button("Set cap…") { if model.isPro { capSheet = one } else { proSheet = true } }
                    }
                    Button("Exclude from tracking") { exclude(target) }
                    Divider()
                    Button("Delete recorded time…", role: .destructive) { target.forEach { model.deleteData(itemKey: $0.key) } }
                }
                .scrollEdgeEffectStyle(.hard, for: .top)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog("Apply to past data?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), titleVisibility: .visible) {
            Button("Recalculate past data") { apply(history: true) }
            Button("Only from now") { apply(history: false) }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: {
            Text("Past days can be recalculated with the new category, or left as they were recorded.")
        }
        .sheet(item: $capSheet) { CapSheet(row: $0) }
        .sheet(isPresented: $proSheet) { ProSheet(feature: .caps) }
        .onAppear { if !model.newAppKeys.isEmpty { tab = .unclassified } }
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
            Text("You get a banner once \(row.name) passes this many minutes in a day.").foregroundStyle(.secondary)
            Stepper("\(minutes) min a day", value: $minutes, in: 5...480, step: 5)
            HStack {
                if row.capMin != nil { Button("Remove cap", role: .destructive) { model.setCap(row.key, minutes: nil); dismiss() } }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Set cap") { model.setCap(row.key, minutes: minutes); dismiss() }.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(22).frame(width: 380)
        .onAppear { minutes = row.capMin ?? 15 }
    }
}

// MARK: - Blocks (UI guideline 9.6)

struct BlocksView: View {
    @Environment(AppModel.self) private var model
    @State private var customForm = false
    @State private var showScheduled = false
    @State private var proSheet = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let b = model.activeBlock {
                    HStack(spacing: 12) {
                        Image(systemName: b.symbol).foregroundStyle(FB.Data.offline)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(b.name) block is running").fontWeight(.semibold)
                            Text(b.plannedEnd.map { "\(FBFormat.short(max(0, $0.timeIntervalSince(model.now)))) left" } ?? "Running for \(FBFormat.short(model.now.timeIntervalSince(b.start)))")
                                .foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer()
                        Button("Extend 15 min") { model.extendBlock() }.buttonStyle(.glass)
                        Button("End block") { model.endBlock() }.buttonStyle(.glassProminent)
                    }
                    .padding(14).glassEffect(.regular, in: .rect(cornerRadius: 20))
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Start a block").font(.headline)
                        Spacer()
                        Button("Custom block…") { customForm = true }.buttonStyle(.glass)
                            .popover(isPresented: $customForm) { CustomBlockForm(isPresented: $customForm) }
                    }
                    Text("Nudges are off while a block runs and the time is logged as offline unless the block says otherwise.")
                        .foregroundStyle(.secondary)
                    VStack(spacing: 0) {
                        ForEach(model.templates) { t in
                            HStack(spacing: 14) {
                                Image(systemName: t.symbol).frame(width: 24).foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(t.name).fontWeight(.medium)
                                    Text("\(t.defaultMin) min, logged as \(t.category.label.lowercased())\(t.rewarded && model.playfulOn ? ", earns coins" : "")")
                                        .font(.callout).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Start") { model.startBlock(t, minutes: t.defaultMin) }.buttonStyle(.glass).controlSize(.large)
                            }
                            .padding(.vertical, 8)
                            Hairline()
                        }
                    }.padding(.top, 8)
                }

                scheduled
                history
                stats
            }
            .padding(.horizontal, 32).padding(.vertical, 24)
        }
    }

    private var scheduled: some View {
        ProGated(feature: .scheduledBlocks) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Scheduled blocks").font(.headline)
                    Spacer()
                    Button("Add scheduled block") { showScheduled = true }.buttonStyle(.glass)
                }
                if model.scheduledBlocks.isEmpty {
                    Text("Recurring blocks such as Gym on Monday, Wednesday and Friday start by themselves.").foregroundStyle(.secondary)
                }
                ForEach(model.scheduledBlocks) { s in
                    HStack {
                        Text(model.templates.first { $0.id == s.templateID }?.name ?? "Block").fontWeight(.medium)
                        Text(daysText(s)).foregroundStyle(.secondary)
                        Text("\(String(format: "%02d:%02d", s.startMinute / 60, s.startMinute % 60)), \(s.durationMin) min").monospacedDigit().foregroundStyle(.secondary)
                        Spacer()
                        Button("Remove", role: .destructive) { model.saveScheduledBlocks(model.scheduledBlocks.filter { $0.id != s.id }) }.buttonStyle(.plain).foregroundStyle(.secondary)
                    }.padding(.vertical, 4)
                    Hairline()
                }
            }
        }
        .sheet(isPresented: $showScheduled) { ScheduledBlockForm() }
    }

    private func daysText(_ s: ScheduledBlock) -> String {
        let syms = Calendar.current.shortWeekdaySymbols
        return s.weekdays.sorted().map { syms[$0 - 1] }.joined(separator: ", ")
    }

    private var history: some View {
        let items = model.blockHistory()
        return VStack(alignment: .leading, spacing: 6) {
            Text("Recent blocks").font(.headline)
            if items.isEmpty { Text("No blocks yet. Start one above.").foregroundStyle(.secondary) }
            ForEach(items) { b in
                HStack {
                    Image(systemName: b.symbol).frame(width: 22).foregroundStyle(.secondary)
                    Text(b.name).fontWeight(.medium)
                    Text(dayText(b.start)).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(FBFormat.hhmm(b.start)) to \(FBFormat.hhmm(b.effectiveEnd(now: model.now)))").foregroundStyle(.secondary).monospacedDigit()
                    Text(FBFormat.short(b.effectiveEnd(now: model.now).timeIntervalSince(b.start))).fontWeight(.medium).monospacedDigit().frame(width: 70, alignment: .trailing)
                }.padding(.vertical, 3)
                Hairline()
            }
        }
    }

    private func dayText(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "EEE d MMM"; return f.string(from: d)
    }

    private var stats: some View {
        ProGated(feature: .blockStats) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Block stats, last 14 days").font(.headline)
                let totals = model.blockTotals(days: 14)
                if totals.isEmpty { Text("Time per block shows up here once you have used some.").foregroundStyle(.secondary) }
                ForEach(totals, id: \.name) { t in
                    HStack { Image(systemName: t.symbol).frame(width: 22).foregroundStyle(.secondary); Text(t.name); Text("\(t.count)×").foregroundStyle(.secondary); Spacer(); Text(FBFormat.short(t.seconds)).fontWeight(.medium).monospacedDigit() }
                        .padding(.vertical, 3)
                    Hairline()
                }
                if model.macUsedDuringBlockToday > 60 {
                    Text("Used Mac during blocks today: \(FBFormat.short(model.macUsedDuringBlockToday)).").foregroundStyle(.secondary)
                }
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
                    Toggle(Calendar.current.shortWeekdaySymbols[d - 1], isOn: Binding(get: { days.contains(d) }, set: { if $0 { days.insert(d) } else { days.remove(d) } })).toggleStyle(.button)
                }
            }
            DatePicker("Starts at", selection: $time, displayedComponents: .hourAndMinute)
            Stepper("\(minutes) min", value: $minutes, in: 10...480, step: 10)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Add") {
                    let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                    model.saveScheduledBlocks(model.scheduledBlocks + [ScheduledBlock(templateID: templateID, weekdays: Array(days), startMinute: (c.hour ?? 0) * 60 + (c.minute ?? 0), durationMin: minutes)])
                    dismiss()
                }.buttonStyle(.glassProminent).disabled(days.isEmpty)
            }
        }.padding(22).frame(width: 440)
    }
}
