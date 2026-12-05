import AppKit
import SwiftUI

/// A transparent panel sized for the expanded launcher, so the search field never moves when results appear.
/// The SwiftUI view draws its own shadow inside `shadowInset`, because the window shadow would not track the content's height.
/// It opens centred until it's dragged, by its search bar or footer or after a long press anywhere, and then where it
/// was left, until Reset Launcher Position.
final class LauncherPanel: NSPanel {
    static let shadowInset: CGFloat = 32
    static let contentSize = CGSize(width: 760, height: 480)
    /// The top left corner of where the panel was dragged to, in screen coordinates, kept across launches.
    static let positionKey = "launcherPanelPosition"

    private let defaults: UserDefaults
    /// Where Whippet last put the panel itself, so only a move by the user is remembered. Read rather than a flag set
    /// while placing, so it holds however late AppKit reports the move.
    private var placedTopLeft: NSPoint?

    /// Where the pointer took hold of the panel, from its origin, while a long press moves it.
    private var grip: NSPoint?
    /// How long a press is held still before the panel moves with the pointer.
    static let longPressDuration: TimeInterval = 0.4
    /// How far the pointer moves before a press in a text field selects text rather than becoming a long press.
    private static let longPressSlop: CGFloat = 4
    /// Watches a press in a text field for a long press, while the field tracks the mouse itself.
    private var longPressTimer: Timer?

