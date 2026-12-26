import AppKit

/// The two bars around the selection. Their buttons send the overlay's own actions to it.
final class Toolbars {
    let tools: Toolbar
    let actions: Toolbar
    let colorWell = ColorWell()

    private let toolButtons: [(tool: Tool, button: ToolbarButton)]
    private let undoButton: ToolbarButton

    init(target: OverlayView) {
        func button(_ symbol: String, _ title: String, _ action: Selector) -> ToolbarButton {
            ToolbarButton(symbol: symbol, title: title, target: target, action: action)
        }

        toolButtons = Tool.allCases.map { tool in
            (tool, button(tool.symbol, tool.name, #selector(OverlayView.chooseTool(_:))))
        }
        undoButton = button("arrow.uturn.backward", "Undo ⌘Z", #selector(OverlayView.undo(_:)))

        colorWell.toolTip = "Color"
        colorWell.setAccessibilityLabel("Color")
        colorWell.target = target
        colorWell.action = #selector(OverlayView.chooseColor(_:))

        tools = Toolbar(.vertical, groups: [toolButtons.map(\.button), [colorWell, undoButton]])
        actions = Toolbar(
            .horizontal,
            groups: [
                [
                    button("square.and.arrow.up", "Share", #selector(OverlayView.share(_:))),
                    button("printer", "Print ⌘P", #selector(OverlayView.printDocument(_:))),
                    button("doc.on.doc", "Copy ⌘C", #selector(OverlayView.copy(_:))),
                    button("square.and.arrow.down", "Save ⌘S", #selector(OverlayView.saveDocument(_:))),
                ],
                [button("xmark", "Close esc", #selector(OverlayView.close(_:)))],
            ])
    }

    var activeTool: Tool? {
        didSet {
            for (tool, button) in toolButtons { button.isActive = tool == activeTool }
        }
    }

    var canUndo: Bool {
        get { undoButton.isEnabled }
        set { undoButton.isEnabled = newValue }
    }

    var isHidden: Bool {
        get { tools.isHidden }
        set {
            tools.isHidden = newValue
            actions.isHidden = newValue
        }
    }

    func tool(of button: NSButton) -> Tool? {
        toolButtons.first { $0.button === button }?.tool
    }
}

/// Buttons on glass, sized to fit them, with a separator between groups.
final class Toolbar: NSGlassEffectView {
    init(_ orientation: NSUserInterfaceLayoutOrientation, groups: [[NSView]]) {
        super.init(frame: .zero)
        let stack = NSStackView(views: groups.flatMap(\.self))
        stack.orientation = orientation
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 4, bottom: 4, right: 4)
        for item in stack.arrangedSubviews {
            // The well is a filled disc and would look larger than the symbols around it.
            let side: CGFloat = item is NSColorWell ? 22 : 28
            item.widthAnchor.constraint(equalToConstant: side).isActive = true
            item.heightAnchor.constraint(equalToConstant: side).isActive = true
        }
        var index = 0
        for group in groups.dropLast() {
            index += group.count
            let separator = NSBox()
            separator.boxType = .separator
            stack.insertArrangedSubview(separator, at: index)
            let length = orientation == .vertical ? separator.widthAnchor : separator.heightAnchor
            length.constraint(equalToConstant: 18).isActive = true
            index += 1
        }
        cornerRadius = 10
        contentView = stack
        // Measured last: the glass does not grow with items added later.
        setFrameSize(stack.fittingSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// A press between the buttons must not reach the overlay underneath.
    override func mouseDown(with event: NSEvent) {}
}

final class ToolbarButton: NSButton {
    var isActive = false {
        didSet {
            contentTintColor = isActive ? .white : .labelColor
            setAccessibilitySelected(isActive)
            needsDisplay = true
        }
    }

    private var isHovered = false {
        didSet { needsDisplay = true }
    }

    init(symbol: String, title: String, target: AnyObject, action: Selector) {
        super.init(frame: .zero)
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .medium))
        imagePosition = .imageOnly
        isBordered = false
        contentTintColor = .labelColor
        refusesFirstResponder = true
        toolTip = title
        setAccessibilityLabel(title)
        self.target = target
        self.action = action
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Symbols bring their own insets, which would give every button a different size.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func viewDidHide() {
        super.viewDidHide()
        isHovered = false
    }

    override func draw(_ dirtyRect: NSRect) {
        if isActive || (isHovered && isEnabled) {
            (isActive ? NSColor.controlAccentColor : .quaternaryLabelColor).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        }
        super.draw(dirtyRect)
    }
}

/// A colour well whose "Show Colors…" panel opens above the overlay and goes away with it.
final class ColorWell: NSColorWell {
    /// Not `init(style:)`: that one returns a plain `NSColorWell`, whatever class it is called on.
    init() {
        super.init(frame: .zero)
        colorWellStyle = .minimal
        supportsAlpha = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(closePanel), name: NSWindow.willCloseNotification, object: window)
    }

    /// Called when the palette opens, and again when "Show Colors…" has ordered the panel in, at its
    /// usual level, which is behind the overlay.
    override func activate(_ exclusive: Bool) {
        super.activate(exclusive)
        guard let window, let panel = Self.openColorPanel else { return }
        panel.level = NSWindow.Level(window.level.rawValue + 1)
        panel.hidesOnDeactivate = false
    }

    @objc func closePanel() {
        // On a well that is not active `deactivate` would create the panel.
        if isActive { deactivate() }
        Self.openColorPanel?.close()
    }

    /// `NSColorPanel.shared` would create the panel, which costs 30 MB.
    private static var openColorPanel: NSColorPanel? {
        guard NSColorPanel.sharedColorPanelExists, NSColorPanel.shared.isVisible else { return nil }
        return .shared
    }
}
