import AppKit
import SwiftUI

/// The windows. The menu bar item is `MenuBarIcon`, an AppKit status item so it can be hidden, and the launcher is the
/// app delegate's panel.
@main
struct WhippetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Whippet Settings", id: SettingsView.windowID) {
            SettingsView(
                cloudSync: appDelegate.cloudSync,
                clipboard: appDelegate.clipboard,
                feedbackStore: appDelegate.feedbackStore,
                navigation: appDelegate.settingsNavigation,
                extensions: appDelegate.extensions,
                featureFlags: appDelegate.featureFlags,
                moduleSettings: appDelegate.moduleSettings,
                menuBarIcon: appDelegate.menuBarIcon,
                launcher: appDelegate.model
            )
        }
        .windowToolbarStyle(.unified)
        .defaultSize(width: 760, height: 520)
        .defaultLaunchBehavior(.suppressed)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Whippet") { NSApp.showAboutPanel() }
                if appDelegate.moduleSettings.isEnabled(.checkForUpdates) {
                    Button("Check for Updates…") { appDelegate.updater.checkForUpdates() }
                        .disabled(!appDelegate.updater.canCheckForUpdates)
                }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { appDelegate.showSettings() }
                    .keyboardShortcut(",")
            }
            CommandGroup(replacing: .appTermination) {
                CloseWindowButton()
            }
        }

        Window("Send Feedback", id: FeedbackView.windowID) {
            FeedbackView(store: appDelegate.feedbackStore)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
    }
}

/// The app menu only exists while one of Whippet's windows is open, so ⌘Q there closes that window and leaves Whippet
/// running in the menu bar.
private struct CloseWindowButton: View {
    var body: some View {
        Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
            .keyboardShortcut("q")
    }
}
