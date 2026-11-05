import SwiftUI
import AppKit
import FBCore

enum DashboardSection: String, Hashable, CaseIterable, Identifiable {
    case today, plan, week, month, apps, blocks, journey, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .today: "Today"
        case .plan: "Plan"
        case .week: "Week"
        case .month: "Month"
        case .apps: "Apps & Sites"
        case .blocks: "Blocks"
        case .journey: "Journey"
        case .settings: "Settings"
        }
    }
    var symbol: String {
        switch self {
        case .today: "clock"
        case .plan: "calendar.day.timeline.left"
        case .week: "calendar"
        case .month: "square.grid.3x3"
        case .apps: "square.grid.2x2"
        case .blocks: "capsule.lefthalf.filled"
        case .journey: "point.topleft.down.to.point.bottomright.curvepath"
        case .settings: "gearshape"
        }
    }
}

enum DashboardRange: String, CaseIterable, Identifiable { case day = "Day", week = "Week", month = "Month"; var id: String { rawValue } }

/// Sidebar + detail (UI guideline 3.2). System sidebar, toolbar and sheets; glass comes from the system.
struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @State private var date = Date()
    @State private var search = ""
    @State private var showProSheet = false

    var body: some View {
        @Bindable var m = model
        NavigationSplitView {
            List(selection: $m.dashboardSection) {
                Section {
                    row(.today)
                    if model.showPlan { row(.plan) }
                    row(.week)
                    row(.month)
                }
                Section {
                    row(.apps)
                    row(.blocks)
                    if model.playfulOn { row(.journey) }
                }
                Section { row(.settings) }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 260)
            .safeAreaInset(edge: .bottom) { TrialFooter() }
        } detail: {
            detail
                .navigationTitle(title)
                .toolbar { toolbar }
                .modifier(AppsSearch(enabled: model.dashboardSection == .apps, text: $search))
                .frame(minWidth: 640)
        }
        .frame(minWidth: 900, minHeight: 600)
        .onChange(of: model.dashboardDate) { _, new in if let new { date = new; model.dashboardDate = nil } }
        .onAppear { if let d = model.dashboardDate { date = d; model.dashboardDate = nil } }
        .onChange(of: model.openAppsRequest) { _, on in if on { model.dashboardSection = .apps; model.openAppsRequest = false } }
    }

    private func row(_ s: DashboardSection) -> some View {
        Label(s.title, systemImage: s.symbol).tag(s)
            .badge(s == .apps && !model.newAppKeys.isEmpty ? model.newAppKeys.count : 0)
    }

    @ViewBuilder private var detail: some View {
        switch model.dashboardSection {
        case .today: TodayView(date: date, onSelectDay: { date = $0 })
        case .plan: PlanView()
        case .week: WeekView(date: date, onOpenDay: { d in date = d; model.dashboardSection = .today })
        case .month: MonthView(date: date, onOpenDay: { d in date = d; model.dashboardSection = .today })
        case .apps: AppsView(search: search)
        case .blocks: BlocksView()
        case .journey: JourneyView()
        case .settings: SettingsView(embedded: true)
        }
    }

    private var title: String {
        let section = model.dashboardSection
        let f = DateFormatter()
        switch section {
        case .today:
            if model.dayCal.dayKey(for: date) == model.dayKey { f.dateFormat = "EEEE, d MMMM" } else { f.dateFormat = "EEEE, d MMMM yyyy" }
            return f.string(from: date)
        case .week:
            let w = model.weekInterval(containing: date)
            let a = DateFormatter(), b = DateFormatter()
            a.dateFormat = "d MMMM"; b.dateFormat = "d MMMM"
            return "\(a.string(from: w.start)) to \(b.string(from: w.end.addingTimeInterval(-3600 * 6)))"
        case .month:
            f.dateFormat = "MMMM yyyy"; return f.string(from: date)
        default: return section.title
        }
    }

    private var rangeBinding: Binding<DashboardRange> {
        Binding(get: {
            switch model.dashboardSection { case .week: .week; case .month: .month; default: .day }
        }, set: { r in
            switch r { case .day: model.dashboardSection = .today; case .week: model.dashboardSection = .week; case .month: model.dashboardSection = .month }
        })
    }

    private var ranged: Bool { [.today, .week, .month].contains(model.dashboardSection) }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if ranged {
            ToolbarItemGroup(placement: .navigation) {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .keyboardShortcut(.leftArrow, modifiers: []).help("Previous").accessibilityLabel("Previous")
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .keyboardShortcut(.rightArrow, modifiers: []).help("Next").accessibilityLabel("Next").disabled(!canGoForward)
            }
            ToolbarItem(placement: .principal) {
                Picker("Range", selection: rangeBinding) { ForEach(DashboardRange.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).frame(width: 190)
                    .background { shortcutButtons }
            }
        }
        if let b = model.activeBlock {
            ToolbarItem(placement: .primaryAction) {
                Button { model.endBlock() } label: {
                    HStack(spacing: 6) { Image(systemName: b.symbol); Text("\(b.name)  \(blockTime(b))").monospacedDigit() }
                }
                .help("End \(b.name) block")
            }
        }
        if model.dashboardSection == .journey {
            ToolbarItem(placement: .primaryAction) {
                HStack(spacing: 6) { Image(systemName: "circle.hexagongrid.fill"); Text("\(model.coins) coins").fontWeight(.semibold).monospacedDigit() }
                    .accessibilityElement(children: .combine)
            }
        }
    }

    private func blockTime(_ b: BlockInstance) -> String {
        if let e = b.plannedEnd { return "\(FBFormat.short(max(0, e.timeIntervalSince(model.now)))) left" }
        return FBFormat.short(model.now.timeIntervalSince(b.start))
    }

    /// ⌘1 / ⌘2 / ⌘3 for Day, Week, Month (guideline 8.5).
    private var shortcutButtons: some View {
        HStack {
            Button("") { model.dashboardSection = .today }.keyboardShortcut("1", modifiers: .command)
            Button("") { model.dashboardSection = .week }.keyboardShortcut("2", modifiers: .command)
            Button("") { model.dashboardSection = .month }.keyboardShortcut("3", modifiers: .command)
        }.opacity(0).frame(width: 0, height: 0).accessibilityHidden(true)
    }

    private var unit: Calendar.Component {
        switch model.dashboardSection { case .week: .weekOfYear; case .month: .month; default: .day }
    }

    private var canGoForward: Bool {
        let next = model.dayCal.calendar.date(byAdding: unit, value: 1, to: date) ?? date
        switch model.dashboardSection {
        case .week: return model.weekInterval(containing: next).start <= model.now
        case .month: return model.dayCal.calendar.dateInterval(of: .month, for: next)?.start ?? next <= model.now
        default: return model.dayCal.dayStart(containing: next) <= model.now
        }
    }

    private func shift(_ n: Int) {
        if let d = model.dayCal.calendar.date(byAdding: unit, value: n, to: date), n < 0 || canGoForward { date = d }
    }
}

/// Used when a screen has no data yet.
struct EmptyDay: View {
    var body: some View {
        ContentUnavailableView {
            Label("Not enough data yet", systemImage: "chart.bar.xaxis")
        } description: {
            Text("Use your Mac for a bit, then check back.")
        }
    }
}

struct LockedScreen: View {
    @Environment(AppModel.self) private var model
    let feature: ProFeature
    @State private var show = false
    var body: some View {
        ContentUnavailableView {
            Label(feature.title, systemImage: "lock")
        } description: {
            Text("\(feature.blurb) This is part of Pro.")
        } actions: {
            Button(model.entitlements.status == .free ? "Try Pro free for 14 days" : "Unlock Pro") { show = true }.buttonStyle(.glass)
        }
        .sheet(isPresented: $show) { ProSheet(feature: feature) }
    }
}

/// The toolbar search field exists only where it does something.
struct AppsSearch: ViewModifier {
    let enabled: Bool
    @Binding var text: String
    func body(content: Content) -> some View {
        if enabled { content.searchable(text: $text, placement: .toolbar, prompt: "Search apps and sites") } else { content }
    }
}
