import AppKit

/// Text typed straight onto the screen. As large as its content, so a click beside it reaches the overlay.
final class TextEntry: NSTextView {
    /// The text view does not keep its storage alive.
    private let storage = NSTextStorage()
    private let edits = UndoManager()
    private var fontSize: CGFloat
    private var color: NSColor

    /// - Parameters:
    ///   - point: Where the user clicked; the first line is centred on it.
    ///   - edge: Where lines wrap.
    convenience init(at point: CGPoint, wrappingAt edge: CGFloat, color: NSColor, fontSize: CGFloat) {
        let lineHeight = NSLayoutManager().defaultLineHeight(for: Annotation.font(ofSize: fontSize))
        // Room for at least one wide letter when the click is right at the edge.
        let x = min(point.x, edge - 2 * fontSize).rounded()
        self.init(
            "", origin: CGPoint(x: x, y: (point.y - lineHeight / 2).rounded()), width: edge - x,
            color: color, fontSize: fontSize)
    }

    /// - Parameters:
    ///   - origin: The top-left corner of the first line.
    ///   - width: How long a line gets before it wraps.
    init(_ text: String, origin: CGPoint, width: CGFloat, color: NSColor, fontSize: CGFloat) {
        self.color = color
        self.fontSize = fontSize
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        super.init(frame: CGRect(origin: origin, size: .zero), textContainer: container)

        textContainerInset = .zero
        minSize = .zero
        isVerticallyResizable = false
        isRichText = false
        drawsBackground = false
        allowsUndo = true
        isContinuousSpellCheckingEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        inlinePredictionType = .no
        mathExpressionCompletionType = .no
        writingToolsBehavior = .none
        string = text
        setStyle(color: color, fontSize: fontSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var undoManager: UndoManager? { edits }

    /// The text as a mark that looks exactly the same, `nil` when there is nothing to see.
    var annotation: Annotation? {
        guard string.contains(where: { !$0.isWhitespace }) else { return nil }
        return Annotation(shape: .text(wrappedString, at: frame.origin), color: color, size: fontSize)
    }

    func setStyle(color: NSColor, fontSize: CGFloat) {
        self.color = color
        self.fontSize = fontSize
        font = Annotation.font(ofSize: fontSize)
        textColor = color
        insertionPointColor = color
        fit()
    }

    /// The delegate hears of the change when the frame fits the new text.
    override func didChangeText() {
        if edits.isUndoing || edits.isRedoing {
            // Letters come back in the style they were deleted in.
            setStyle(color: color, fontSize: fontSize)
        } else {
            fit()
        }
        super.didChangeText()
    }

    /// Without letters selected ⌘C is meant for the screenshot.
    override func copy(_ sender: Any?) {
        if selectedRange().length > 0 {
            super.copy(sender)
        } else {
            nextResponder?.tryToPerform(#selector(copy(_:)), with: sender)
        }
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        item.action == #selector(copy(_:)) || super.validateUserInterfaceItem(item)
    }

    private func fit() {
        guard let layoutManager, let textContainer else { return }
        layoutManager.ensureLayout(for: textContainer)
        var width: CGFloat = 0
        layoutManager.enumerateLineFragments(forGlyphRange: layoutManager.glyphRange(for: textContainer)) {
            _, used, _, _, _ in
            width = max(width, used.maxX)
        }
        let caret: CGFloat = 2
        setFrameSize(
            CGSize(width: ceil(width) + caret, height: layoutManager.usedRect(for: textContainer).height))
    }

    /// `string` with a line break wherever the view wrapped a line.
    private var wrappedString: String {
        guard let layoutManager, let textContainer else { return string }
        let text = string as NSString
        var lines: [String] = []
        layoutManager.enumerateLineFragments(forGlyphRange: layoutManager.glyphRange(for: textContainer)) {
            _, _, _, glyphs, _ in
            let line = text.substring(
                with: layoutManager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
            lines.append(line.trimmingCharacters(in: .newlines))
        }
        return lines.joined(separator: "\n")
    }
}