    init(rootView: some View, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init(
            contentRect: NSRect(
                x: 0,
                y: 0,
                width: Self.contentSize.width + Self.shadowInset * 2,
                height: Self.contentSize.height + Self.shadowInset * 2
            ),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        contentView = NSHostingView(rootView: rootView)
        NotificationCenter.default.addObserver(
            self, selector: #selector(didMove), name: NSWindow.didMoveNotification, object: self)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// A text field takes the mouse before SwiftUI's gestures see it, so a long press there is watched for here. The
    /// field still gets the press straight away: if it's held still, the panel moves with the pointer, which keeps the
    /// pointer over the same spot in the field, so the field is left with only its caret where it was pressed.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, !event.modifierFlags.contains(.control), isInTextField(event) {
            watchForLongPress()
        }
        // A field tracks the mouse in a loop of its own, so this returns once the button is let go.
        super.sendEvent(event)
    }

    private func isInTextField(_ event: NSEvent) -> Bool {
        // The content view's superview, which the point is given in, has the window's coordinates.
        var view = contentView?.hitTest(event.locationInWindow)
        while let current = view {
            if current is NSTextView || current is NSTextField { return true }
            view = current.superview
        }
        return false
    }

    /// Checks the pointer on a timer, since the field's loop reads the mouse events, and the timer runs in the run loop
    /// mode it uses.
    private func watchForLongPress() {
        endLongPress()
        let start = NSEvent.mouseLocation
        let pressedAt = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.trackLongPress(from: start, pressedAt: pressedAt)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        longPressTimer = timer
    }

    private func trackLongPress(from start: NSPoint, pressedAt: TimeInterval) {
        guard isVisible, NSEvent.pressedMouseButtons & 1 != 0 else {
            endLongPress()
            return
        }
        if grip != nil {
            followPointer()
            return
        }
        let pointer = NSEvent.mouseLocation
        if hypot(pointer.x - start.x, pointer.y - start.y) > Self.longPressSlop {
            // Selecting text.
            endLongPress()
        } else if ProcessInfo.processInfo.systemUptime - pressedAt >= Self.longPressDuration {
            followPointer()
        }
    }

    private func endLongPress() {
        longPressTimer?.invalidate()
        longPressTimer = nil
        stopFollowingPointer()
    }

    /// Moves the panel so it stays under the pointer where it was taken hold of, for a long press and drag. The first
    /// call takes hold.
    func followPointer() {
        // Where the pointer is now, since a gesture's locations are in the panel, which moves under it.
        let pointer = NSEvent.mouseLocation
        guard let grip else {
            grip = NSPoint(x: pointer.x - frame.minX, y: pointer.y - frame.minY)
            NSCursor.closedHand.set()
            return
        }
        setFrameOrigin(NSPoint(x: pointer.x - grip.x, y: pointer.y - grip.y))
    }

    func stopFollowingPointer() {
        guard grip != nil else { return }
        grip = nil
        NSCursor.arrow.set()
    }

    /// Puts the panel where it was dragged to, or centres it while it hasn't been, or when the screen it was left on
    /// is gone.
    func place(onScreenOf app: NSRunningApplication?) {
        if let topLeft = savedTopLeft, Self.isOnScreen(topLeft) {
            setFrameTopLeftPoint(topLeft)
        } else {
            center(onScreenOf: app)
        }
        placedTopLeft = topLeft
    }

    /// Forgets where the panel was dragged to, and centres it again on the screen it's on if it's open.
    func resetPosition() {
        defaults.removeObject(forKey: Self.positionKey)
        guard isVisible else { return }
        center()
        placedTopLeft = topLeft
    }

    /// Centres the panel on the screen with `app`'s front window, where you're working, then on the screen with the
    /// pointer. Read before Whippet activates: once it does, an open Settings window becomes the key window, and
    /// `center()` alone would follow it to its screen.
    private func center(onScreenOf app: NSRunningApplication?) {
        let screen = app.flatMap(Self.screen(ofFrontWindowOf:)) ?? Self.screenWithPointer
        if let screen {
            // Moved onto the screen first, since `center()` centres on the screen the window is on.
            setFrameOrigin(screen.visibleFrame.origin)
        }
        center()
    }

    /// Remembers a drag. Only while the panel is open, since macOS also moves closed windows, as when a display is
    /// disconnected.
    @objc private func didMove(_ notification: Notification) {
        guard isVisible, topLeft != placedTopLeft else { return }
        defaults.set([topLeft.x, topLeft.y], forKey: Self.positionKey)
        placedTopLeft = topLeft
    }

    private var topLeft: NSPoint {
        NSPoint(x: frame.minX, y: frame.maxY)
    }

    private var savedTopLeft: NSPoint? {
        guard let point = defaults.array(forKey: Self.positionKey) as? [Double], point.count == 2 else { return nil }
        return NSPoint(x: point[0], y: point[1])
    }

    /// Whether the middle of the search bar would be on a screen, so the panel can't open somewhere it can't be seen
    /// or dragged back from.
    private static func isOnScreen(_ topLeft: NSPoint) -> Bool {
        let searchBar = NSPoint(x: topLeft.x + shadowInset + contentSize.width / 2, y: topLeft.y - shadowInset - 28)
        return NSScreen.screens.contains { NSMouseInRect(searchBar, $0.visibleFrame, false) }
    }

    /// The screen showing most of the app's frontmost normal window. Window bounds are readable without any permission.
    private static func screen(ofFrontWindowOf app: NSRunningApplication) -> NSScreen? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return nil }
        // Front to back, so the first of the app's windows at the normal level is its front window.
        let front = windows.first { window in
            window[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier
                && window[kCGWindowLayer as String] as? Int == 0
        }
        guard
            let bounds = front?[kCGWindowBounds as String] as? NSDictionary,
            let rect = CGRect(dictionaryRepresentation: bounds),
            let primary = NSScreen.screens.first
        else { return nil }
        // The window server measures from the top of the primary screen, AppKit from its bottom.
        let frame = NSRect(x: rect.minX, y: primary.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        return NSScreen.screens.max { lhs, rhs in
            lhs.frame.intersection(frame).area < rhs.frame.intersection(frame).area
        }.flatMap { $0.frame.intersects(frame) ? $0 : nil }
    }

    private static var screenWithPointer: NSScreen? {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) }
    }
}

extension NSRect {
    fileprivate var area: CGFloat { isNull ? 0 : width * height }
}
