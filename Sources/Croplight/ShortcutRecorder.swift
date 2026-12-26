import AppKit
import Carbon.HIToolbox

protocol ShortcutRecorderDelegate: AnyObject {
    /// The app's own shortcut has to be off from now on, or pressing it would never reach the recorder.
    func shortcutRecorderDidStart(_ recorder: ShortcutRecorder)
    /// Recording ended or the shortcut was cleared. `shortcut` is what the user wants from now on.
    func shortcutRecorderDidFinish(_ recorder: ShortcutRecorder)
    /// The recorder keeps waiting for another combination.
    func shortcutRecorder(_ recorder: ShortcutRecorder, didReject reason: String)
}

/// A field that shows a shortcut and records a new one.
final class ShortcutRecorder: NSControl {
    weak var delegate: ShortcutRecorderDelegate?

    var shortcut: Shortcut? {
        didSet { updateContents() }
    }

    private(set) var isRecording = false {
        didSet { updateContents() }
    }

    private let clearButton = NSButton()

    override class var cellClass: AnyClass? {
        get { NSTextFieldCell.self }
        set {}
    }

    init() {
        super.init(frame: .zero)
        let cell = cell as! NSTextFieldCell
        cell.isBezeled = true
        cell.bezelStyle = .roundedBezel
        cell.alignment = .center
        cell.usesSingleLineMode = true

        clearButton.image = NSImage(
            systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear shortcut")
        clearButton.isBordered = false
        clearButton.contentTintColor = .secondaryLabelColor
        clearButton.toolTip = "Clear shortcut"
        clearButton.target = self
        clearButton.action = #selector(clear)
        clearButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(clearButton)
        NSLayoutConstraint.activate([
            clearButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            clearButton.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateContents()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 160, height: cell!.cellSize.height)
    }

    /// `NSTextFieldCell` draws no focus ring for a field that cannot be edited.
    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }

    func cancelRecording() {
        if isRecording { finish(with: shortcut) }
    }

    private func startRecording() {
        guard !isRecording, window?.makeFirstResponder(self) == true else { return }
        isRecording = true
        delegate?.shortcutRecorderDidStart(self)
    }

    private func finish(with shortcut: Shortcut?) {
        isRecording = false
        self.shortcut = shortcut
        delegate?.shortcutRecorderDidFinish(self)
    }

    @objc private func clear() {
        finish(with: nil)
    }

    private func updateContents() {
        stringValue = isRecording ? "Type shortcut" : shortcut?.displayText ?? "Record shortcut"
        let showsShortcut = !isRecording && shortcut != nil
        (cell as! NSTextFieldCell).textColor = showsShortcut ? .controlTextColor : .secondaryLabelColor
        clearButton.isHidden = !showsShortcut
        NSAccessibility.post(element: self, notification: .valueChanged)
    }

    // MARK: Events

    override var acceptsFirstResponder: Bool { true }

    /// Like a button, a stop for Tab only when the user turned on keyboard navigation.
    override var canBecomeKeyView: Bool { super.canBecomeKeyView && NSApp.isFullKeyboardAccessEnabled }

    override func resignFirstResponder() -> Bool {
        cancelRecording()
        return super.resignFirstResponder()
    }

    override func mouseDown(with event: NSEvent) {
        startRecording()
    }

    override func keyDown(with event: NSEvent) {
        if isRecording {
            if !record(event) { super.keyDown(with: event) }
        } else if event.keyCode == kVK_Space {
            startRecording()
        } else {
            super.keyDown(with: event)
        }
    }

    /// Combinations with ⌘ and ⌃ come here first, before the main menu can act on them.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        isRecording ? record(event) : super.performKeyEquivalent(with: event)
    }

    /// Returns whether the event was meant for the recorder.
    private func record(_ event: NSEvent) -> Bool {
        let pressed = Shortcut(
            keyCode: Int(event.keyCode),
            modifiers: event.modifierFlags.intersection(Shortcut.allowedModifiers))
        switch pressed.keyCode {
        case kVK_Escape where pressed.modifiers.isEmpty:
            cancelRecording()
        case kVK_Delete where pressed.modifiers.isEmpty, kVK_ForwardDelete where pressed.modifiers.isEmpty:
            clear()
        case kVK_Tab where !pressed.isAcceptable:
            cancelRecording()
            return false
        case _ where !pressed.isAcceptable:
            delegate?.shortcutRecorder(
                self, didReject: "Add ⌘, ⌃ or ⌥ to \(pressed.displayText), or use a function key.")
        case _ where pressed.isUsedByMacOS:
            delegate?.shortcutRecorder(
                self,
                didReject: """
                    macOS uses \(pressed.displayText). Type another shortcut, or turn that one off in \
                    System Settings › Keyboard › Keyboard Shortcuts…
                    """)
        default:
            finish(with: pressed)
        }
        return true
    }

    // MARK: Accessibility

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { "Screenshot shortcut" }
    override func accessibilityValue() -> Any? { stringValue }

    override func accessibilityPerformPress() -> Bool {
        startRecording()
        return isRecording
    }
}
