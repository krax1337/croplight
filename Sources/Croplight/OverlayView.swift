import AppKit

protocol OverlayViewDelegate: AnyObject {
    /// A selection was started on this display. Any other display gives up its own.
    func overlayDidStartSelection(_ overlay: OverlayView)
    func overlay(_ overlay: OverlayView, perform action: OverlayView.Action)
}

/// One frozen display, dimmed except for the area being cropped, with the tools around it.
final class OverlayView: NSView {
    enum Action {
        /// `anchor` is the button the share menu opens from.
        case share(anchor: NSView)
        case print, copy, save, close
    }

    private enum Drag {
        /// `replacing` comes back when the drag turns out to be a click.
        case selecting(from: CGPoint, replacing: Selection?)
        case moving(Selection, from: CGPoint)
        case resizing(Selection, Selection.Edges, from: CGPoint)
        case drawing([CGPoint])
        /// `before` is all marks as they were when the drag began.
        case movingLabel(Int, from: CGPoint, before: [Annotation])
        case resizingLabel(Int, Selection.Edges, from: CGPoint, before: [Annotation])
    }

    private struct Typing {
        let entry: TextEntry
        /// Where the text goes in `marks`. A text that is edited is not in there meanwhile.
        let index: Int
        let before: [Annotation]
    }

    weak var delegate: OverlayViewDelegate?

    private let display: CGImage
    private let scale: CGFloat
    private let preferences: Preferences
    private let canvas: CanvasView
    private lazy var toolbars = Toolbars(target: self)
    private let labelBox = LabelBox()

    private var selection: Selection?
    private var tool: Tool?
    private var marks: [Annotation] = []
    /// All marks before each change, for undo, and after each undone one, for redo.
    private var past: [[Annotation]] = []
    private var future: [[Annotation]] = []
    /// The mark being drawn, already on the canvas but not yet one of `marks`.
    private var sketch: Annotation?
    private var typing: Typing?
    /// Index in `marks` of the text that has the handles.
    private var selectedLabel: Int?
    /// Whether the last change gave the selected text another colour or size. More of the same is one undo step.
    private var isRestyling = false

    private var drag: Drag?
    /// Whether the current drag has moved the selection. A press alone has not.
    private var isAdjusting = false
    private var pointer = CGPoint.zero
    private var isShiftDown = false
    private var brush: (tool: Tool, color: NSColor, size: CGFloat, cursor: NSCursor)?

    /// - Parameters:
    ///   - display: The display's image at native resolution. It fills the view.
    ///   - scale: Pixels of `display` per point.
    init(display: CGImage, scale: CGFloat, preferences: Preferences) {
        self.display = display
        self.scale = scale
        self.preferences = preferences
        let size = CGSize(width: CGFloat(display.width) / scale, height: CGFloat(display.height) / scale)
        canvas = CanvasView(display: display, scale: scale, size: size)
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        toolbars.isHidden = true
        toolbars.canUndo = false
        subviews = [canvas, labelBox, toolbars.tools, toolbars.actions]
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Frozen screen")
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.activeAlways, .mouseMoved, .cursorUpdate, .inVisibleRect], owner: self
            ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// The crop and its marks as they are now, text still being typed included. `nil` while nothing is selected.
    var screenshot: Screenshot? {
        guard let selection else { return nil }
        var annotations = marks
        if let typing, let text = typing.entry.annotation { annotations.insert(text, at: typing.index) }
        return Screenshot(display: display, scale: scale, selection: selection.rect, annotations: annotations)
    }

