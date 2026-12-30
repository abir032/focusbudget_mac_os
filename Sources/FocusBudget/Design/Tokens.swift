import SwiftUI
import AppKit
import CoreText
import FBCore

// Design tokens 0.11 (UI guideline section 5). Paper and ink. One live colour marks what is live or chosen.

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    static func fb(light: Color, dark: Color) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(dark) : NSColor(light)
        })
    }
    static func fb(_ light: UInt32, _ dark: UInt32) -> Color { fb(light: Color(hex: light), dark: Color(hex: dark)) }
}

enum FB {
    enum Ink {
        static let paper = Color.fb(0xF3F1EC, 0x141414)
        static let paperRaised = Color.fb(0xFFFFFF, 0x1E1E1E)
        static let paperSunk = Color.fb(0xE9E5DC, 0x0E0E0E)
        static let ink = Color.fb(0x0E0E0E, 0xEDEAE3)
        static let ink2 = Color.fb(0x6B6B6B, 0x9A968F)
        static let stone = Color.fb(0x8F8A81, 0x6E6A64)
        static let rule = Color.fb(0xE2DED6, 0x2C2C2C)
        /// The empty part of a tape. Sunk paper is darker than the sheet in dark mode, so the tape uses raised paper there.
        static let tape = Color.fb(0xE9E5DC, 0x1E1E1E)
        /// The grey pill of a chosen choice that is not the live thing.
        static let press = Color.fb(light: Color(hex: 0x0E0E0E, opacity: 0.07), dark: Color(hex: 0xFFFFFF, opacity: 0.10))
        /// The chosen part of a segmented control, on `tape`.
        static let segment = Color.fb(light: .white, dark: Color(hex: 0xFFFFFF, opacity: 0.16))
        static let edge = Color.fb(light: Color(hex: 0x0E0E0E, opacity: 0.10), dark: Color(hex: 0xFFFFFF, opacity: 0.10))
    }

    enum Motion {
        static let snap = Animation.spring(response: 0.3, dampingFraction: 0.85)
        static let glide = Animation.spring(response: 0.5, dampingFraction: 0.9)
        static let land = Animation.spring(response: 0.5, dampingFraction: 0.55)
        static let lift = Animation.easeOut(duration: 0.15)
    }

    enum Space {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24
    }

    enum Radius {
        static let sheet: CGFloat = 19, scene: CGFloat = 14, tag: CGFloat = 12
    }
}

// MARK: - Live colour

/// `mark` is for needles, rings and pills on paper. `fill` sits behind `onFill` text and passes 4.5:1.
struct LiveColour: Equatable {
    var mark: Color
    var fill: Color
    var onFill: Color = .white

    init(mark: Color, fill: Color, onFill: Color = .white) { self.mark = mark; self.fill = fill; self.onFill = onFill }

    /// Yellow, orange and green are darker in light mode so a mark keeps 3:1 on paper.
    init(_ choice: LiveColourChoice) {
        switch choice {
        case .red: self.init(mark: .fb(0xE8202C, 0xFF3B47), fill: Color(hex: 0xD91C28))
        case .system: self.init(mark: Color(nsColor: .controlAccentColor), fill: Color(nsColor: .controlAccentColor))
        case .blue: self.init(mark: .fb(0x0A6CDB, 0x4A9BFF), fill: Color(hex: 0x0A62C9))
        case .purple: self.init(mark: .fb(0x8A3FC4, 0xB57BEA), fill: Color(hex: 0x7E36B6))
        case .pink: self.init(mark: .fb(0xD6307F, 0xFF6FB0), fill: Color(hex: 0xC42571))
        case .orange: self.init(mark: .fb(0xC25A00, 0xFF9A3D), fill: Color(hex: 0xB35200))
        case .yellow: self.init(mark: .fb(0x8F6B00, 0xF2C230), fill: Color(hex: 0x806000))
        case .green: self.init(mark: .fb(0x1E8040, 0x4CC46F), fill: Color(hex: 0x1B7439))
        case .graphite: self.init(mark: .fb(0x6B6B6B, 0xA0A0A0), fill: Color(hex: 0x5C5C5C))
        case .ink: self.init(mark: FB.Ink.ink, fill: FB.Ink.ink, onFill: FB.Ink.paper)
        }
    }
}

extension EnvironmentValues {
    @Entry var live = LiveColour(.red)
    @Entry var room = Room.wide
}

// MARK: - Hero numerals

/// Big Shoulders Display 900 ships with the app (SIL Open Font License, licence beside the file). Digits only.
enum HeroFont {
    /// The web font file names itself "Thin", but its outlines are the 900 weight.
    private static let name = "BigShouldersDisplay-Thin"
    private static let loaded: Bool = {
        guard let url = AppResource.url("Fonts/big-shoulders-display-900.woff2") else { return false }
        return CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()
    static func font(_ size: CGFloat) -> Font {
        loaded ? .custom(name, fixedSize: size) : .system(size: size * 0.86, weight: .black).width(.compressed)
    }
}

/// Files in Contents/Resources of the app, or in the package bundle beside a bare `swift run` binary.
enum AppResource {
    static func url(_ path: String) -> URL? {
        let beside = Bundle.main.bundleURL.appendingPathComponent("FocusBudget_FocusBudget.bundle")
        return [Bundle.main.resourceURL, beside, beside.appendingPathComponent("Contents/Resources")]
            .compactMap { $0?.appendingPathComponent(path) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }
}

/// A numeral set tight to its cap height, so it can stand on a baseline beside text.
struct HeroNumber: View {
    let text: String
    var size: CGFloat = 96
    init(_ text: String, size: CGFloat = 96) { self.text = text; self.size = size }
    init(_ value: Int, size: CGFloat = 96) { self.init("\(value)", size: size) }
    var body: some View {
        Text(text).font(HeroFont.font(size)).kerning(-0.01 * size).lineLimit(1).fixedSize()
            .contentTransition(.numericText())
            .padding(.top, -0.184 * size).padding(.bottom, -0.216 * size)
    }
}
