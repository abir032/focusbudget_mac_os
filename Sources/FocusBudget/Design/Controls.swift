import SwiftUI
import FBCore

// Controls on paper. Floating controls use system glass; everything printed on the sheet is ink.

/// The one main action of a view: solid ink.
struct InkButtonStyle: ButtonStyle {
    var height: CGFloat = 34
    var wide = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold)).lineLimit(1)
            .padding(.horizontal, 16).frame(maxWidth: wide ? .infinity : nil).frame(height: height)
            .foregroundStyle(FB.Ink.paper)
            .background(Capsule().fill(FB.Ink.ink))
            .contentShape(Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.35)
    }
}

/// A second action: outline only.
struct OutlineButtonStyle: ButtonStyle {
    var height: CGFloat = 32
    var wide = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold)).lineLimit(1)
            .padding(.horizontal, 15).frame(maxWidth: wide ? .infinity : nil).frame(height: height)
            .foregroundStyle(FB.Ink.ink)
            .background(Capsule().fill(configuration.isPressed ? FB.Ink.press : .clear))
            .overlay(Capsule(style: .circular).strokeBorder(FB.Ink.stone, lineWidth: 1))
            .contentShape(Capsule())
            .opacity(enabled ? 1 : 0.4)
    }
}

/// White paper button with a hairline, for pairs of equal actions.
struct RaisedButtonStyle: ButtonStyle {
    var height: CGFloat = 34
    var wide = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .medium)).lineLimit(1)
            .padding(.horizontal, 14).frame(maxWidth: wide ? .infinity : nil).frame(height: height)
            .foregroundStyle(FB.Ink.ink)
            .background(Capsule().fill(FB.Ink.paperRaised))
            .overlay { Capsule().fill(configuration.isPressed ? FB.Ink.press : .clear) }
            .overlay(Capsule(style: .circular).strokeBorder(FB.Ink.edge, lineWidth: 1))
            .contentShape(Capsule())
            .opacity(enabled ? 1 : 0.45)
    }
}

/// Underlined words.
struct LinkButtonStyle: ButtonStyle {
    var quiet = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.underline(true, color: quiet ? FB.Ink.stone : FB.Ink.ink)
            .foregroundStyle(quiet ? FB.Ink.ink2 : FB.Ink.ink)
            .opacity(configuration.isPressed ? 0.6 : 1).contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == InkButtonStyle {
    static var ink: InkButtonStyle { InkButtonStyle() }
    static func ink(height: CGFloat = 34, wide: Bool = false) -> InkButtonStyle { InkButtonStyle(height: height, wide: wide) }
}
extension ButtonStyle where Self == OutlineButtonStyle {
    static var outline: OutlineButtonStyle { OutlineButtonStyle() }
    static func outline(height: CGFloat = 32, wide: Bool = false) -> OutlineButtonStyle { OutlineButtonStyle(height: height, wide: wide) }
}
extension ButtonStyle where Self == RaisedButtonStyle {
    static var raised: RaisedButtonStyle { RaisedButtonStyle() }
    static func raised(height: CGFloat = 34, wide: Bool = false) -> RaisedButtonStyle { RaisedButtonStyle(height: height, wide: wide) }
}
extension ButtonStyle where Self == LinkButtonStyle {
    static var inkLink: LinkButtonStyle { LinkButtonStyle() }
    static var quietLink: LinkButtonStyle { LinkButtonStyle(quiet: true) }
}

/// Ink when on, stone when off. The knob position says it too.
struct InkSwitchStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        Button { withAnimation(reduceMotion ? nil : FB.Motion.snap) { configuration.isOn.toggle() } } label: {
            HStack {
                configuration.label
                Capsule().fill(configuration.isOn ? FB.Ink.ink : FB.Ink.stone).frame(width: 38, height: 22)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) { Circle().fill(FB.Ink.paper).frame(width: 18, height: 18).padding(2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).opacity(enabled ? 1 : 0.45)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
extension ToggleStyle where Self == InkSwitchStyle { static var ink: InkSwitchStyle { InkSwitchStyle() } }

/// Pills in a glass capsule: Day, Week, Month.
struct PillPicker<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let title: (T) -> String
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { o in
                let on = o == selection
                Button { selection = o } label: {
                    Text(title(o)).fontWeight(on ? .semibold : .regular).foregroundStyle(on ? FB.Ink.ink : FB.Ink.ink2)
                        .padding(.horizontal, 14).frame(height: 26)
                        .background(Capsule().fill(on ? FB.Ink.press : .clear)).contentShape(Capsule())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .glassEffect(.regular, in: .capsule)
    }
}

/// The live row: one per view, filled with the live colour.
struct LiveRow: View {
    @Environment(\.live) private var live
    let label: String
    let value: String
    let selected: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack { Text(label); Spacer(); Text(value).fontWeight(.semibold).monospacedDigit() }
                .padding(.horizontal, 14).frame(height: 36)
                .foregroundStyle(selected ? live.onFill : FB.Ink.ink)
                .background(Capsule().fill(selected ? live.fill : .clear)).contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine).accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// The hero numeral with its unit and one quiet line.
struct Hero: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let number: String
    let title: String
    let detail: String
    var size: CGFloat = 96
    var body: some View {
        HStack(alignment: .bottom, spacing: size > 60 ? 14 : 10) {
            HeroNumber(number, size: size).animation(reduceMotion ? nil : FB.Motion.land, value: number)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: size > 60 ? 17 : 15, weight: .semibold))
                Text(detail).font(.system(size: 13)).foregroundStyle(FB.Ink.ink2)
            }
            .lineLimit(1).padding(.bottom, -2)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("\(number) \(title), \(detail)")
    }
}

/// Every chart offers its numbers as a table.
struct TableToggle: View {
    @Binding var on: Bool
    var body: some View {
        Button(on ? "Show as chart" : "Show as table") { on.toggle() }.buttonStyle(.quietLink).font(.system(size: 12))
    }
}

/// A plain table on paper: the first column leads, the rest are right aligned numbers.
struct PaperTable: View {
    let columns: [String]
    let rows: [[String]]
    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 0) {
            GridRow { ForEach(Array(columns.enumerated()), id: \.offset) { i, c in cell(c, i).foregroundStyle(FB.Ink.ink2) } }
            Hairline()
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                GridRow { ForEach(Array(r.enumerated()), id: \.offset) { i, c in cell(c, i).fontWeight(i == 0 ? .regular : .medium) } }
                Hairline()
            }
        }
        .monospacedDigit()
    }
    private func cell(_ s: String, _ i: Int) -> some View {
        Text(s).lineLimit(1).frame(height: 28).frame(maxWidth: .infinity, alignment: i == 0 ? .leading : .trailing).gridColumnAlignment(i == 0 ? .leading : .trailing)
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(FB.Ink.rule).frame(height: 1).gridCellUnsizedAxes(.horizontal).accessibilityHidden(true) }
}

/// Label and value with a hairline below.
struct FactRow: View {
    let label: String
    let value: String
    var category: ActivityCategory?
    var last = false
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                if let category { CategorySwatch(category: category) }
                Text(label); Spacer(minLength: 8); Text(value).fontWeight(.semibold).monospacedDigit()
            }.frame(height: 34)
            if !last { Hairline() }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Text field for searching, in glass.
struct SearchPill: View {
    @Binding var text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(FB.Ink.ink)
            TextField("Search", text: $text).textFieldStyle(.plain)
            if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(FB.Ink.ink2).accessibilityLabel("Clear search") }
        }
        .padding(.horizontal, 14).frame(width: 210, height: 34).glassEffect(.regular, in: .capsule)
    }
}