    /// Goes back to the state before the first drag.
    func clearSelection() {
        endTyping()
        selectLabel(nil)
        activate(nil)
        if toolbars.colorWell.isActive { toolbars.colorWell.closePanel() }
        selection = nil
        selectionDidChange()
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func selectionDidChange() {
        guard let selection else {
            toolbars.isHidden = true
            canvas.show(nil, badgeFrame: nil)
            setAccessibilityValue(nil)
            return
        }
        let size = Screenshot.pixelSize(of: selection.rect, at: preferences.outputScale(for: scale))
        let layout = ToolbarLayout(
            around: selection.rect, in: usableBounds, tools: toolbars.tools.frame.size,
            actions: toolbars.actions.frame.size, badge: canvas.setBadge("\(size.width) × \(size.height)"))
        toolbars.tools.setFrameOrigin(layout.tools.origin)
        toolbars.actions.setFrameOrigin(layout.actions.origin)
        if toolbars.isHidden && !isAdjusting {
            // It may have been changed on another display.
            toolbars.colorWell.color = preferences.color
        }
        toolbars.isHidden = isAdjusting

        var isMoving = false
        if isAdjusting, case .moving = drag { isMoving = true }
        canvas.show(selection, badgeFrame: isMoving ? nil : layout.badge)
        if !isAdjusting { announce("\(size.width) × \(size.height) pixels selected") }
    }

    /// The badge is a picture of text, which VoiceOver does not see.
    private func announce(_ size: String) {
        setAccessibilityValue(size)
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: size, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    /// Where controls may go: not behind the camera housing.
    private var usableBounds: CGRect {
        let notch = window?.screen?.safeAreaInsets.top ?? 0
        return CGRect(x: 0, y: notch, width: bounds.width, height: bounds.height - notch)
            .insetBy(dx: 4, dy: 4)
    }
}

// MARK: - Mouse

extension OverlayView {
    override func mouseDown(with event: NSEvent) {
        track(event)
        defer { updateCursor() }
        let corner = labelBox.corner(at: pointer)
        let wasTyping = typing != nil
        endTyping()

        if let corner, let selectedLabel {
            drag = .resizingLabel(selectedLabel, corner, from: pointer, before: marks)
            return
        }
        let part = selection?.part(at: pointer, handlesOnly: tool != nil)
        if part == .inside, tool == nil || tool == .text, let label = label(at: pointer) {
            if tool == .text || event.clickCount == 2 {
                edit(label)
            } else {
                selectLabel(label)
                drag = .movingLabel(label, from: pointer, before: marks)
            }
            return
        }
        selectLabel(nil)

        switch part {
        case nil:
            drag = .selecting(from: pointer, replacing: nil)
        case .edges(let edges):
            drag = selection.map { .resizing($0, edges, from: pointer) }
        case .inside where wasTyping, .outside where wasTyping:
            break
        case .inside where tool == nil:
            drag = selection.map { .moving($0, from: pointer) }
        case .inside where tool == .text:
            beginTyping()
        case .inside:
            drag = .drawing([pointer])
            updateSketch()
        case .outside where tool == nil:
            drag = .selecting(from: pointer, replacing: selection)
        case .outside:
            break
        }
    }

    override func mouseDragged(with event: NSEvent) {
        track(event)
        switch drag {
        case .selecting(let start, _):
            guard isAdjusting || !isClick(from: start) else { return }
            if !isAdjusting {
                isAdjusting = true
                delegate?.overlayDidStartSelection(self)
            }
            selection = Selection(from: start, to: pointer, display: bounds.size, scale: scale)
            selectionDidChange()
        case .moving(let original, let start):
            isAdjusting = true
            selection = original.moved(by: offset(from: start))
            selectionDidChange()
        case .resizing(let original, let edges, let start):
            isAdjusting = true
            selection = original.resized(edges, by: offset(from: start)).selection
            selectionDidChange()
        case .drawing(let points):
            drag = .drawing(points + [pointer])
            updateSketch()
        case .movingLabel(let label, let start, let before):
            guard marks != before || !isClick(from: start) else { return }
            moveLabel(label, of: before, from: start)
        case .resizingLabel(let label, let corner, let start, let before):
            resizeLabel(label, of: before, corner, by: offset(from: start))
        case nil:
            return
        }
        updateCursor()
    }

    override func mouseUp(with event: NSEvent) {
        track(event)
        if case .selecting(let start, let previous) = drag, isAdjusting, isClick(from: start) {
            selection = previous
        }
        if let sketch {
            record(marks)
            marks.append(sketch)
            self.sketch = nil
        }
        switch drag {
        case .movingLabel(_, _, let before), .resizingLabel(_, _, _, let before):
            if marks != before { record(before) }
        default:
            break
        }
        drag = nil
        if isAdjusting {
            isAdjusting = false
            selectionDidChange()
        }
        updateCursor()
    }

    override func mouseMoved(with event: NSEvent) {
        track(event)
        updateCursor()
    }

    override func cursorUpdate(with event: NSEvent) {
        track(event)
        updateCursor()
    }

    override func flagsChanged(with event: NSEvent) {
        isShiftDown = event.modifierFlags.contains(.shift)
        updateSketch()
    }

    /// Scrolling up makes the tool larger. Every point changes the size by the same share, which suits
    /// a wheel, a trackpad and the long smoothed deltas of scroll utilities alike.
    ///
    /// `isDirectionInvertedFromDevice` is of no use here: utilities that turn the direction round for
    /// the mouse only leave it as it was.
    override func scrollWheel(with event: NSEvent) {
        let labelTool: Tool? = selectedLabel != nil && drag == nil ? .text : nil
        guard let tool = tool ?? labelTool, event.momentumPhase.isEmpty else { return }
        var points = event.scrollingDeltaY
        if !event.hasPreciseScrollingDeltas, points != 0 {
            // One notch of a plain wheel, whose delta depends on how fast it turns.
            points = CGFloat(signOf: points, magnitudeOf: 100)
        }
        let current = preferences[keyPath: tool.size]
        let size = min(max(current * exp(points / 500), tool.sizeRange.lowerBound), tool.sizeRange.upperBound)
        guard size != current else { return }
        preferences[keyPath: tool.size] = size
        styleDidChange()
    }

    /// Whole points, so that straight edges stay sharp. The preference keeps the fraction, or slow
    /// scrolling would never get anywhere.
    private func size(of tool: Tool) -> CGFloat {
        preferences[keyPath: tool.size].rounded()
    }

    private func track(_ event: NSEvent) {
        pointer = convert(event.locationInWindow, from: nil)
        isShiftDown = event.modifierFlags.contains(.shift)
    }

    private func offset(from start: CGPoint) -> CGVector {
        CGVector(dx: pointer.x - start.x, dy: pointer.y - start.y)
    }

    private func isClick(from start: CGPoint) -> Bool {
        max(abs(pointer.x - start.x), abs(pointer.y - start.y)) < 4
    }
}

// MARK: - Marks

extension OverlayView {
    @objc func chooseTool(_ sender: NSButton) {
        let chosen = toolbars.tool(of: sender)
        endTyping()
        selectLabel(nil)
        activate(chosen == tool ? nil : chosen)
        updateCursor()
    }

    @objc func chooseColor(_ sender: NSColorWell) {
        // The system palette has a "no colour" field, which would draw nothing.
        sender.color = sender.color.withAlphaComponent(1)
        preferences.color = sender.color
        styleDidChange()
    }

    private func activate(_ tool: Tool?) {
        self.tool = tool
        toolbars.activeTool = tool
    }

    private func styleDidChange() {
        typing?.entry.setStyle(color: preferences.color, fontSize: size(of: .text))
        restyleLabel()
        updateLabelBox()
        updateSketch()
        updateCursor()
    }

    private func updateSketch() {
        guard case .drawing(let points) = drag, let tool else { return }
        sketch = tool.shape(through: points, isConstrained: isShiftDown).map {
            Annotation(shape: $0, color: preferences.color, size: size(of: tool))
        }
        canvas.show(marks: marks + [sketch].compactMap(\.self))
    }

    /// Makes the change from `before` to the marks as they are, or are about to be, one undo step.
    private func record(_ before: [Annotation]) {
        past.append(before)
        future = []
        isRestyling = false
        updateUndoButton()
    }

    private func beginTyping() {
        let entry = TextEntry(
            at: pointer, wrappingAt: bounds.maxX, color: preferences.color, fontSize: size(of: .text))
        begin(Typing(entry: entry, index: marks.count, before: marks))
    }

    private func begin(_ typing: Typing) {
        typing.entry.delegate = self
        addSubview(typing.entry, positioned: .above, relativeTo: canvas)
        window?.makeFirstResponder(typing.entry)
        self.typing = typing
        updateLabelBox()
        updateUndoButton()
    }

    /// Leaves the text selected and no tool active.
    private func endTyping() {
        guard let typing else { return }
        self.typing = nil
        let text = typing.entry.annotation
        if let text { marks.insert(text, at: typing.index) }
        if marks != typing.before { record(typing.before) }
        canvas.show(marks: marks)
        window?.makeFirstResponder(self)
        typing.entry.removeFromSuperview()
        activate(nil)
        selectLabel(text == nil ? nil : typing.index)
        updateUndoButton()
    }

    private var canUndo: Bool { typing?.entry.undoManager?.canUndo ?? !past.isEmpty }
    private var canRedo: Bool { typing?.entry.undoManager?.canRedo ?? !future.isEmpty }

    private func updateUndoButton() {
        toolbars.canUndo = canUndo
    }
}

// MARK: - Labels

extension OverlayView {
    /// The topmost text at `point`.
    private func label(at point: CGPoint) -> Int? {
        marks.lastIndex { $0.textFrame?.insetBy(dx: -4, dy: -2).contains(point) == true }
    }

    /// The colour well and the next text take the style of the selected one.
    private func selectLabel(_ label: Int?) {
        if label != selectedLabel { isRestyling = false }
        selectedLabel = label
        if let label {
            preferences.color = marks[label].color
            preferences.fontSize = marks[label].size
            toolbars.colorWell.color = preferences.color
        }
        updateLabelBox()
    }

    private func updateLabelBox() {
        if let entry = typing?.entry {
            labelBox.show(around: entry.frame, hasHandles: entry.annotation != nil)
        } else if let selectedLabel, let frame = marks[selectedLabel].textFrame {
            labelBox.show(around: frame, hasHandles: true)
        } else {
            labelBox.isHidden = true
        }
    }

    private func edit(_ label: Int) {
        selectLabel(label)
        let mark = marks[label]
        guard case .text(let text, let origin) = mark.shape, let frame = mark.textFrame else { return }
        // A text moved towards the edge of the display keeps its lines.
        let width = max(bounds.maxX - origin.x, ceil(frame.width) + 1)
        let entry = TextEntry(text, origin: origin, width: width, color: mark.color, fontSize: mark.size)
        let before = marks
        marks.remove(at: label)
        canvas.show(marks: marks)
        selectedLabel = nil
        activate(.text)
        begin(Typing(entry: entry, index: label, before: before))
        let caret = entry.characterIndexForInsertion(at: entry.convert(pointer, from: self))
        entry.setSelectedRange(NSRange(location: caret, length: 0))
    }

    /// The point it is held by stays inside the selection, or the text could get lost.
    private func moveLabel(_ label: Int, of before: [Annotation], from start: CGPoint) {
        guard let area = selection?.rect, case .text(let text, let origin) = before[label].shape else {
            return
        }
        let x = min(max(pointer.x, area.minX), area.maxX) - start.x
        let y = min(max(pointer.y, area.minY), area.maxY) - start.y
        marks[label].shape = .text(
            text, at: CGPoint(x: (origin.x + x).rounded(), y: (origin.y + y).rounded()))
        canvas.show(marks: marks)
        updateLabelBox()
    }

    /// Changes the font size so that the corner follows the pointer and the opposite one stays in place.
    private func resizeLabel(
        _ label: Int, of before: [Annotation], _ corner: Selection.Edges, by offset: CGVector
    ) {
        var mark = before[label]
        guard case .text(let text, let origin) = mark.shape, let old = mark.textFrame else { return }
        let dx = corner.contains(.left) ? -offset.dx : offset.dx
        let dy = corner.contains(.top) ? -offset.dy : offset.dy
        let growth = (dx * old.width + dy * old.height) / (old.width * old.width + old.height * old.height)
        let sizes = Preferences.fontSizes
        mark.size = min(max(mark.size * (1 + growth), sizes.lowerBound), sizes.upperBound).rounded()
        guard let new = mark.textFrame else { return }
        mark.shape = .text(
            text,
            at: CGPoint(
                x: corner.contains(.left) ? (old.maxX - new.width).rounded() : origin.x,
                y: corner.contains(.top) ? (old.maxY - new.height).rounded() : origin.y))
        marks[label] = mark
        preferences.fontSize = mark.size
        canvas.show(marks: marks)
        updateLabelBox()
    }

    private func restyleLabel() {
        guard let selectedLabel else { return }
        var mark = marks[selectedLabel]
        mark.color = preferences.color
        mark.size = size(of: .text)
        guard mark != marks[selectedLabel] else { return }
        if !isRestyling { record(marks) }
        isRestyling = true
        marks[selectedLabel] = mark
        canvas.show(marks: marks)
    }

    private func deleteLabel(_ label: Int) {
        selectLabel(nil)
        record(marks)
        marks.remove(at: label)
        canvas.show(marks: marks)
    }
}

extension OverlayView: NSTextViewDelegate {
    func textDidChange(_ notification: Notification) {
        updateLabelBox()
        updateUndoButton()
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(cancelOperation(_:)) else { return false }
        endTyping()
        updateCursor()
        return true
    }
}

// MARK: - Commands

extension OverlayView: NSUserInterfaceValidations {
    func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)): canUndo
        case #selector(redo(_:)): canRedo
        case #selector(copy(_:)), #selector(saveDocument(_:)), #selector(printDocument(_:)): selection != nil
        default: true
        }
    }

    @objc func copy(_ sender: Any?) {
        delegate?.overlay(self, perform: .copy)
    }

    @objc func saveDocument(_ sender: Any?) {
        delegate?.overlay(self, perform: .save)
    }

    @objc func printDocument(_ sender: Any?) {
        delegate?.overlay(self, perform: .print)
    }

    @objc func share(_ sender: NSButton) {
        delegate?.overlay(self, perform: .share(anchor: sender))
    }

    @objc func close(_ sender: Any?) {
        delegate?.overlay(self, perform: .close)
    }

    /// While text is typed the text view handles Esc itself.
    override func cancelOperation(_ sender: Any?) {
        close(sender)
    }

    @objc func undo(_ sender: Any?) {
        guard drag == nil else { return }
        if let edits = typing?.entry.undoManager {
            edits.undo()
        } else if let before = past.popLast() {
            future.append(marks)
            goTo(before)
        }
        updateUndoButton()
    }

    @objc func redo(_ sender: Any?) {
        guard drag == nil else { return }
        if let edits = typing?.entry.undoManager {
            edits.redo()
        } else if let after = future.popLast() {
            past.append(marks)
            goTo(after)
        }
        updateUndoButton()
    }

    private func goTo(_ marks: [Annotation]) {
        selectLabel(nil)
        isRestyling = false
        self.marks = marks
        canvas.show(marks: marks)
    }

    override func selectAll(_ sender: Any?) {
        delegate?.overlayDidStartSelection(self)
        selection = Selection(
            from: .zero, to: CGPoint(x: bounds.maxX, y: bounds.maxY), display: bounds.size, scale: scale)
        selectionDidChange()
        updateCursor()
    }

    override func keyDown(with event: NSEvent) {
        let step = (event.modifierFlags.contains(.shift) ? 10 : 1) / scale
        switch event.specialKey {
        case .delete, .backspace, .deleteForward:
            if let selectedLabel, drag == nil { deleteLabel(selectedLabel) }
        case .leftArrow: nudge(CGVector(dx: -step, dy: 0))
        case .rightArrow: nudge(CGVector(dx: step, dy: 0))
        case .upArrow: nudge(CGVector(dx: 0, dy: -step))
        case .downArrow: nudge(CGVector(dx: 0, dy: step))
        default: interpretKeyEvents([event])
        }
    }

    private func nudge(_ offset: CGVector) {
        guard let moved = selection?.moved(by: offset) else { return }
        selection = moved
        selectionDidChange()
        updateCursor()
    }
}

