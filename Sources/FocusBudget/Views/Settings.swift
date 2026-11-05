import SwiftUI
import AppKit
import UserNotifications
import FBCore

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, budget, nudges, tracking, plan, playful, appearance, privacy, permissions, licence
    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: "General"
        case .budget: "Budget"
        case .nudges: "Nudges"
        case .tracking: "Tracking"
        case .plan: "Plan"
        case .playful: "Playful"
        case .appearance: "Appearance"
        case .privacy: "Privacy and data"
        case .permissions: "Permissions"
        case .licence: "Licence"
        }
    }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .budget: "capsule.lefthalf.filled"
        case .nudges: "bell"
        case .tracking: "scope"
        case .plan: "calendar.day.timeline.left"
        case .playful: "pawprint"
        case .appearance: "paintbrush"
        case .privacy: "lock"
        case .permissions: "checkmark.shield"
        case .licence: "key"
        }
    }
}

/// Standard tabbed settings (guideline 3.1). `embedded` shows the same tabs inside the dashboard.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    var embedded = false

    var body: some View {
        @Bindable var m = model
        if embedded {
            // Inside the dashboard the ten tabs would not fit in the toolbar, so they become a plain list on the left.
            HStack(spacing: 0) {
                List(SettingsTab.allCases, selection: $m.settingsTab) { t in
                    Label(t.title, systemImage: t.symbol).tag(t)
                }
                .listStyle(.sidebar).frame(width: 190)
                Divider()
                tabContent(model.settingsTab).id(model.settingsTab)
            }
        } else {
            TabView(selection: $m.settingsTab) {
                ForEach(SettingsTab.allCases) { t in
                    Tab(t.title, systemImage: t.symbol, value: t) { tabContent(t) }
                }
            }
            .frame(minWidth: 620, minHeight: 460)
        }
    }

    @ViewBuilder private func tabContent(_ t: SettingsTab) -> some View {
        Form {
            switch t {
            case .general: GeneralTab()
            case .budget: BudgetTab()
            case .nudges: NudgesTab()
            case .tracking: TrackingTab()
            case .plan: PlanTab()
            case .playful: PlayfulTab()
            case .appearance: AppearanceTab()
            case .privacy: PrivacyTab()
            case .permissions: PermissionsTab()
            case .licence: LicenceTab()
            }
        }
        .formStyle(.grouped)
    }
}

private struct GeneralTab: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Section("Startup") {
            Toggle("Open at login", isOn: model.binding(\.launchAtLogin))
            Picker("Show Focus Budget in", selection: model.binding(\.displayMode)) {
                ForEach(DisplayMode.allCases) { Text($0.label).tag($0) }
            }
            Toggle("Show time left next to the menu bar icon", isOn: model.binding(\.menuBarShowsText))
        }
        Section("Shortcuts") {
            LabeledContent("Toggle Productive Mode") {
                HStack { Text("Control Option").foregroundStyle(.secondary)
                    Picker("Key", selection: model.binding(\.hotkeyLetter)) { ForEach(GlobalHotKey.letters, id: \.self) { Text($0).tag($0) } }.labelsHidden().frame(width: 70)
                }
            }
        }
        Section("Language") {
            LabeledContent("Language") {
                Button("Open language settings") {
                    if let u = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") { NSWorkspace.shared.open(u) }
                }
            }
            Text("Focus Budget follows the language you set for it in System Settings.").font(.callout).foregroundStyle(.secondary)
        }
    }
}

