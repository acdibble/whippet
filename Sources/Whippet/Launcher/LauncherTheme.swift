import AppKit
import Observation
import SwiftUI

/// How the launcher panel and its toasts look: their background, text, font, and the search bar's prompt and caret.
/// Whippet comes with the themes in `all`, and Settings › General picks one.
struct LauncherTheme: Identifiable, Hashable, Sendable {
    /// The text colours for one appearance.
    struct Palette: Sendable {
        /// Nil for the system's, which stays vibrant over the material.
        var text: NSColor?
        /// Hints, key caps and subtitles. A fixed colour, since hierarchical `.secondary` turns vibrant over the
        /// material and washes out.
        var secondaryText: NSColor
        /// An empty field's placeholder, dimmer than secondary text. Nil for the system's.
        var placeholder: NSColor?
    }

    enum Background: Sendable {
        /// Liquid Glass in Light mode on macOS 26, and a blurred material otherwise; see `PanelBackground`.
        case material
        /// An opaque fill with a hairline border.
        case solid(fill: NSColor, border: NSColor)
    }

    enum Caret: Sendable {
        case system
        /// A blinking block over the character after it, which is drawn in `text`, as a terminal draws its cursor.
        case block(fill: NSColor, text: NSColor)
    }

    let id: String
    let title: LocalizedStringResource
    /// The appearance the panel always takes, whatever Whippet's own, or nil to follow it.
    var appearance: NSAppearance.Name?
    var background: Background
    var cornerRadius: CGFloat
    var fontDesign: Font.Design
    /// Multiplies the launcher's font sizes, for designs that look bigger than the system font at the same size.
    var fontScale: CGFloat = 1
    var dark: Palette
    var light: Palette
    /// A symbol before the search field, such as a shell's `❯`.
    var prompt: (symbol: String, color: NSColor)?
    var caret: Caret

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    func palette(_ colorScheme: ColorScheme) -> Palette {
        colorScheme == .dark ? dark : light
    }

    /// The system's look, with text brighter than the label colour in Dark mode, where it looked dim over the material.
    static let standard = LauncherTheme(
        id: "standard",
        title: "Standard",
        background: .material,
        cornerRadius: 14,
        fontDesign: .default,
        dark: Palette(
            text: NSColor(hex: 0xe8e9eb), secondaryText: NSColor(hex: 0xd2d4d9), placeholder: NSColor(hex: 0xa9adb3)),
        // About the opacity `.primary.opacity(0.6)` gives.
        light: Palette(text: nil, secondaryText: .black.withAlphaComponent(0.5)),
        caret: .system)

    /// A dark terminal: an opaque graphite background, monospaced text, a green `❯` prompt and a block caret to match.
    static let terminal: LauncherTheme = {
        let text = NSColor(hex: 0xe8e9eb)
        let background = NSColor(hex: 0x131619)
        // The classic phosphor green.
        let green = NSColor(hex: 0x33ff33)
        let palette = Palette(
            text: text, secondaryText: NSColor(hex: 0xd2d4d9), placeholder: NSColor(hex: 0xa9adb3))
        return LauncherTheme(
            id: "terminal",
            title: "Terminal",
            appearance: .darkAqua,
            background: .solid(fill: background, border: NSColor(hex: 0x2c3036)),
            cornerRadius: 10,
            fontDesign: .monospaced,
            // Monospaced letters are wider than the system font's, so the same sizes read large.
            fontScale: 0.88,
            dark: palette,
            light: palette,
            prompt: ("❯", green),
            caret: .block(fill: green, text: background))
    }()

    static let all = [standard, terminal]
}

/// The theme chosen in Settings › General. Views read it through `shared`, so they redraw when it changes.
@MainActor
@Observable
final class LauncherThemes {
    static let shared = LauncherThemes()
    static let currentKey = "launcherTheme"

    var current: LauncherTheme {
        didSet { defaults.set(current.id, forKey: Self.currentKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let id = defaults.string(forKey: Self.currentKey)
        current = LauncherTheme.all.first { $0.id == id } ?? .standard
    }

    /// The appearance a panel showing the theme takes, set as it opens.
    var appearance: NSAppearance? {
        current.appearance.flatMap(NSAppearance.init(named:))
    }
}

extension Color {
    /// The theme's secondary text in the appearance it's drawn in. The theme is read here rather than as it's drawn,
    /// so a view using it redraws when the theme changes.
    @MainActor
    static var launcherSecondary: Color {
        let theme = LauncherThemes.shared.current
        return Color(
            nsColor: NSColor(name: nil) { appearance in
                theme.palette(appearance.isDark ? .dark : .light).secondaryText
            })
    }

    /// The theme's placeholder in the appearance it's drawn in, or nil where it keeps the system's in both.
    @MainActor
    static var launcherPlaceholder: Color? {
        let theme = LauncherThemes.shared.current
        guard theme.dark.placeholder != nil || theme.light.placeholder != nil else { return nil }
        return Color(
            nsColor: NSColor(name: nil) { appearance in
                theme.palette(appearance.isDark ? .dark : .light).placeholder ?? .placeholderTextColor
            })
    }

    /// Glass also takes on what's behind it, so over a white page it turned light even in Dark mode. A tint of the
    /// window background keeps the panel and toasts following the appearance.
    static let launcherGlassTint = Color(nsColor: .windowBackgroundColor).opacity(0.8)
    /// Darkens the material behind the panel and toasts in Dark mode, enough to keep light text readable over a bright
    /// page without turning them a flat, heavy grey.
    static let launcherDarkWash = Color.black.opacity(0.25)
}

extension Font {
    /// The system font at a size scaled by the theme, for text in the launcher. With no design of its own, it takes the
    /// theme's from the environment.
    @MainActor
    static func launcher(size: CGFloat, weight: Font.Weight? = nil, design: Font.Design? = nil) -> Font {
        .system(size: size * LauncherThemes.shared.current.fontScale, weight: weight, design: design)
    }
}

extension NSColor {
    /// An opaque sRGB colour from its hex code, such as `0x131619`.
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.darkAqua, .aqua]) == .darkAqua }
}

extension View {
    /// The theme's text colour and font. The colour is the foreground style, so `.primary` and `.secondary` inside
    /// follow it, and the font design reaches every system font that doesn't name its own.
    func launcherTheme() -> some View {
        modifier(LauncherThemeText())
    }
}

private struct LauncherThemeText: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let theme = LauncherThemes.shared.current
        // Always the same modifiers, so changing theme doesn't rebuild the panel and lose its state.
        content
            .foregroundStyle(
                theme.palette(colorScheme).text.map { AnyShapeStyle(Color(nsColor: $0)) } ?? AnyShapeStyle(.primary)
            )
            .fontDesign(theme.fontDesign)
    }
}
