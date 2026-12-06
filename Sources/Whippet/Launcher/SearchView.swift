import AppKit
import KeyboardShortcuts
import SwiftUI
import WhippetCore

/// The launcher shell: the search bar, what's under it while the panel is collapsed, and the top screen's content. The
/// search field stays mounted across screens so it keeps keyboard focus when switching between them.
struct SearchView: View {
    @Bindable var model: LauncherModel
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case search
        case input(Int)
    }

    var body: some View {
        let screen = model.activeScreen
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if !model.isRoot {
                    Button(action: model.back) {
                        Image(systemName: "chevron.left")
                            .font(.launcher(size: 15, weight: .semibold))
                            .foregroundStyle(Color.launcherSecondary)
                    }
                    .launcherButtonStyle()
                }

                if let input = model.input {
                    Text("\(input.label) ›")
                        .font(.launcher(size: 15, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                        .fixedSize()
                    ForEach(Array(input.fields.enumerated()), id: \.offset) { index, field in
                        if model.inputValues.indices.contains(index) {
                            inputField(field, index: index)
                        }
                    }
                    if input.fields.allSatisfy(\.isNarrow) {
                        Spacer()
                    }
                } else {
                    switch screen.searchBar {
                    case .field(let placeholder):
                        if let prompt = LauncherThemes.shared.current.prompt {
                            Text(prompt.symbol)
                                .font(.launcher(size: 20, weight: .bold))
                                .foregroundStyle(Color(nsColor: prompt.color))
                        }
                        TextField(text: $model.query, prompt: Self.prompt(placeholder)) { Text(placeholder) }
                            .textFieldStyle(.plain)
                            .font(.launcher(size: 20))
                            .focused($focus, equals: .search)
                            .onSubmit { model.activate() }
                    case .title(let title, let isDimmed):
                        // A label, not a field, so plain keys reach the screen.
                        Text(title)
                            .font(.launcher(size: 20))
                            .foregroundStyle(isDimmed ? Color.launcherSecondary : .primary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let accessory = screen.accessory() {
                        accessory
                    }
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 56)

            if let banner = model.banner {
                Divider()
                BannerRow(item: banner)
            }

            // The bar and the footer keep their heights, and the content gets what's left between them, clipped to
            // it, so nothing a screen shows can push the footer out of the panel.
            if model.isExpanded {
                Group {
                    switch screen.content {
                    case .list: ResultsList()
                    case .custom(let view): view
                    }
                }
                .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
                .clipped()

                switch screen.footer {
                case .actions(let badge, let primaryKeys): ActionsFooter(badge: badge, primaryKeys: primaryKeys)
                case .custom(let view): view
                }
            }
        }
        .frame(width: LauncherPanel.contentSize.width)
        .frame(height: model.isExpanded ? LauncherPanel.contentSize.height : nil)
        .launcherTheme()
        .modifier(PanelBackground())
        .padding(LauncherPanel.shadowInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(model)
        .onAppear { focus = .search }
        // The field takes focus again as screens open and close and as text is asked for. It's new in this update, so
        // focusing it waits until it's in the window.
        .onChange(of: model.focusRevision) {
            DispatchQueue.main.async { focus = model.input != nil ? .input(0) : .search }
        }
    }

    /// A field's placeholder in the theme's colour, since the system's grey is too dim over the panel in Dark mode.
    private static func prompt(_ placeholder: String) -> Text {
        guard let color = Color.launcherPlaceholder else { return Text(placeholder) }
        return Text(placeholder).foregroundStyle(color)
    }

    @ViewBuilder
    private func inputField(_ field: InputRequest.Field, index: Int) -> some View {
        if field.isNarrow {
            TextField(text: $model.inputValues[index], prompt: Self.prompt(field.placeholder)) {
                Text(field.placeholder)
            }
            .textFieldStyle(.plain)
            .font(.launcher(size: 15))
            .frame(width: 64)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
            .focused($focus, equals: .input(index))
            .onSubmit { model.activate() }
        } else {
            TextField(text: $model.inputValues[index], prompt: Self.prompt(field.placeholder)) {
                Text(field.placeholder)
            }
            .textFieldStyle(.plain)
            .font(.launcher(size: 20))
            .focused($focus, equals: .input(index))
            .onSubmit { model.activate() }
        }
    }
}

/// A borderless button with a rounded highlight on hover and press.
struct LauncherButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverHighlight(isPressed: configuration.isPressed) {
            configuration.label
        }
    }
}

extension ButtonStyle where Self == LauncherButtonStyle {
    static var launcher: LauncherButtonStyle { LauncherButtonStyle() }
}

extension View {
    /// Glass buttons on macOS 26, which sit naturally on the panel's glass, and highlight-on-hover buttons before it.
    @ViewBuilder
    func launcherButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.launcher)
        }
    }
}

struct HoverHighlight<Label: View>: View {
    let isPressed: Bool
    @ViewBuilder let label: Label
    @State private var isHovered = false

    var body: some View {
        label
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(highlightOpacity), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(RoundedRectangle(cornerRadius: 6))
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.1), value: isHovered)
    }

    private var highlightOpacity: Double {
        if isPressed { return 0.16 }
        if isHovered { return 0.08 }
        return 0
    }
}

/// The theme's background. Standard uses Liquid Glass on macOS 26, which refracts what's behind the panel and draws
/// its own depth, and a mostly opaque material with a shadow before it.
private struct PanelBackground: ViewModifier {
    /// Whippet's own appearance, read outside the glass.
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let theme = LauncherThemes.shared.current
        let shape = RoundedRectangle(cornerRadius: theme.cornerRadius)
        // Glass lightens toward what's behind it, so in Dark mode it turned mid grey over a bright page and light text
        // lost its contrast. Dark mode uses a blurred material with a dark wash instead, which stays dark whatever is
        // behind the panel; Light mode keeps the glass.
        if case .solid(let fill, let border) = theme.background {
            content
                .background {
                    shape
                        .fill(Color(nsColor: fill))
                        .overlay(shape.strokeBorder(Color(nsColor: border)))
                }
                .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
        } else if #available(macOS 26, *), colorScheme == .light {
            content.glassEffect(.regular.tint(.launcherGlassTint), in: shape)
        } else if colorScheme == .dark {
            content
                .background {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(shape.fill(Color.launcherDarkWash))
                        .overlay(shape.strokeBorder(Color.white.opacity(0.12)))
                }
                .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        } else {
            content
                .background {
                    shape
                        .fill(.regularMaterial)
                        .overlay(shape.fill(Color(nsColor: .windowBackgroundColor).opacity(0.75)))
                }
                .shadow(color: .black.opacity(0.3), radius: 20, y: 8)
        }
    }
}

/// A result's global hotkey, drawn like the footer's key caps but sized to fit the whole shortcut.
struct HotkeyLabel: View {
    let shortcut: KeyboardShortcuts.Shortcut

    var body: some View {
        // Kept left to right, so the modifiers stay before the key in right-to-left languages.
        Text(shortcut.description.leftToRightIsolated)
            .font(.launcher(size: 11, weight: .semibold))
            .foregroundStyle(Color.launcherSecondary)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.launcherSecondary.opacity(0.5)))
    }
}

/// Marks commands and settings only CloudKit Admin accounts can see.
struct AdminBadge: View {
    var body: some View {
        Text("Admin")
            .font(.launcher(size: 11, weight: .semibold))
            .foregroundStyle(.orange)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(.orange.opacity(0.15), in: Capsule())
    }
}