private struct BudgetTab: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Section("Daily distraction budget") {
            MinutesRow(title: "Weekdays", value: model.binding(\.weekdayBudgetMin))
            MinutesRow(title: "Weekends", value: model.binding(\.weekendBudgetMin))
            Picker("Counts", selection: model.binding(\.scope)) { ForEach(BudgetScope.allCases) { Text($0.label).tag($0) } }
            if model.settings.scope == .workHours {
                DatePicker("Work hours start", selection: minuteBinding(\.workHours.startMinute), displayedComponents: .hourAndMinute)
                DatePicker("Work hours end", selection: minuteBinding(\.workHours.endMinute), displayedComponents: .hourAndMinute)
            }
            Stepper("Day starts at \(String(format: "%02d:00", model.settings.dayStartHour))", value: model.binding(\.dayStartHour), in: 0...8)
            Text("Late-night work counts to the previous day until then.").font(.callout).foregroundStyle(.secondary)
        }
        Section("Extra time") {
            Stepper("“5 more minutes” \(model.settings.extensionsPerDay) times a day", value: model.binding(\.extensionsPerDay), in: 0...6)
            Text("Extra minutes still count as distracting time in your stats.").font(.callout).foregroundStyle(.secondary)
        }
    }

    private func minuteBinding(_ kp: WritableKeyPath<AppSettings, Int>) -> Binding<Date> {
        Binding(get: { model.dayCal.date(on: Date(), minuteOfDay: model.settings[keyPath: kp]) },
                set: { d in let c = Calendar.current.dateComponents([.hour, .minute], from: d); model.update { $0[keyPath: kp] = (c.hour ?? 0) * 60 + (c.minute ?? 0) } })
    }
}

private struct MinutesRow: View {
    let title: String
    @Binding var value: Int
    var body: some View {
        LabeledContent(title) {
            HStack {
                Slider(value: Binding(get: { Double(value) }, set: { value = Int($0) }), in: 5...240, step: 5).frame(width: 200)
                TextField("", value: $value, format: .number).frame(width: 50).multilineTextAlignment(.trailing)
                Text("min").foregroundStyle(.secondary)
                Stepper("", value: $value, in: 5...600, step: 5).labelsHidden()
            }
        }
    }
}

private struct NudgesTab: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Section("How firmly to nudge") {
            Picker("After the budget runs out", selection: model.binding(\.nudgeLevel)) {
                ForEach(NudgeLevel.allCases) { Text($0.label).tag($0) }
            }.pickerStyle(.segmented).disabled(!model.isPro && model.settings.nudgeLevel == .gentle ? false : false)
            Text(model.settings.nudgeLevel.blurb).font(.callout).foregroundStyle(.secondary)
            if !model.isPro && model.settings.nudgeLevel != .gentle {
                Text("Firm and Strict need Pro. Until then, nudges behave as Gentle.").font(.callout).foregroundStyle(.secondary)
            }
            LockedNote(feature: .escalation)
        }
        Section("When you drift") {
            LabeledContent("Wait before the banner") {
                HStack { Slider(value: Binding(get: { Double(model.settings.graceDelaySec) }, set: { v in model.update { $0.graceDelaySec = Int(v) } }), in: 0...120, step: 5).frame(width: 200)
                    Text("\(model.settings.graceDelaySec) s").monospacedDigit().frame(width: 46, alignment: .trailing) }
            }
            Picker("Tone", selection: model.binding(\.tone)) { ForEach(TonePreset.allCases) { Text($0.label).tag($0) } }
        }
        Section("Notifications at") {
            Toggle("50% of the budget", isOn: model.binding(\.notify50))
            Toggle("80% of the budget", isOn: model.binding(\.notify80))
            Toggle("100% of the budget", isOn: model.binding(\.notify100))
        }
        Section("Stay quiet during") {
            Toggle("Do Not Disturb and Focus", isOn: model.binding(\.respectDND))
            if model.settings.respectDND && !model.focusStatusAuthorized {
                HStack { Text("Allow Focus Budget to see your Focus status.").font(.callout).foregroundStyle(.secondary); Spacer(); Button("Allow") { model.requestFocusStatus() } }
            }
            LabeledContent("Presenting apps") {
                Text(model.settings.presentingBundleIDs.map { model.displayName(bundleID: $0) }.joined(separator: ", ")).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
            Text("Nudges are also off during blocks and meetings.").font(.callout).foregroundStyle(.secondary)
        }
    }
}

