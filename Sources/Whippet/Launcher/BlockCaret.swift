import AppKit

/// A terminal's blinking block caret, laid over a field editor whose own caret is hidden. The character under it is
/// drawn in the background's colour, as a terminal draws its cursor, so it stays readable.
final class BlockCaret: NSView {
    private weak var editor: NSTextView?
    private var fill = NSColor.textColor
    private var textColor = NSColor.textBackgroundColor
    /// The editor's caret colour from before it was hidden, put back when the theme no longer draws a block.
    private var systemCaretColor: NSColor?
    private var isOn = true
    private var blink: Timer?
    private var observers: [any NSObjectProtocol] = []

    private static let blinkInterval: TimeInterval = 0.53

    private init(editor: NSTextView) {
        self.editor = editor
        super.init(frame: .zero)
        let center = NotificationCenter.default
        for name in [NSTextView.didChangeSelectionNotification, NSText.didChangeNotification] {
            observers.append(
                center.addObserver(forName: name, object: editor, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.restart() }
                })
        }
    }

    required init?(coder: NSCoder) { nil }

    /// Adds a caret to the editor, or recolours the one it has, and shows it at the insertion point.
    static func attach(to editor: NSTextView, fill: NSColor, text: NSColor) {
        let caret = editor.subviews.lazy.compactMap { $0 as? BlockCaret }.first ?? BlockCaret(editor: editor)
        if caret.superview == nil {
            editor.addSubview(caret)
        }
        if editor.insertionPointColor != .clear {
            caret.systemCaretColor = editor.insertionPointColor
        }
        caret.fill = fill
        caret.textColor = text
        // After the field has set the editor up, which can choose its caret colour again.
        DispatchQueue.main.async { caret.restart() }
    }

    static func detach(from editor: NSTextView) {
        for caret in editor.subviews.compactMap({ $0 as? BlockCaret }) {
            caret.remove()
        }
    }

    private func remove() {
        blink?.invalidate()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        if let editor, let systemCaretColor {
            editor.insertionPointColor = systemCaretColor
        }
        removeFromSuperview()
    }

    override var isFlipped: Bool { true }

    /// Clicks go through to the text.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Shows the caret solid, as typing or moving it does, and blinks it from there.
    private func restart() {
        isOn = true
        update()
        blink?.invalidate()
        blink = nil
        guard !isHidden else { return }
        let timer = Timer(timeInterval: Self.blinkInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        blink = timer
    }

    private func tick() {
        isOn.toggle()
        update()
        // Stops once the field isn't being edited, until editing starts again.
        if isHidden {
            blink?.invalidate()
            blink = nil
        }
    }

    /// Hides the editor's own caret and moves the block to the insertion point, while the field is being edited with
    /// nothing selected.
    private func update() {
        guard let editor, let window = editor.window else {
            isHidden = true
            return
        }
        editor.insertionPointColor = .clear
        let selection = editor.selectedRange()
        isHidden = selection.length > 0 || !window.isKeyWindow || window.firstResponder !== editor
        guard !isHidden else { return }
        frame = caretRect(in: editor, at: selection.location, window: window)
        needsDisplay = true
    }

    private func caretRect(in editor: NSTextView, at location: Int, window: NSWindow) -> NSRect {
        let font = editor.font ?? NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let width = ("M" as NSString).size(withAttributes: [.font: font]).width
        let onScreen = editor.firstRect(forCharacterRange: NSRange(location: location, length: 0), actualRange: nil)
        if onScreen.height > 0 {
            var rect = editor.convert(window.convertFromScreen(onScreen), from: nil)
            rect.size.width = width
            return rect
        }
        // An empty field has no text to measure, so the caret sits at the start of its first line.
        let origin = editor.textContainerOrigin
        let padding = editor.textContainer?.lineFragmentPadding ?? 0
        let height = NSLayoutManager().defaultLineHeight(for: font)
        return NSRect(x: origin.x + padding, y: origin.y, width: width, height: height)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isOn else { return }
        fill.setFill()
        bounds.fill()
        drawCharacter()
    }

    private func drawCharacter() {
        guard let editor, let storage = editor.textStorage else { return }
        let location = editor.selectedRange().location
        let string = storage.string as NSString
        guard location < string.length else { return }
        let character = string.substring(with: string.rangeOfComposedCharacterSequence(at: location))
        guard !character.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        var attributes = storage.attributes(at: location, effectiveRange: nil)
        attributes[.foregroundColor] = textColor
        (character as NSString).draw(with: bounds, options: [.usesLineFragmentOrigin], attributes: attributes)
    }
}