// MARK: - Pointer

extension OverlayView {
    private func updateCursor() {
        cursor.set()
    }

    private var cursor: NSCursor {
        switch drag {
        case .selecting: return .crosshair
        case .moving: return .closedHand
        case .resizing(let original, let edges, let start):
            return Self.resizeCursor(for: original.resized(edges, by: offset(from: start)).edges)
        case .drawing: return brushCursor
        case .movingLabel: return .closedHand
        case .resizingLabel(_, let corner, _, _): return Self.resizeCursor(for: corner)
        case nil: break
        }
        if !toolbars.isHidden,
            [toolbars.tools, toolbars.actions].contains(where: { $0.frame.contains(pointer) })
        {
            return .arrow
        }
        if let corner = labelBox.corner(at: pointer) { return Self.resizeCursor(for: corner) }
        if let typing {
            // A click beside the text only finishes it.
            return typing.entry.frame.contains(pointer) ? .iBeam : .arrow
        }

        switch selection?.part(at: pointer, handlesOnly: tool != nil) {
        case nil: return .crosshair
        case .edges(let edges): return Self.resizeCursor(for: edges)
        case .inside: return tool == nil ? .openHand : brushCursor
        case .outside: return tool == nil ? .crosshair : .arrow
        }
    }

    private static func resizeCursor(for edges: Selection.Edges) -> NSCursor {
        .frameResize(position: NSCursor.FrameResizePosition(rawValue: edges.rawValue)!, directions: .all)
    }