struct LockedNote: View {
    @Environment(AppModel.self) private var model
    let feature: ProFeature
    @State private var show = false
    var body: some View {
        ProLockNote(feature: feature, showSheet: $show).sheet(isPresented: $show) { ProSheet(feature: feature) }
    }
}

private struct TrackingTab: View {
    @Environment(AppModel.self) private var model
    @State private var newRuleHost = ""
    @State private var newRuleCategory: ActivityCategory = .productive
    var body: some View {
        Section("Idle") {
            Stepper("Pause tracking after \(model.settings.idleThresholdMin) min without input", value: model.binding(\.idleThresholdMin), in: 1...30)
            Stepper("Ask what it was after \(model.settings.awayPromptMin) min away", value: model.binding(\.awayPromptMin), in: 5...120, step: 5)
            LabeledContent("Counts as active while idle") {
                Text(model.settings.countWhileIdleBundleIDs.prefix(4).map { model.displayName(bundleID: $0) }.joined(separator: ", ") + "…").foregroundStyle(.secondary)
            }
        }
        Section("Websites") {
            Toggle("Track the website host in browsers", isOn: Binding(get: { model.settings.websiteTracking }, set: { on in
                if on { model.startTrial() }
                model.update { $0.websiteTracking = on }
            })).disabled(!model.isPro && model.entitlements.status != .free)
            Text("Only the host, such as youtube.com, is read. Each browser asks for permission once.").font(.callout).foregroundStyle(.secondary)
            LockedNote(feature: .websiteTracking)
        }
        Section("Schedule") {
            Toggle("Track only on chosen days and hours", isOn: model.binding(\.trackingScheduleOnly))
            if model.settings.trackingScheduleOnly {
                HStack {
                    ForEach(1...7, id: \.self) { d in
                        Toggle(Calendar.current.shortWeekdaySymbols[d - 1], isOn: Binding(get: { model.settings.trackingWeekdays.contains(d) }, set: { on in
                            model.update { if on { $0.trackingWeekdays.append(d) } else { $0.trackingWeekdays.removeAll { $0 == d } } }
                        })).toggleStyle(.button)
                    }
                }
                Text("Hours follow your work hours in the Budget tab.").font(.callout).foregroundStyle(.secondary)
            }
        }
        Section("Starting profile") {
            Picker("Role", selection: model.binding(\.role)) { ForEach(Role.allCases) { Text($0.label).tag($0) } }
            Text(model.settings.role.blurb).font(.callout).foregroundStyle(.secondary)
        }
        Section("Never recorded") {
            if model.settings.excludedBundleIDs.isEmpty && model.settings.excludedHosts.isEmpty {
                Text("Nothing is excluded. Add a password manager or a banking site if you want it never recorded.").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(model.settings.excludedBundleIDs + model.settings.excludedHosts, id: \.self) { key in
                HStack { Text(model.displayName(bundleID: key, host: key.contains(".") && !key.hasPrefix("com.") ? key : nil)); Spacer()
                    Button("Remove") { model.update { $0.excludedBundleIDs.removeAll { $0 == key }; $0.excludedHosts.removeAll { $0 == key } } }.buttonStyle(.plain).foregroundStyle(Color.accentColor) }
            }
            HStack {
                TextField("Site host, such as bank.example", text: $newRuleHost).textFieldStyle(.roundedBorder)
                Button("Exclude") { let h = newRuleHost.trimmingCharacters(in: .whitespaces).lowercased(); if !h.isEmpty { model.update { $0.excludedHosts.append(h) }; newRuleHost = "" } }
            }
        }
        Section("Your rules") {
            if model.rules.isEmpty { Text("Categories you change are listed here.").font(.callout).foregroundStyle(.secondary) }
            ForEach(model.rules) { r in
                HStack { Text(r.kind == .app ? model.displayName(bundleID: r.pattern) : r.pattern); Spacer(); Text(r.category.label).foregroundStyle(.secondary)
                    Button("Remove") { model.removeRule(r) }.buttonStyle(.plain).foregroundStyle(Color.accentColor) }
            }
            HStack {
                TextField("Site host", text: $newRuleHost).textFieldStyle(.roundedBorder)
                Picker("", selection: $newRuleCategory) { ForEach(ActivityCategory.allCases.filter { $0 != .offline }) { Text($0.label).tag($0) } }.labelsHidden().frame(width: 130)
                Button("Add rule") { let h = newRuleHost.trimmingCharacters(in: .whitespaces).lowercased(); if !h.isEmpty { model.setRule(ClassificationRule(kind: .host, pattern: h, category: newRuleCategory), applyToHistory: false); newRuleHost = "" } }
            }
        }
    }
}

private struct PlanTab: View {
    @Environment(AppModel.self) private var model
    @State private var keyword = ""
    @State private var template = "gym"
    @State private var proSheet = false
    var body: some View {
        Section("Calendar") {
            Text("Read-only. Focus Budget looks at your calendar to find free stretches and to know when you are in a meeting. Event titles are used while you look at them and are never stored.")
                .font(.callout).foregroundStyle(.secondary)
            if model.settings.calendarEnabled {
                if model.calendarAccess == .granted || model.demo {
                    let cals = model.demo ? [PlanService.Source(id: "demo-work", title: "Work", account: "iCloud"), .init(id: "demo-personal", title: "Personal", account: "iCloud")] : model.planService.calendars()
                    ForEach(cals) { c in
                        Toggle("\(c.title) (\(c.account))", isOn: Binding(get: { model.settings.calendarIDs.contains(c.id) }, set: { on in
                            model.update { if on { $0.calendarIDs.append(c.id) } else { $0.calendarIDs.removeAll { $0 == c.id } } }
                        }))
                    }
                    ForEach(model.settings.calendarIDs.filter { id in !cals.contains { $0.id == id } }, id: \.self) { _ in
                        HStack { Text("Not found").foregroundStyle(.secondary) }
                    }
                } else {
                    HStack { Text("Calendar access is off").foregroundStyle(.secondary); Spacer(); Button("Open System Settings") { PlanService.openPrivacySettings(calendar: true) } }
                }
                Button("Turn off Calendar") { model.disconnectCalendar() }
            } else {
                HStack {
                    Text("Calendar is off").foregroundStyle(.secondary); Spacer()
                    Button("Connect Calendar") {
                        if model.isPro || model.entitlements.status == .free { model.startTrialIfFirstProUse(); Task { await model.connectCalendar() } } else { proSheet = true }
                    }
                }
            }
            LockedNote(feature: .todayPlan)
        }
        if model.settings.calendarEnabled {
            Section("Focus windows") {
                Stepper("At least \(model.settings.windowMinLenMin) minutes", value: model.binding(\.windowMinLenMin), in: 20...120, step: 5)
                Stepper("\(model.settings.bufferMin) minutes before and after meetings", value: model.binding(\.bufferMin), in: 0...20)
                Toggle("Turn on Productive Mode when a protected window starts", isOn: model.binding(\.autoProductiveMode))
                Toggle("Treat tentative events as busy", isOn: model.binding(\.treatTentativeAsBusy))
                Toggle("Scale the budget down on days full of meetings", isOn: model.binding(\.meetingAwareBudget))
                Text("The budget never goes below half of the number you set.").font(.callout).foregroundStyle(.secondary)
            }
            Section("Events that start a block") {
                ForEach(model.calendarRules) { r in
                    HStack { Text("“\(r.keyword)”"); Text("starts").foregroundStyle(.secondary); Text(model.templates.first { $0.id == r.templateID }?.name ?? "Block"); Spacer()
                        Button("Remove") { removeRule(r) }.buttonStyle(.plain).foregroundStyle(Color.accentColor) }
                }
                HStack {
                    TextField("Keyword, such as Gym", text: $keyword).textFieldStyle(.roundedBorder)
                    Picker("", selection: $template) { ForEach(model.templates) { Text($0.name).tag($0.id) } }.labelsHidden().frame(width: 120)
                    Button("Add") { addRule() }.disabled(keyword.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Text("Only the keyword is saved, never the event title.").font(.callout).foregroundStyle(.secondary)
            }
        }
        Section("Reminders") {
            Text("Read-only by default. Pick up to three reminders for today to name the task you return to.").font(.callout).foregroundStyle(.secondary)
            if model.settings.remindersEnabled {
                if model.remindersAccess == .granted || model.demo {
                    let lists = model.demo ? [PlanService.Source(id: "demo-list", title: "Work", account: "iCloud")] : model.planService.reminderLists()
                    ForEach(lists) { l in
                        Toggle("\(l.title) (\(l.account))", isOn: Binding(get: { model.settings.listIDs.contains(l.id) }, set: { on in
                            model.update { if on { $0.listIDs.append(l.id) } else { $0.listIDs.removeAll { $0 == l.id } } }
                        }))
                    }
                } else {
                    HStack { Text("Reminders access is off").foregroundStyle(.secondary); Spacer(); Button("Open System Settings") { PlanService.openPrivacySettings(calendar: false) } }
                }
                Toggle("Let me mark a task done from the focus list", isOn: model.binding(\.markDoneEnabled))
                Text("This is the one thing Focus Budget can change in Reminders.").font(.callout).foregroundStyle(.secondary)
                Button("Turn off Reminders") { model.disconnectReminders() }
            } else {
                HStack {
                    Text("Reminders is off").foregroundStyle(.secondary); Spacer()
                    Button("Connect Reminders") {
                        if model.isPro || model.entitlements.status == .free { model.startTrialIfFirstProUse(); Task { await model.connectReminders() } } else { proSheet = true }
                    }
                }
            }
        }
        .sheet(isPresented: $proSheet) { ProSheet(feature: .todayPlan) }
    }

    private func addRule() {
        let k = keyword.trimmingCharacters(in: .whitespaces)
        try? model.store.saveCalendarRules(model.calendarRules + [CalendarRule(keyword: k, templateID: template)])
        model.reloadCalendarRules(); keyword = ""
    }
    private func removeRule(_ r: CalendarRule) {
        try? model.store.saveCalendarRules(model.calendarRules.filter { $0.id != r.id }); model.reloadCalendarRules()
    }
}

private struct PlayfulTab: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false
    var body: some View {
        Section("Companion, coins and journey") {
            Toggle("Playful layer", isOn: Binding(get: { model.settings.playfulEnabled }, set: { on in
                if on { model.startTrial() }
                model.update { $0.playfulEnabled = on; if on && $0.companion == .none { $0.companion = .pip } }
            })).disabled(!model.isPro && model.entitlements.status != .free)
            Text("Rewards come only from real work and healthy habits. Opening the app earns nothing. Turning this off hides everything and keeps your progress.")
                .font(.callout).foregroundStyle(.secondary)
            LockedNote(feature: .playfulLayer)
        }
        if model.settings.playfulEnabled {
            Section("Look") {
                Picker("Companion", selection: model.binding(\.companion)) {
                    ForEach(CompanionCharacter.allCases) { c in Text(c.label).tag(c) }
                }
                TextField("Name", text: model.binding(\.companionName))
                Toggle("Reduce playful UI", isOn: model.binding(\.reducePlayful))
                Text("Hides the companion, coin counter and chest dots. Your stats stay the same.").font(.callout).foregroundStyle(.secondary)
            }
            Section("Quiet by default") {
                Toggle("Tell me when the weekly chest is ready", isOn: model.binding(\.rewardNotifications))
                Toggle("Soft sounds for chests and quests", isOn: model.binding(\.rewardSounds))
            }
            Section("Progress") {
                Button("Reset coins, items and badges…", role: .destructive) { confirmReset = true }
                Text("This is separate from deleting your activity history, which never touches coins or items.").font(.callout).foregroundStyle(.secondary)
            }
        }
        EmptyView()
            .confirmationDialog("Reset the playful layer?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { model.resetPlayful() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Coins, items, badges and your journey go back to the start.") }
    }
}

private struct AppearanceTab: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Section("Appearance") {
            Picker("Appearance", selection: model.binding(\.appearance)) { ForEach(AppearanceChoice.allCases) { Text($0.label).tag($0) } }.pickerStyle(.segmented)
            Picker("Accent colour", selection: model.binding(\.accent)) {
                ForEach(AccentChoice.allCases) { a in
                    HStack { if let c = a.color { Circle().fill(c).frame(width: 10, height: 10) }; Text(a == .system ? "System" : a.label) }.tag(a)
                }
            }
            Text("Chart colours stay fixed whatever accent you pick, so blue is always productive time.").font(.callout).foregroundStyle(.secondary)
        }
    }
}

