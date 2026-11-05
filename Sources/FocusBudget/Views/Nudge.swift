import SwiftUI
import AppKit
import FBCore

// MARK: - Nudge banner and reminder card (UI guideline 9.2). No purchase or trial text ever appears here (P1).

struct NudgeBannerView: View {
    @Environment(AppModel.self) private var model
    let kind: NudgeKind

    private var title: String {
        switch kind {
        case .drift(let m): Copy.drift(tone: model.settings.tone, minutes: m)
        case .meeting(let t, let m): "Drifting? Your \(t) starts in \(m) min."
        case .cap(let item, let m): "\(Insights.prettyName(item)) passed its \(m) minute cap."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(FB.Status.warningText).accessibilityHidden(true)
                Text(title).fontWeight(.semibold).frame(maxWidth: .infinity, alignment: .leading)
                Button { model.presenter?.hideAll() } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).frame(width: 28, height: 28).contentShape(Rectangle())
                    .accessibilityLabel("Dismiss")
            }
            HStack(spacing: 8) {
                Button("Back to work") { model.backToWork() }.buttonStyle(.glassProminent).controlSize(.regular)
                Menu("This is work") {
                    Button("For 15 minutes") { model.treatAsWork(minutes: 15) }
                    Button("For 1 hour") { model.treatAsWork(minutes: 60) }
                    Button("For today") { model.treatAsWork(minutes: nil) }
                }.buttonStyle(.glass).menuIndicator(.hidden).fixedSize()
                if case .meeting = kind {} else {
                    Button("Snooze 10 min") { model.snoozeNudges() }.buttonStyle(.plain).foregroundStyle(Color.accentColor).fontWeight(.medium)
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .frame(width: 340, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }
}

struct ReminderCardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(FB.Status.exceeded).accessibilityHidden(true)
                Text("Budget used up").font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity, alignment: .leading)
                Button { model.dismissCard() } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).frame(width: 28, height: 28).contentShape(Rectangle())
                    .accessibilityLabel("Dismiss")
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("You've used \(model.budget.usedMinutes) of \(model.budget.budgetMinutes) minutes today. Time to get back to work.")
                    .fixedSize(horizontal: false, vertical: true)
                BudgetCapsule(state: model.budget, height: 8, showTick: false).padding(.top, 12)
                Text("Over by \(FBFormat.short(model.budget.overBySec)). 5 more minutes: \(model.extensionsLeft) left today.")
                    .font(.callout).foregroundStyle(.secondary).padding(.top, 6)
                if let task = model.currentTask, model.planActive {
                    Text("Now: \(task.title)").fontWeight(.medium).lineLimit(1).padding(.top, 10)
                }
            }
            HStack(spacing: 8) {
                Button("Back to work") { model.backToWork() }.buttonStyle(.glassProminent).controlSize(.large)
                Button("5 more min") { model.fiveMoreMinutes() }.buttonStyle(.glass).controlSize(.large).disabled(model.extensionsLeft == 0)
                Button("I'm working") { model.treatAsWork(minutes: 60) }.buttonStyle(.glass).controlSize(.large)
            }
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 20)
        .frame(width: 360, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }
}

enum Copy {
    static func drift(tone: TonePreset, minutes: Int) -> String {
        switch tone {
        case .neutral: "Drifting? \(minutes) min of budget left."
        case .friendly: "A little drift? You still have \(minutes) min of budget."
        case .direct: "Off task. \(minutes) min of budget left."
        }
    }
}

/// Borderless, non-activating panel near the menu bar. It never takes keyboard focus (spec 6.1).
@MainActor
final class NudgePanelController: NSObject, NudgePresenter {
    private unowned let model: AppModel
    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    init(model: AppModel) { self.model = model }

    func showBanner(_ kind: NudgeKind, itemKey: String) {
        present(NudgeBannerView(kind: kind).environment(model), announce: "Drifting", autoDismiss: 8)
    }

    func showReminderCard() {
        present(ReminderCardView().environment(model), announce: "Budget used up", autoDismiss: nil)
    }

    func hideAll() {
        dismissTask?.cancel()
        guard let p = panel else { return }
        panel = nil
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            p.orderOut(nil)
        } else {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.15; p.animator().alphaValue = 0 }, completionHandler: { p.orderOut(nil) })
        }
    }

    private func present<V: View>(_ view: V, announce: String, autoDismiss: TimeInterval?) {
        hideAll()
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)
        let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = host
        p.isFloatingPanel = true
        p.level = .statusBar
        p.hidesOnDeactivate = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.becomesKeyOnlyIfNeeded = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.setAccessibilityLabel(announce)
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.maxX - size.width - 12, y: f.maxY - size.height - 8))
        }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        p.alphaValue = 0
        p.orderFrontRegardless()
        if !reduce {
            // Fade plus an 8 pt slide (guideline 7); Reduce Motion gets the fade only.
            var o = p.frame.origin; o.y += 8; p.setFrameOrigin(o)
            o.y -= 8
            NSAnimationContext.runAnimationGroup { $0.duration = 0.2; p.animator().alphaValue = 1; p.animator().setFrame(NSRect(origin: o, size: size), display: true) }
        } else {
            NSAnimationContext.runAnimationGroup { $0.duration = 0.2; p.animator().alphaValue = 1 }
        }
        NSAccessibility.post(element: p, notification: .announcementRequested, userInfo: [.announcement: announce])
        panel = p
        if let autoDismiss {
            dismissTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(autoDismiss))
                if !Task.isCancelled { self?.hideAll() }
            }
        }
    }
}
