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
        case .week: "chart.bar"
        case .month: "calendar"
        case .apps: "square.grid.2x2"
        case .blocks: "capsule.lefthalf.filled"
        case .journey: "point.topleft.down.to.point.bottomright.curvepath"
        case .settings: "gearshape"
        }
    }
}

enum DashboardRange: String, CaseIterable, Identifiable { case day = "Day", week = "Week", month = "Month"; var id: String { rawValue } }

/// The main window: the place at the back, a glass sidebar, and one opaque paper sheet that holds everything to read.
struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @State private var date = Date()
    @State private var search = ""
    @State private var room = Room.wide

    var body: some View {
        HStack(spacing: 8) {
            Sidebar().frame(width: 196)
            VStack(spacing: 0) {
                header.frame(height: 34).padding(.horizontal, 32).frame(minWidth: 0, maxWidth: .infinity).padding(.top, 7)
                detail.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(minWidth: 0, maxWidth: .infinity)
            .background(FB.Ink.paper)
            .clipShape(RoundedRectangle(cornerRadius: FB.Radius.sheet, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: FB.Radius.sheet, style: .continuous).strokeBorder(FB.Ink.edge, lineWidth: 1))
        }
        .padding(8)
        .background { WindowBackdrop() }
        .background { WindowButtonsInset() }
        .environment(\.room, room)
        .onGeometryChange(for: Room.self) { Room(window: $0.size.width) } action: { room = $0 }
        .ignoresSafeArea()
        .foregroundStyle(FB.Ink.ink)
        .frame(minWidth: Room.minimum, minHeight: 600)
        .background { shortcuts }
        .onChange(of: model.dashboardDate) { _, new in if let new { date = new; model.dashboardDate = nil } }
        .onAppear { date = model.dashboardDate ?? (model.demo ? model.now : date); model.dashboardDate = nil }
        .onChange(of: model.openAppsRequest) { _, on in if on { model.dashboardSection = .apps; model.openAppsRequest = false } }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 17, weight: .semibold)).lineLimit(1).accessibilityAddTraits(.isHeader)
            if ranged {
                HStack(spacing: 0) {
                    stepButton("chevron.left", "Previous", enabled: true) { shift(-1) }.keyboardShortcut(.leftArrow, modifiers: .command)
                    stepButton("chevron.right", "Next", enabled: canGoForward) { shift(1) }.keyboardShortcut(.rightArrow, modifiers: .command)
                }
            }
            Spacer(minLength: 8)
            if let b = model.activeBlock, model.dashboardSection != .blocks {
                Button { model.endBlock() } label: { Label(room == .wide ? "\(b.name) \(model.blockCaption(b))" : model.blockCaption(b), systemImage: b.symbol).monospacedDigit() }
                    .buttonStyle(.raised(height: 30)).help("End the \(b.name) block")
            }
            if ranged {
                PillPicker(options: DashboardRange.allCases, selection: range) { $0.rawValue }.fixedSize()
                Button { model.dashboardSection = .apps } label: { Image(systemName: "magnifyingglass").frame(width: 34, height: 34).contentShape(Circle()) }
                    .buttonStyle(.plain).glassEffect(.regular, in: .circle).help("Search apps and sites").accessibilityLabel("Search apps and sites")
            }
            switch model.dashboardSection {
            case .apps: SearchPill(text: $search)
            case .plan: PlanAccessNote()
            case .blocks: NewBlockButton()
            case .journey: if model.playfulOn { CoinsNote() }
            default: EmptyView()
            }
        }
    }

    private func stepButton(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 12, weight: .medium)).frame(width: 30, height: 34).contentShape(Rectangle()) }
            .buttonStyle(.plain).foregroundStyle(enabled ? FB.Ink.ink : FB.Ink.stone).disabled(!enabled).help(label).accessibilityLabel(label)
    }

    @ViewBuilder private var detail: some View {
        switch model.dashboardSection {
        case .today: TodayView(date: date)
        case .plan: PlanView()
        case .week: WeekView(date: date, onOpenDay: { d in date = d; model.dashboardSection = .today })
        case .month: MonthView(date: date, onOpenDay: { d in date = d; model.dashboardSection = .today })
        case .apps: AppsView(search: search)
        case .blocks: BlocksView()
        case .journey: if model.playfulOn { JourneyView() } else { JourneyOffer() }
        case .settings: SettingsView()
        }
    }

    private var title: String {
        let f = DateFormatter()
        switch model.dashboardSection {
        case .today:
            let thisYear = model.dayCal.calendar.isDate(date, equalTo: model.now, toGranularity: .year)
            f.dateFormat = (room == .wide ? "EEEE, d MMMM" : room == .medium ? "EEEE, d MMM" : "EEE, d MMM") + (thisYear ? "" : " yyyy")
            return f.string(from: date)
        case .week:
            let w = model.weekInterval(containing: date), last = w.end.addingTimeInterval(-6 * 3600)
            f.dateFormat = room == .narrow ? "d MMM" : "d MMMM"
            let end = f.string(from: last)
            if model.dayCal.calendar.isDate(w.start, equalTo: last, toGranularity: .month) { f.dateFormat = "d" }
            return "\(f.string(from: w.start)) – \(end)"
        case .month: f.dateFormat = "MMMM yyyy"; return f.string(from: date)
        case .plan: f.dateFormat = "EEEE"; return "Plan for \(f.string(from: model.now))"
        default: return model.dashboardSection.title
        }
    }

    // MARK: Range

    private var range: Binding<DashboardRange> {
        Binding(get: {
            switch model.dashboardSection { case .week: .week; case .month: .month; default: .day }
        }, set: { r in
            switch r { case .day: model.dashboardSection = .today; case .week: model.dashboardSection = .week; case .month: model.dashboardSection = .month }
        })
    }

    private var ranged: Bool { [.today, .week, .month].contains(model.dashboardSection) }

    /// ⌘1, ⌘2 and ⌘3 for Day, Week and Month (guideline 8.5). ⌘F searches.
    private var shortcuts: some View {
        HStack {
            Button("") { model.dashboardSection = .today }.keyboardShortcut("1", modifiers: .command)
            Button("") { model.dashboardSection = .week }.keyboardShortcut("2", modifiers: .command)
            Button("") { model.dashboardSection = .month }.keyboardShortcut("3", modifiers: .command)
            Button("") { model.dashboardSection = .apps }.keyboardShortcut("f", modifiers: .command)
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

/// Glass over the place. With Reduce Transparency it is plain paper.
private struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: FB.Radius.sheet, style: .continuous)
        VStack(alignment: .leading, spacing: 2) {
            Color.clear.frame(height: 34)
            row(.today)
            if model.showPlan { row(.plan) }
            row(.week)
            row(.month)
            Color.clear.frame(height: 14)
            row(.apps, badge: model.newAppKeys.count)
            row(.blocks)
            row(.journey)
            Spacer(minLength: 8)
            TrialFooter()
            row(.settings)
        }
        .padding(.horizontal, 10).padding(.vertical, 12)
        .frame(maxHeight: .infinity)
        .background {
            if solid { shape.fill(FB.Ink.paper) } else {
                ZStack { Rectangle().fill(.ultraThinMaterial); scheme == .dark ? Color(hex: 0x14181E, opacity: 0.62) : Color(hex: 0xF6F4EF, opacity: 0.55) }.clipShape(shape)
            }
        }
        .overlay(shape.strokeBorder(scheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.55), lineWidth: 1))
        .accessibilityElement(children: .contain).accessibilityLabel("Sections")
    }

    private func row(_ s: DashboardSection, badge: Int = 0) -> some View {
        let on = model.dashboardSection == s
        return Button { model.dashboardSection = s } label: {
            HStack(spacing: 10) {
                Image(systemName: s.symbol).font(.system(size: 13)).frame(width: 18)
                Text(s.title).fontWeight(on ? .semibold : .regular)
                Spacer(minLength: 0)
                if badge > 0 { Text("\(badge)").font(.system(size: 11)).monospacedDigit().foregroundStyle(FB.Ink.ink2).accessibilityLabel("\(badge) to sort") }
            }
            .padding(.horizontal, 10).frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? FB.Ink.press : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A screen that needs Pro keeps its place and says what it would show.
struct LockedScreen: View {
    @Environment(AppModel.self) private var model
    let feature: ProFeature
    @State private var show = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(feature.title).font(.system(size: 22, weight: .semibold))
            Text("\(feature.blurb) This is part of Pro.").frame(maxWidth: 420, alignment: .leading)
            Button(model.entitlements.status == .free ? "Try Pro free for 14 days" : "Unlock Pro") { show = true }.buttonStyle(.ink).padding(.top, 8)
        }
        .padding(32).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sheet(isPresented: $show) { ProSheet(feature: feature) }
    }
}