private struct PrivacyTab: View {
    @Environment(AppModel.self) private var model
    @State private var confirmAll = false
    @State private var rangeFrom = Calendar.current.date(byAdding: .day, value: -7, to: Date())!
    @State private var rangeTo = Date()
    @State private var confirmRange = false
    @State private var exportDone: String?
    var body: some View {
        Section("Nothing leaves your Mac") {
            Text("Focus Budget makes no network connections about your data and has no account. To check, watch it in Activity Monitor’s Network tab or a network monitor such as Little Snitch.")
                .fixedSize(horizontal: false, vertical: true)
            Text("Window titles, page contents, keystrokes and screenshots are never read.").foregroundStyle(.secondary)
        }
        Section("Store less") {
            Toggle("Never store website hosts", isOn: model.binding(\.neverStoreHosts))
            Toggle("Store only category totals, not which app", isOn: model.binding(\.neverStoreAppDetail))
            Picker("Keep detailed history for", selection: model.binding(\.retentionDays)) {
                Text("30 days").tag(30); Text("90 days").tag(90); Text("1 year").tag(365); Text("Forever").tag(0)
            }
            Text("Daily summaries are kept forever.").font(.callout).foregroundStyle(.secondary)
        }
        Section("Export") {
            Button("Export daily summaries and activity…") { export() }
            if let exportDone { Text(exportDone).font(.callout).foregroundStyle(.secondary) }
        }
        Section("Delete") {
            DatePicker("From", selection: $rangeFrom, displayedComponents: .date)
            DatePicker("To", selection: $rangeTo, displayedComponents: .date)
            Button("Delete this date range…", role: .destructive) { confirmRange = true }
            Button("Delete all tracked data…", role: .destructive) { confirmAll = true }
            Text("Coins, items and badges are not removed.").font(.callout).foregroundStyle(.secondary)
        }
        EmptyView()
            .confirmationDialog("Delete all tracked data?", isPresented: $confirmAll, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) { model.deleteAllData() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("This removes every recorded activity, block and summary. It cannot be undone.") }
            .confirmationDialog("Delete this date range?", isPresented: $confirmRange, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { model.deleteData(from: Calendar.current.startOfDay(for: rangeFrom), to: Calendar.current.startOfDay(for: rangeTo).addingTimeInterval(86_400)) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Activity in that range is removed. It cannot be undone.") }
    }

    private func export() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.prompt = "Export here"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.exportFolderCSV(to: url, from: .distantPast, to: .distantFuture, includeActivities: true)
            exportDone = "Exported to \(url.lastPathComponent)."
        } catch { exportDone = "Export failed: \(error.localizedDescription)" }
    }
}

