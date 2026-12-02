import Foundation
import KeyboardShortcuts
import Testing

@testable import WhippetCore

final class HotkeyStoreTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "WhippetHotkeys-\(UUID().uuidString)")

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func remote(_ shortcut: String?, at date: Date) -> RemoteHotkey {
        RemoteHotkey(
            name: "app.safari", shortcut: shortcut, updatedAt: date, recordName: "key-safari", systemFields: Data())
    }

    @Test func savesOnlyChanges() throws {
        let store = try ClipboardStore(directory: directory)
        #expect(try store.saveHotkey(name: "app.safari", shortcut: "⌘1") == .hotkey(name: "app.safari"))
        #expect(try store.saveHotkey(name: "app.safari", shortcut: "⌘1") == nil)
        #expect(try store.saveHotkey(name: "app.safari", shortcut: nil) == .hotkey(name: "app.safari"))
        #expect(try store.hotkeys() == ["app.safari": nil])
    }

    @Test func syncsOnlyWhenIncluded() throws {
        let store = try ClipboardStore(directory: directory)
        let item = try #require(try store.saveHotkey(name: "app.safari", shortcut: "⌘1"))
        #expect(try !store.unsyncedItems(includeImages: true).contains(item))
        #expect(try store.unsyncedItems(includeImages: true, includeHotkeys: true).contains(item))

        try store.assignRecordNames([item: "key-safari"])
        try store.markSynced(recordName: "key-safari", systemFields: Data())
        #expect(try !store.unsyncedItems(includeImages: true, includeHotkeys: true).contains(item))
        #expect(try store.syncRow(recordName: "key-safari")?["shortcut"] as String? == "⌘1")
    }

    @Test func mergingKeepsTheNewerSide() throws {
        let store = try ClipboardStore(directory: directory)
        try store.saveHotkey(name: "app.safari", shortcut: "local")

        #expect(try store.mergeRemote(remote("older", at: .now.addingTimeInterval(-60))))
        #expect(try store.hotkeys() == ["app.safari": "local"])

        #expect(try !store.mergeRemote(remote(nil, at: .now.addingTimeInterval(60))))
        #expect(try store.hotkeys() == ["app.safari": nil])
    }

    /// Two Macs whose hotkeys were both set before they kept track settle on iCloud's.
    @Test func mergingTakesICloudsOnATie() throws {
        let store = try ClipboardStore(directory: directory)
        try store.saveHotkey(name: "app.safari", shortcut: "local", updatedAt: .distantPast)
        #expect(try !store.mergeRemote(remote("remote", at: .distantPast)))
        #expect(try store.hotkeys() == ["app.safari": "remote"])
    }
}

struct HotkeyEncodingTests {
    @Test func roundTrips() throws {
        let shortcut = KeyboardShortcuts.Shortcut(.space, modifiers: [.command, .option])
        let text = try #require(SyncedHotkeys.encode(shortcut))
        #expect(SyncedHotkeys.encode(shortcut) == text)
        #expect(SyncedHotkeys.decode(text) == shortcut)
        #expect(SyncedHotkeys.decode("not json") == nil)
    }
}
