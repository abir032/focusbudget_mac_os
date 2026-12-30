import SwiftUI
import AppKit
import FBCore

// The field above the character (spec CH15, guideline 1C.3b). What is typed lives here and is gone when it closes.

@MainActor @Observable
final class CommandState {
    var text = "" { didSet { if text != oldValue { look() } } }
    private(set) var rows: [CommandRow] = []
    var chosen = 0
    @ObservationIgnored private var mouse = NSEvent.mouseLocation
    @ObservationIgnored private let model: AppModel
    init(model: AppModel) { self.model = model; look() }
    private func look() { rows = model.commandRows(text); chosen = 0 }
    func move(_ by: Int) { if !rows.isEmpty { chosen = (chosen + by + rows.count) % rows.count } }
    /// Only a mouse that moves chooses. One that happens to lie there does not, so Return runs the first row.
    func pointed(at i: Int) { if NSEvent.mouseLocation != mouse { mouse = NSEvent.mouseLocation; chosen = i } }
    var row: CommandRow? { rows.indices.contains(chosen) ? rows[chosen] : nil }
}

struct CommandField: View {
    @Bindable var state: CommandState
    var run: (CommandRow) -> Void
    @FocusState private var focused: Bool
    static let width: CGFloat = 324, margin: CGFloat = 12
    /// Room for five rows. What is not drawn lets clicks through.
    static let size = NSSize(width: width + margin * 2, height: 42 + 5 * 34 + 30 + margin * 2)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Tell me what to do", text: $state.text)
                .textFieldStyle(.plain).focused($focused).font(.system(size: 14))
                .padding(.horizontal, 13).frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(FB.Ink.paperRaised))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(focused ? FB.Ink.ink : FB.Ink.edge, lineWidth: focused ? 1.5 : 1))
                .accessibilityLabel("Tell the character what to do").accessibilityValue(state.text).accessibilityHint(state.row.map { "Return: \($0.title). \($0.detail)" } ?? "")
            if state.rows.isEmpty {
                Text(state.text.trimmingCharacters(in: .whitespaces).count < 2 ? "Keep typing" : CommandParser.example)
                    .foregroundStyle(FB.Ink.ink2).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(state.rows.enumerated()), id: \.offset) { i, r in
                        Button { run(r) } label: {
                            HStack(spacing: 12) {
                                Text(r.title).fontWeight(.medium).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                                Text(r.detail).font(.system(size: 12)).foregroundStyle(FB.Ink.ink2).monospacedDigit().fixedSize()
                            }
                            .padding(.horizontal, 12).frame(height: 34)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(i == state.chosen ? FB.Ink.ink.opacity(0.08) : .clear)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).onContinuousHover { if case .active = $0 { state.pointed(at: i) } }.accessibilityAddTraits(i == state.chosen ? .isSelected : [])
                    }
                }
            }
        }
        .font(.system(size: 13)).foregroundStyle(FB.Ink.ink)
        .padding(8).frame(width: Self.width).glassEffect(.regular, in: .rect(cornerRadius: 20))
        .padding(Self.margin).frame(width: Self.size.width, height: Self.size.height, alignment: .bottom)
        .task { focused = true }
    }
}

/// Takes the keyboard while the app in front stays in front.
final class KeyPanel: NSPanel {
    var onKey: ((UInt16) -> Bool)?
    override var canBecomeKey: Bool { true }
    override func sendEvent(_ e: NSEvent) {
        // A Return that ends the word being composed belongs to the input method.
        if e.type == .keyDown, (firstResponder as? NSTextView)?.hasMarkedText() != true, onKey?(e.keyCode) == true { return }
        super.sendEvent(e)
    }
}

/// Beside the feet while something runs (CH17).
struct TimeLabel: View {
    @Environment(AppModel.self) private var model
    var onLeft: Bool
    static let size = NSSize(width: 190, height: 26)
    var body: some View {
        HStack {
            if let r = model.runningNow {
                HStack(spacing: 7) { Text(r.name).lineLimit(1); Text(FBFormat.countdown(r.seconds)).monospacedDigit().fixedSize() }
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(FB.Ink.paper)
                    .padding(.horizontal, 11).frame(height: 26).background(Capsule().fill(FB.Ink.ink))
                    .accessibilityElement(children: .combine)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: onLeft ? .trailing : .leading)
    }
}
