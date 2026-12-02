import Foundation
import KeyboardShortcuts
import WhippetCore

/// Keeps a copy of every hotkey in the store, which Cloud Sync uploads when Include Shortcuts is on, and sets the
/// hotkeys that arrive from another Mac. KeyboardShortcuts keeps them in user defaults and has no public notice of a
/// change, so this listens for the one it posts internally, by name, for every change made through it, including the
/// recorders in Settings. It's checked against the pinned version and may need updating with it.
@MainActor
final class SyncedHotkeys {
    /// Called with every hotkey changed on this Mac.
    var onLocalChange: (SyncItem) -> Void = { _ in }

    private let store: ClipboardStore?
    private var observer: (any NSObjectProtocol)?

    private static let didChange = Notification.Name("KeyboardShortcuts_shortcutByNameDidChange")

    init(store: ClipboardStore?) {
        self.store = store
    }

    /// Records hotkeys set before this Mac kept track, then every change from now on.
    func start() {
        guard let store, observer == nil else { return }
        recordUntracked(in: store)
        observer = NotificationCenter.default.addObserver(forName: Self.didChange, object: nil, queue: .main) {
            [weak self] notification in
            guard let rawValue = (notification.userInfo?["name"] as? KeyboardShortcuts.Name)?.rawValue else { return }
            MainActor.assumeIsolated {
                self?.record(rawValue)
            }
        }
    }

    /// Sets the hotkeys that differ from the store after changes from another Mac were merged into it. Setting one posts
    /// the change, which `record(_:)` then finds already in the store.
    func applyRemoteChanges() {
        guard let hotkeys = try? store?.hotkeys() else { return }
        for (rawValue, stored) in hotkeys {
            let name = Self.name(rawValue)
            let shortcut = stored.flatMap(Self.decode)
            if KeyboardShortcuts.getShortcut(for: name) != shortcut {
                KeyboardShortcuts.setShortcut(shortcut, for: name)
            }
        }
    }

    private func record(_ rawValue: String) {
        let shortcut = KeyboardShortcuts.getShortcut(for: Self.name(rawValue)).flatMap(Self.encode)
        if let item = try? store?.saveHotkey(name: rawValue, shortcut: shortcut) {
            onLocalChange(item)
        }
    }

    /// Hotkeys set before this version, or changed while Whippet wasn't running, such as by an older version. One with
    /// no row yet is recorded as from `.distantPast`, so a hotkey set since on another Mac wins over it, and the Whippet
    /// hotkey left at its initial ⌥Space isn't recorded at all, so it never replaces one chosen on another Mac.
    private func recordUntracked(in store: ClipboardStore) {
        guard let saved = try? store.hotkeys() else { return }
        for rawValue in KeyboardShortcuts.storedNames.map(\.rawValue) {
            let name = Self.name(rawValue)
            let current = KeyboardShortcuts.getShortcut(for: name)
            let shortcut = current.flatMap(Self.encode)
            let updatedAt: Date
            switch saved[rawValue] {
            case .none:
                if current != nil, current == name.initialShortcut { continue }
                updatedAt = .distantPast
            case .some(let known) where known != shortcut:
                updatedAt = .now
            case .some:
                continue
            }
            if let item = try? store.saveHotkey(name: rawValue, shortcut: shortcut, updatedAt: updatedAt) {
                onLocalChange(item)
            }
        }
    }

    /// The name with its initial shortcut, so clearing the Whippet hotkey turns it off rather than bringing back ⌥Space.
    private static func name(_ rawValue: String) -> KeyboardShortcuts.Name {
        rawValue == KeyboardShortcuts.Name.togglePanel.rawValue ? .togglePanel : KeyboardShortcuts.Name(rawValue)
    }

    /// Sorted keys, so the same hotkey is the same text on every Mac and setting it again isn't a change.
    nonisolated static func encode(_ shortcut: KeyboardShortcuts.Shortcut) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(shortcut)).flatMap { String(data: $0, encoding: .utf8) }
    }

    nonisolated static func decode(_ text: String) -> KeyboardShortcuts.Shortcut? {
        try? JSONDecoder().decode(KeyboardShortcuts.Shortcut.self, from: Data(text.utf8))
    }
}