    /// The pointer of a tool shows what a click with it leaves: a dot of its colour and width. A small
    /// dot has a cross around it, because it would be hard to find on a large display.
    private var brushCursor: NSCursor {
        guard let tool, tool != .text else { return .iBeam }
        let color = preferences.color
        let size = size(of: tool)
        if let brush, brush.tool == tool, brush.color == color, brush.size == size { return brush.cursor }

        let arm: CGFloat = size < 10 ? 6 : 0
        let side = ceil(size) + 4 + 2 * arm
        let center = CGPoint(x: side / 2, y: side / 2)
        let cross = CGMutablePath()
        if arm > 0 {
            let inner = size / 2 + 2
            for angle in stride(from: 0, to: 2 * CGFloat.pi, by: .pi / 2) {
                let turned = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle)
                cross.move(to: CGPoint(x: inner, y: 0), transform: turned)
                cross.addLine(to: CGPoint(x: inner + arm, y: 0), transform: turned)
            }
        }
        let dot = Annotation(
            shape: tool == .marker ? .marker([center]) : .pencil([center]), color: color, size: size)
        let image = NSImage(size: CGSize(width: side, height: side), flipped: true) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            dot.draw(in: context)
            // Light lines with a dark edge, so that one of them shows on any background.
            context.setStrokeColor(CGColor(gray: 0, alpha: 0.6))
            context.setLineWidth(3)
            context.addPath(cross)
            context.strokePath()
            context.setLineWidth(1)
            context.strokeEllipse(in: dot.bounds.insetBy(dx: -1.5, dy: -1.5))
            context.setStrokeColor(.white)
            context.strokeEllipse(in: dot.bounds.insetBy(dx: -0.5, dy: -0.5))
            context.addPath(cross)
            context.strokePath()
            return true
        }
        let cursor = NSCursor(image: image, hotSpot: center)
        brush = (tool, color, size, cursor)
        return cursor
    }
}
