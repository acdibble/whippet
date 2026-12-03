import AppKit
import KeyboardShortcuts
import Observation
import WhippetCore

/// Whippet's own menu bar item, the whippet's head with a menu to open the launcher, Settings and the rest. It can be
/// hidden in Settings › General, which leaves the hotkey to open Whippet, and opening the app again from Finder to open
/// Settings. It's an AppKit status item rather than a SwiftUI `MenuBarExtra` for the reason `CaffeineStatusItem` gives.
@MainActor
@Observable
final class MenuBarIcon: NSObject, NSMenuDelegate {
    var isShown: Bool {
        didSet {
            defaults.set(isShown, forKey: Self.isShownKey)
            update()
        }
    }

    static let isShownKey = "showsMenuBarIcon"

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private weak var appDelegate: AppDelegate?
    @ObservationIgnored private var statusItem: NSStatusItem?
    @ObservationIgnored private var visibility: NSKeyValueObservation?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isShown = defaults.object(forKey: Self.isShownKey) as? Bool ?? true
        super.init()
    }

    /// Adds the item, if it's shown. Called once Whippet has launched, before the modules add theirs, so it stays on
    /// their right as it was when SwiftUI made it.
    func install(for appDelegate: AppDelegate) {
        self.appDelegate = appDelegate
        update()
    }

    private func update() {
        guard appDelegate != nil else { return }
        if !isShown {
            remove()
        } else if statusItem == nil {
            statusItem = makeStatusItem()
        }
    }

    private func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "Whippet"
        item.behavior = .removalAllowed
        // As with Caffeinate, an item ⌘-dragged out stays hidden when recreated unless made visible first.
        item.isVisible = true
        item.button?.image = WhippetIcon.menuBarImage
        item.button?.setAccessibilityLabel(String(localized: "Whippet"))
        let menu = NSMenu()
        menu.delegate = self
        // So Check for Updates… can be greyed out while a check is already running.
        menu.autoenablesItems = false
        item.menu = menu
        // ⌘-dragging the item out of the menu bar hides it, which turns the setting off too.
        visibility = item.observe(\.isVisible) { [weak self] item, _ in
            guard !item.isVisible else { return }
            Task { @MainActor in self?.isShown = false }
        }
        return item
    }

    private func remove() {
        visibility = nil
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
        statusItem = nil
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let appDelegate else { return }
        let open = item(String(localized: "Open Whippet"), symbol: "magnifyingglass") { [weak appDelegate] in
            appDelegate?.showPanel()
        }
        // Follows the hotkey set in Settings; the global hotkey itself opens the panel.
        open.setShortcut(for: .togglePanel)
        menu.addItem(open)
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "About Whippet"), symbol: "info.circle") { NSApp.showAboutPanel() })
        if appDelegate.moduleSettings.isEnabled(.checkForUpdates) {
            let updater = appDelegate.updater
            let check = item(String(localized: "Check for Updates…"), symbol: "arrow.down.circle") {
                updater.checkForUpdates()
            }
            check.isEnabled = updater.canCheckForUpdates
            menu.addItem(check)
        }
        let settings = item(String(localized: "Settings…"), symbol: "gearshape") { [weak appDelegate] in
            appDelegate?.showSettings()
        }
        settings.keyEquivalent = ","
        menu.addItem(settings)
        if appDelegate.moduleSettings.isEnabled(.sendFeedback) {
            menu.addItem(
                item(String(localized: "Send Feedback…"), symbol: "bubble.left") { [weak appDelegate] in
                    appDelegate?.showFeedback()
                })
        }
        menu.addItem(.separator())
        menu.addItem(
            item(String(localized: "Show Data Folder"), symbol: "folder") {
                NSWorkspace.shared.activateFileViewerSelecting([ClipboardStore.defaultDirectory])
            })
        menu.addItem(.separator())
        let quit = ActionMenuItem(title: String(localized: "Quit Whippet")) { NSApp.terminate(nil) }
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    private func item(_ title: String, symbol: String, action: @escaping () -> Void) -> NSMenuItem {
        let item = ActionMenuItem(title: title, handler: action)
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }
}

/// A whippet's head in profile, from the MenuBarIcon asset: a template image that macOS tints to match the menu bar.
enum WhippetIcon {
    static let menuBarImage: NSImage = {
        // By name, since the tests build this file without the asset catalog and so without its generated symbols.
        let template = NSImage(named: "MenuBarIcon") ?? NSImage()
        #if DEBUG
            // Development builds draw the whippet in construction yellow, to tell them apart from the installed release.
            let image = NSImage(size: template.size, flipped: false) { rect in
                template.draw(in: rect)
                NSColor.systemYellow.set()
                rect.fill(using: .sourceAtop)
                return true
            }
            image.isTemplate = false
            return image
        #else
            return template
        #endif
    }()
}

extension NSApplication {
    /// The standard About panel titled with the full display name instead of the short bundle name.
    func showAboutPanel() {
        activate()
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        orderFrontStandardAboutPanel(options: name.map { [.applicationName: $0] } ?? [:])
    }
}
