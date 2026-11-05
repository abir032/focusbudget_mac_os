import SwiftUI
import AppKit
import FBCore

/// First run (UI guideline 9.7): one decision per page, progress dots, a persistent Back, a clear primary button.
/// A permission is never requested before its page has explained why.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.openWindow) private var openWindow
    @State private var page: Int
    init(startPage: Int = 0) { _page = State(initialValue: startPage) }
    @State private var notifResult: String?
    @State private var showVerify = false
    private let pages = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                switch page {
                case 0: welcome
                case 1: role
                case 2: budget
                case 3: nudgeStyle
                case 4: classify
                case 5: permissions
                case 6: plan
                default: companion
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            footer
        }
        .padding(.horizontal, 56).padding(.top, 40).padding(.bottom, 28)
        .frame(width: 640, height: 560)
        .sheet(isPresented: $showVerify) { VerifySheet() }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            if page == 0 { Button("How to verify this") { showVerify = true }.buttonStyle(.link) }
            else { Button("Back") { withAnimation(.easeInOut(duration: 0.2)) { page -= 1 } }.buttonStyle(.glass) }
            Spacer()
            HStack(spacing: 7) {
                ForEach(0..<pages, id: \.self) { i in Circle().fill(i == page ? Color.primary : Color.primary.opacity(0.22)).frame(width: 7, height: 7) }
            }
            .padding(.trailing, 8).accessibilityElement(children: .ignore).accessibilityLabel("Page \(page + 1) of \(pages)")
            Button(page == pages - 1 ? "Start" : "Continue") { next() }
                .buttonStyle(.glassProminent).controlSize(.extraLarge).keyboardShortcut(.defaultAction)
        }
    }

    private func next() {
        if page == pages - 1 { finish() } else { withAnimation(.easeInOut(duration: 0.2)) { page += 1 } }
    }

    private func finish() {
        model.update { $0.onboardingDone = true }
        dismissWindow(id: "onboarding")
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "dashboard")
        // The last step: a first nudge, so you see what to expect (spec 6.2 step 9).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            model.presenter?.showBanner(.drift(minutesLeft: model.budget.remainingMinutes), itemKey: "preview")
        }
    }

    // MARK: Pages

    private func title(_ t: String, _ sub: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t).font(.system(size: 28, weight: .semibold)).tracking(-0.4).fixedSize(horizontal: false, vertical: true)
            if let sub { Text(sub).font(.system(size: 15)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(nsImage: AppIcon.capsuleImage(width: 68, height: 30)).accessibilityLabel("Focus Budget capsule icon, about two thirds full")
            title("Nothing leaves your Mac.", "Focus Budget keeps count of where your computer time goes, on this Mac only.").padding(.top, 22)
            VStack(alignment: .leading, spacing: 0) {
                promiseRow("What it records", "The app, and the website host in your browser if you allow it."); Hairline()
                promiseRow("What it never reads", "Window titles, page content, keystrokes or screenshots."); Hairline()
                promiseRow("No account", "There is no sign-up and no server. Delete everything any time.")
            }
            .padding(.top, 26).frame(maxWidth: 460)
        }
    }

    private func promiseRow(_ a: String, _ b: String) -> some View {
        HStack(alignment: .top, spacing: 12) { Text(a).fontWeight(.semibold).frame(width: 140, alignment: .leading); Text(b).frame(maxWidth: .infinity, alignment: .leading) }.padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var role: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("What do you mostly do?", "This picks sensible starting categories. You can change any of them later.")
            VStack(spacing: 0) {
                ForEach(Role.allCases) { r in
                    Button { model.update { $0.role = r } } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: model.settings.role == r ? "largecircle.fill.circle" : "circle").foregroundStyle(model.settings.role == r ? Color.accentColor : .secondary)
                            VStack(alignment: .leading, spacing: 1) { Text(r.label).fontWeight(.medium); Text(r.blurb).font(.callout).foregroundStyle(.secondary) }
                            Spacer()
                        }.padding(.vertical, 8).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Hairline()
                }
            }
        }
    }

    private var budget: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("How much distraction is fine?", "Allow yourself some. We keep count and tell you when it is up.")
            Form {
                LabeledContent("Weekdays") { Stepper("\(model.settings.weekdayBudgetMin) min", value: model.binding(\.weekdayBudgetMin), in: 5...480, step: 5) }
                LabeledContent("Weekends") { Stepper("\(model.settings.weekendBudgetMin) min", value: model.binding(\.weekendBudgetMin), in: 5...480, step: 5) }
                Picker("Count it", selection: model.binding(\.scope)) { ForEach(BudgetScope.allCases) { Text($0.label).tag($0) } }
                DatePicker("Work hours start", selection: minute(\.workHours.startMinute), displayedComponents: .hourAndMinute)
                DatePicker("Work hours end", selection: minute(\.workHours.endMinute), displayedComponents: .hourAndMinute)
            }.formStyle(.grouped).scrollContentBackground(.hidden)
        }
    }

    private func minute(_ kp: WritableKeyPath<AppSettings, Int>) -> Binding<Date> {
        Binding(get: { model.dayCal.date(on: Date(), minuteOfDay: model.settings[keyPath: kp]) },
                set: { d in let c = Calendar.current.dateComponents([.hour, .minute], from: d); model.update { $0[keyPath: kp] = (c.hour ?? 0) * 60 + (c.minute ?? 0) } })
    }

    private var nudgeStyle: some View {
        VStack(alignment: .leading, spacing: 16) {
            title("How firmly should it nudge?", "Gentle is the default. You can change this whenever you like.")
            ForEach(NudgeLevel.allCases) { l in
                Button { model.update { $0.nudgeLevel = l } } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: model.settings.nudgeLevel == l ? "largecircle.fill.circle" : "circle").foregroundStyle(model.settings.nudgeLevel == l ? Color.accentColor : .secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l.label + (l.isPro ? " (Pro)" : "")).fontWeight(.medium)
                            Text(l.blurb).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Text("What a nudge looks like").font(.callout).foregroundStyle(.secondary).padding(.top, 6)
            NudgeBannerView(kind: .drift(minutesLeft: model.budget.remainingMinutes)).allowsHitTesting(false).scaleEffect(0.92, anchor: .topLeading)
        }
    }

    private var classify: some View {
        VStack(alignment: .leading, spacing: 14) {
            title("Do these look right?", "A first guess for ten common apps. Anything else starts as neutral.")
            VStack(spacing: 0) {
                ForEach(DefaultClassification.onboardingSuggestions, id: \.bundleID) { app in
                    let current = model.classifier.classify(bundleID: app.bundleID, host: nil).category
                    HStack(spacing: 10) {
                        AppIconView(bundleID: app.bundleID, host: nil, name: app.name, size: 22)
                        Text(app.name)
                        Spacer()
                        Picker("", selection: Binding(get: { current }, set: { c in model.setRule(ClassificationRule(kind: .app, pattern: app.bundleID, category: c), applyToHistory: false) })) {
                            ForEach(ActivityCategory.allCases.filter { $0 != .offline }) { Label($0.label, systemImage: $0.symbol).tag($0) }
                        }.labelsHidden().frame(width: 150)
                    }.padding(.vertical, 3)
                    Hairline()
                }
            }
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("Notifications and websites", "Both are optional. Each one asks macOS only when you press its button.")
            VStack(alignment: .leading, spacing: 6) {
                Text("Notifications").fontWeight(.semibold)
                Text("Used for budget alerts at 50%, 80% and 100%, and when a block ends.").foregroundStyle(.secondary)
                HStack { Button("Allow notifications") { Task { let ok = await model.notifier.requestAuthorization(); notifResult = ok ? "Notifications are on." : "Notifications are off. You can change this in System Settings." } }.buttonStyle(.glass)
                    if let notifResult { Text(notifResult).font(.callout).foregroundStyle(.secondary) } }
            }
            Hairline()
            VStack(alignment: .leading, spacing: 6) {
                Text("Website tracking").fontWeight(.semibold)
                Text("Reads only the host of the tab in front, such as youtube.com, never the page. macOS asks once for each browser. This is a Pro feature, and turning it on starts the 14-day trial.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Toggle("Track websites", isOn: Binding(get: { model.settings.websiteTracking }, set: { on in if on { model.startTrial() }; model.update { $0.websiteTracking = on } }))
            }
        }
    }

    private var plan: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("Plan from what you already have", "Calendar finds free stretches. Reminders names the task to return to. Both are read-only, off until you turn them on, and titles are never stored.")
            HStack {
                VStack(alignment: .leading) { Text("Calendar").fontWeight(.semibold); Text(model.settings.calendarEnabled ? "Connected" : "Not connected").foregroundStyle(.secondary) }
                Spacer()
                Button("Connect Calendar") { model.startTrialIfFirstProUse(); Task { await model.connectCalendar() } }.buttonStyle(.glass).disabled(model.settings.calendarEnabled)
            }
            Hairline()
            HStack {
                VStack(alignment: .leading) { Text("Reminders").fontWeight(.semibold); Text(model.settings.remindersEnabled ? "Connected" : "Not connected").foregroundStyle(.secondary) }
                Spacer()
                Button("Connect Reminders") { model.startTrialIfFirstProUse(); Task { await model.connectReminders() } }.buttonStyle(.glass).disabled(model.settings.remindersEnabled)
            }
            Hairline()
            Text("Skip this and everything else works the same. Turning on the plan starts the 14-day Pro trial.").font(.callout).foregroundStyle(.secondary)
        }
    }

    private var companion: some View {
        VStack(alignment: .leading, spacing: 18) {
            title("Pick a companion, or none", "A small character that walks a journey as you do real work. It is part of Pro and can be turned off any time.")
            HStack(spacing: 18) {
                ForEach(CompanionCharacter.allCases) { c in
                    Button { pick(c) } label: {
                        VStack(spacing: 8) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xEFEAE0)).frame(width: 110, height: 90)
                                if c == .none { Image(systemName: "xmark").foregroundStyle(.secondary) } else { CompanionView(character: c, state: .calm, name: c.label, width: 64) }
                            }
                            .overlay { if model.settings.companion == c { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2).padding(-3) } }
                            Text(c.label)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            .padding(.top, 6)
            Text("Rewards come only from real work. No sad faces, no streak alarms.").font(.callout).foregroundStyle(.secondary)
        }
    }

    private func pick(_ c: CompanionCharacter) {
        model.update { s in
            s.companion = c
            s.companionName = c == .none ? s.companionName : c.label
            if c != .none { s.playfulEnabled = true } else { s.playfulEnabled = false }
        }
        if c != .none { model.startTrial() }
    }
}