private struct PermissionsTab: View {
    @Environment(AppModel.self) private var model
    @State private var notifStatus: UNAuthorizationStatus = .notDetermined
    var body: some View {
        Section {
            row("Notifications", why: "Budget alerts and the end of a block.", state: notifText) {
                Button(notifStatus == .notDetermined ? "Allow" : "Open System Settings") {
                    if notifStatus == .notDetermined { Task { _ = await model.notifier.requestAuthorization(); notifStatus = await model.notifier.status() } }
                    else if let u = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(u) }
                }
            }
            row("Browser access (Automation)", why: "Reads the website host in the front tab. Only if you turn on website tracking.", state: model.settings.websiteTracking ? (model.browserAccessDenied ? "Denied" : "On") : "Not needed") {
                Button("Open System Settings") { PlanService.openAutomationSettings() }
            }
            row("Calendars", why: "Finds focus windows and meetings. Read-only.", state: accessText(model.calendarAccess)) {
                Button("Open System Settings") { PlanService.openPrivacySettings(calendar: true) }
            }
            row("Reminders", why: "Lets you pick today’s tasks. Read-only unless you allow mark-done.", state: accessText(model.remindersAccess)) {
                Button("Open System Settings") { PlanService.openPrivacySettings(calendar: false) }
            }
            row("Focus status", why: "Stays quiet while Do Not Disturb is on.", state: model.focusStatusAuthorized ? "Allowed" : "Not allowed") {
                Button("Allow") { model.requestFocusStatus() }
            }
            row("Accessibility", why: "Only needed for window-title rules. Not used in this version and never asked during setup.", state: "Not needed") { EmptyView() }
        }
        .task { notifStatus = await model.notifier.status(); model.refreshAuthorization() }
    }

    private var notifText: String {
        switch notifStatus { case .authorized, .provisional, .ephemeral: "Allowed"; case .denied: "Denied"; default: "Not asked" }
    }
    private func accessText(_ a: PlanService.Access) -> String { switch a { case .granted: "Allowed"; case .denied: "Off"; case .notDetermined: "Not asked" } }

    private func row<B: View>(_ title: String, why: String, state: String, @ViewBuilder button: () -> B) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) { Text(title).fontWeight(.medium); Text(why).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            Spacer()
            Text(state).foregroundStyle(.secondary)
            button()
        }
    }
}

