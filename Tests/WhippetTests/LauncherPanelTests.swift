import AppKit
import SwiftUI
import Testing

/// Where the panel opens, with defaults of the test's own. The panel is never shown, so it's never dragged: a move
/// while it's closed, such as Whippet's own, isn't remembered.
@MainActor
final class LauncherPanelTests {
    let suiteName = "WhippetLauncherPanel-\(UUID().uuidString)"
    let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }

    private func panel() -> LauncherPanel {
        LauncherPanel(rootView: EmptyView(), defaults: defaults)
    }

    @Test func opensWhereItWasLeft() throws {
        let screen = try #require(NSScreen.screens.first).visibleFrame
        let topLeft = NSPoint(x: screen.minX + 20, y: screen.maxY - 20)
        defaults.set([topLeft.x, topLeft.y], forKey: LauncherPanel.positionKey)

        let panel = panel()
        panel.place(onScreenOf: nil)
        #expect(panel.frame.origin == NSPoint(x: topLeft.x, y: topLeft.y - panel.frame.height))
    }

    @Test func centresWhenWhereItWasLeftIsOffScreen() throws {
        let screen = try #require(NSScreen.screens.first).visibleFrame
        defaults.set([-100_000, -100_000], forKey: LauncherPanel.positionKey)

        let panel = panel()
        panel.setFrameOrigin(screen.origin)
        panel.place(onScreenOf: nil)
        #expect(
            NSScreen.screens.contains { $0.visibleFrame.contains(NSPoint(x: panel.frame.midX, y: panel.frame.midY)) })
    }

    @Test func placingDoesNotRememberIt() {
        panel().place(onScreenOf: nil)
        #expect(defaults.object(forKey: LauncherPanel.positionKey) == nil)
    }

    @Test func resettingForgetsWhereItWasLeft() {
        defaults.set([20, 20], forKey: LauncherPanel.positionKey)
        panel().resetPosition()
        #expect(defaults.object(forKey: LauncherPanel.positionKey) == nil)
    }
}