struct VerifySheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How to verify this").font(.title3.weight(.semibold))
            Text("Open Activity Monitor, choose the Network tab and look for Focus Budget while you use your Mac. It sends no data about you. The app has no account and no analytics, and the Mac App Store build declares no network access at all.")
                .fixedSize(horizontal: false, vertical: true)
            Text("A network monitor such as Little Snitch shows the same thing.").foregroundStyle(.secondary)
            HStack { Spacer(); Button("Done") { dismiss() }.keyboardShortcut(.defaultAction) }
        }.padding(22).frame(width: 440)
    }
}

enum AppIcon {
    /// The budget capsule, about two-thirds filled (guideline 6).
    static func capsuleImage(width: CGFloat, height: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: width, height: height), flipped: false) { r in
            let track = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 3), xRadius: (height - 6) / 2, yRadius: (height - 6) / 2)
            NSColor(white: 0.24, alpha: 0.14).setFill(); track.fill()
            let fillRect = NSRect(x: 1, y: 3, width: (width - 2) * 0.66, height: height - 6)
            NSColor(srgbRed: 0x2A/255, green: 0x78/255, blue: 0xD6/255, alpha: 1).setFill()
            NSBezierPath(roundedRect: fillRect, xRadius: (height - 6) / 2, yRadius: (height - 6) / 2).fill()
            return true
        }
    }
}
