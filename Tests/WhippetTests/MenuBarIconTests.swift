import Foundation
import Testing

/// The setting alone: without `install(for:)` no status item is made, so the tests leave the menu bar alone.
@MainActor
final class MenuBarIconTests {
    let suiteName = "WhippetMenuBarIcon-\(UUID().uuidString)"
    let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }

    @Test func shownByDefault() {
        #expect(MenuBarIcon(defaults: defaults).isShown)
    }

    @Test func hidingIsRemembered() {
        MenuBarIcon(defaults: defaults).isShown = false
        #expect(!MenuBarIcon(defaults: defaults).isShown)
    }
}