private struct LicenceTab: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let e = model.entitlements
        Section("Focus Budget Pro") {
            LabeledContent("Status", value: statusText(e.status))
            HStack {
                if e.status != .pro { Button(e.status == .free ? "Try Pro free for 14 days" : "Unlock Pro") { if e.status == .free { model.startTrial() } else { Task { await e.buy() } } }.buttonStyle(.glassProminent) }
                if e.status == .free { Button("Unlock Pro") { Task { await e.buy() } }.buttonStyle(.glass) }
                Button("Restore purchases") { Task { await e.restore() } }.buttonStyle(.glass)
            }
            if let p = e.displayPrice { Text("One purchase, \(p). No account, no subscription.").foregroundStyle(.secondary) }
            else { Text("One purchase, no account. Everything you recorded stays on your Mac.").foregroundStyle(.secondary) }
            if let m = e.purchaseMessage { Text(m).font(.callout).foregroundStyle(.secondary) }
        }
        Section("What is free") {
            Text("App tracking, one daily budget, Productive Mode, Gentle nudges, Today and Week, custom blocks, all privacy controls, export and delete. These never lock.")
        }
        Section("What Pro adds") {
            ForEach(ProFeature.shipped) { f in LabeledContent(f.title) { Text(f.blurb).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.trailing) } }
        }
    }

    private func statusText(_ s: ProStatus) -> String {
        switch s {
        case .free: "Free"
        case .trial(let d): "Trial, \(d) \(d == 1 ? "day" : "days") left"
        case .trialEnded: "Trial ended. Your data and settings are kept."
        case .pro: "Pro"
        }
    }
}
