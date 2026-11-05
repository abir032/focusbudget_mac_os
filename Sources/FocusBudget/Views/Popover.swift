import SwiftUI
import AppKit
import FBCore

/// Menu-bar popover (UI guideline 9.1). A five-second answer: score, mode, budget, today's totals.
struct PopoverView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var showCustomBlock = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let prompt = model.awayPrompt { AwayCard(prompt: prompt).padding(.top, 12) }
            scoreRow.padding(.top, 14)
            if model.isPaused { pausedRow.padding(.top, 14) }
            budgetBlock.padding(.top, 18)
            if let note = model.budgetNote { Text(note).font(.callout).foregroundStyle(.secondary).padding(.top, 4) }
            if let b = model.activeBlock { blockRow(b).padding(.top, 14) }
            if model.planActive, let task = model.currentTask { nowRow(task).padding(.top, 16) }
            totals.padding(.top, 18)
            if model.playfulOn && model.settings.companion != .none && !model.settings.reducePlayful { playfulStrip.padding(.top, 14) }
            if !model.newAppKeys.isEmpty { newApps.padding(.top, 12) }
            Spacer(minLength: 16)
            actions
        }
        .padding(16)
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
        .task { model.refreshAuthorization() }
    }

    // MARK: Parts

    private var header: some View {
        HStack {
            Text("Focus Budget").font(.system(size: 15, weight: .semibold))
            Spacer()
            Button { NSApp.activate(ignoringOtherApps: true); openSettings() } label: { Image(systemName: "gearshape") }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Settings").accessibilityLabel("Settings")
        }
    }

    private var scoreRow: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Focus Score").foregroundStyle(.secondary)
                if let s = model.summary.focusScore {
                    Text("\(s)").font(.hero(56)).tracking(-1.5)
                } else {
                    Text("—").font(.hero(56)).foregroundStyle(.secondary)
                    Text("Not enough data yet").font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 10) {
                    Text("Productive Mode").fontWeight(.semibold)
                    Toggle("Productive Mode", isOn: model.binding(\.productiveMode)).toggleStyle(.switch).labelsHidden()
                }
                Text(modeCaption).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private var modeCaption: String {
        guard model.settings.productiveMode else { return "Off. Tracking only." }
        if model.settings.scope == .workHours { return "On until \(FBFormat.hhmm(model.workEnd))" }
        return "On"
    }

    private var pausedRow: some View {
        HStack {
            Image(systemName: "pause.circle").foregroundStyle(.secondary)
            Text(pausedText).foregroundStyle(.secondary)
            Spacer()
            Button("Resume") { model.resume() }.buttonStyle(.plain).foregroundStyle(Color.accentColor).fontWeight(.medium)
        }
    }

    private var pausedText: String {
        guard let p = model.pausedUntil else { return "Paused" }
        return p == .distantFuture ? "Paused until you resume" : "Paused until \(FBFormat.hhmm(p))"
    }

    private var budgetBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Distraction budget").foregroundStyle(.secondary)
            BudgetReadout(state: model.budget)
            BudgetCapsule(state: model.budget, height: 8).padding(.top, 6)
        }
    }

    private func blockRow(_ b: BlockInstance) -> some View {
        HStack(spacing: 10) {
            Image(systemName: b.symbol).foregroundStyle(FB.Data.offline).frame(width: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(b.name) block").fontWeight(.medium)
                Text(blockCaption(b)).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            Button("End") { model.endBlock() }.buttonStyle(.glass).controlSize(.small)
        }
    }

    private func blockCaption(_ b: BlockInstance) -> String {
        if let end = b.plannedEnd { return "\(FBFormat.short(max(0, end.timeIntervalSince(model.now)))) left" }
        return "Running for \(FBFormat.short(model.now.timeIntervalSince(b.start)))"
    }

    private func nowRow(_ task: ReminderItem) -> some View {
        HStack(spacing: 12) {
            Circle().strokeBorder(Color.secondary, lineWidth: 1.5).frame(width: 18, height: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Now").font(.callout).foregroundStyle(.secondary)
                Text(task.title).fontWeight(.medium).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 8)
            if let w = model.currentWindow {
                Text("Window ends \(FBFormat.hhmm(w.end))").font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var totals: some View {
        VStack(spacing: 0) {
            totalRow(.productive, "Productive", model.summary.productive)
            Hairline()
            totalRow(.distracting, "Distracting", model.summary.distracting)
            if model.summary.offline > 0 || model.summary.neutral == 0 {
                Hairline()
                totalRow(.offline, offlineLabel, model.summary.offline)
            }
        }
    }

    private var offlineLabel: String {
        let names = Set(model.liveSlices.filter { $0.category == .offline }.compactMap(\.blockName))
        return names.count == 1 ? "Offline, \(names.first!.lowercased()) block" : "Offline"
    }

    private func totalRow(_ c: ActivityCategory, _ label: String, _ seconds: TimeInterval) -> some View {
        HStack(spacing: 10) {
            CategorySwatch(category: c)
            Text(label)
            Spacer()
            Text(FBFormat.short(seconds)).fontWeight(.medium).monospacedDigit().accessibilityLabel(FBFormat.spoken(seconds))
        }
        .padding(.vertical, 6)
    }

    private var playfulStrip: some View {
        VStack(spacing: 0) {
            Hairline().padding(.bottom, 12)
            HStack(spacing: 12) {
                CompanionView(character: model.settings.companion, state: model.companionState,
                              equipped: Shop.items.filter { model.equipped($0.id) }, name: model.settings.companionName, width: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(model.coinsToday) coins today").fontWeight(.medium).monospacedDigit()
                    if let q = model.questProgress.first(where: { !$0.done }) {
                        Text("Quest: \(q.template.title.prefix(1).lowercased() + q.template.title.dropFirst())")
                            .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var newApps: some View {
        Button {
            model.openAppsRequest = true
            openDashboard()
        } label: {
            Text("\(model.newAppKeys.count) new \(model.newAppKeys.count == 1 ? "app" : "apps") to classify")
                .font(.callout).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
    }

    private var actions: some View {
        VStack(spacing: 12) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Menu {
                        ForEach(model.templates) { t in
                            Button { model.startBlock(t, minutes: t.defaultMin) } label: { Label("\(t.name), \(t.defaultMin) min", systemImage: t.symbol) }
                        }
                        Divider()
                        Button("Custom block…") { showCustomBlock = true }
                    } label: { Label("Start block", systemImage: "play.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass).controlSize(.large)
                        .popover(isPresented: $showCustomBlock, arrowEdge: .bottom) { CustomBlockForm(isPresented: $showCustomBlock) }

                    Menu {
                        Button("15 minutes") { model.pause(minutes: 15) }
                        Button("1 hour") { model.pause(minutes: 60) }
                        Button("Until tomorrow") { model.pauseUntilTomorrow() }
                        Button("Until I resume") { model.pauseUntilResumed() }
                    } label: { Label("Pause", systemImage: "pause.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(.glass).controlSize(.large)
                }
            }
            Button("Open dashboard") { openDashboard() }.buttonStyle(.plain).foregroundStyle(Color.accentColor).fontWeight(.medium)
        }
    }

    private func openDashboard() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "dashboard")
    }
}

struct CustomBlockForm: View {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool
    @State private var name = ""
    @State private var minutes = 45
    @State private var untilStopped = false
    @State private var counts: ActivityCategory = .offline

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Custom block").font(.headline)
            TextField("Name", text: $name).textFieldStyle(.roundedBorder)
            Toggle("Until I stop", isOn: $untilStopped)
            if !untilStopped { Stepper("\(minutes) min", value: $minutes, in: 5...480, step: 5) }
            Picker("Logs as", selection: $counts) {
                Text("Offline").tag(ActivityCategory.offline)
                Text("Productive").tag(ActivityCategory.productive)
            }.pickerStyle(.segmented)
            HStack {
                Spacer()
                Button("Cancel") { isPresented = false }
                Button("Start block") {
                    model.startCustomBlock(name: name, minutes: untilStopped ? nil : minutes, category: counts)
                    isPresented = false
                }.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(16).frame(width: 280)
    }
}

/// "You were away 2 h 5 m. What was it?" (K6)
struct AwayCard: View {
    @Environment(AppModel.self) private var model
    let prompt: AwayPrompt

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("You were away \(FBFormat.spoken(prompt.duration)). What was it?").fontWeight(.semibold)
            FlowChips {
                ForEach(["gym", "lunch", "meeting", "break"], id: \.self) { id in
                    if let t = model.templates.first(where: { $0.id == id }) {
                        Button(t.name) { model.labelAway(prompt, template: t, name: nil) }.buttonStyle(.glass).controlSize(.small)
                    }
                }
                Button("Other") { model.labelAway(prompt, template: nil, name: "Away") }.buttonStyle(.glass).controlSize(.small)
                Button("Discard") { model.discardAway() }.buttonStyle(.plain).foregroundStyle(.secondary).controlSize(.small)
            }
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }
}

/// Wrapping row of small controls.
struct FlowChips<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        HStack(spacing: 6) { content }.fixedSize(horizontal: false, vertical: true)
    }
}
