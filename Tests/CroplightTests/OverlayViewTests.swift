import AppKit
import Testing

@testable import Croplight

/// An overlay of 800 × 600 points in a window that is never ordered in. The top half of the
/// frozen image is white, the bottom half is blue.
private final class Screen: OverlayViewDelegate {
    let overlay: OverlayView
    let window: NSWindow
    let preferences: Preferences
    /// A path, because removing a suite with a plain name leaves its file in ~/Library/Preferences.
    private let suite = FileManager.default.temporaryDirectory
        .appending(path: "croplight-tests-\(UUID().uuidString)").path
    private var pressed: NSView?
    var actions: [String] = []
    var startedSelections = 0

    init() {
        preferences = Preferences(defaults: UserDefaults(suiteName: suite)!)
        preferences.color = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        let image = Bitmap(width: 800, height: 600)
        image.context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        image.context.fill(CGRect(x: 0, y: 0, width: 800, height: 300))
        image.context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        image.context.fill(CGRect(x: 0, y: 300, width: 800, height: 300))
        overlay = OverlayView(display: image.image, scale: 2, preferences: preferences)
        window = NSWindow(
            contentRect: overlay.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = overlay
        window.makeFirstResponder(overlay)
        overlay.delegate = self
    }

    deinit {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(atPath: suite + ".plist")
    }

    func overlayDidStartSelection(_ overlay: OverlayView) {
        startedSelections += 1
    }

    func overlay(_ overlay: OverlayView, perform action: OverlayView.Action) {
        switch action {
        case .copy: actions.append("copy")
        case .save: actions.append("save")
        case .print: actions.append("print")
        case .share: actions.append("share")
        case .close: actions.append("close")
        }
    }

    var selection: CGRect? { overlay.screenshot?.selection }
    var marks: [Annotation] { overlay.screenshot?.annotations ?? [] }

    func drag(_ points: (CGFloat, CGFloat)..., holding modifiers: NSEvent.ModifierFlags = []) {
        send(.leftMouseDown, at: points[0], modifiers)
        for point in points.dropFirst() { send(.leftMouseDragged, at: point, modifiers) }
        send(.leftMouseUp, at: points[points.count - 1], modifiers)
    }

    func click(_ x: CGFloat, _ y: CGFloat) {
        drag((x, y))
    }

    func doubleClick(_ x: CGFloat, _ y: CGFloat) {
        click(x, y)
        send(.leftMouseDown, at: (x, y), clicks: 2)
        send(.leftMouseUp, at: (x, y), clicks: 2)
    }

    /// Selects an area, and leaves "Label" at 20 points in it, its first line centred on y = 200.
    func placeLabel() {
        preferences.fontSize = 20
        drag((200, 100), (700, 500))
        choose("Text")
        click(300, 200)
        type("Label")
        click(600, 450)
    }

    var label: (text: String, origin: CGPoint, size: CGFloat)? {
        guard let mark = marks.last, case .text(let text, let origin) = mark.shape else { return nil }
        return (text, origin, mark.size)
    }

    /// Goes straight to the view: a window that is not on screen drops mouse events.
    func send(
        _ type: NSEvent.EventType, at point: (CGFloat, CGFloat), _ modifiers: NSEvent.ModifierFlags = [],
        clicks: Int = 1
    ) {
        let event = NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.0, y: 600 - point.1), modifierFlags: modifiers,
            timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks,
            pressure: 1)!
        switch type {
        case .leftMouseDown:
            pressed = overlay.hitTest(event.locationInWindow)
            pressed?.mouseDown(with: event)
        case .leftMouseDragged: pressed?.mouseDragged(with: event)
        default: pressed?.mouseUp(with: event)
        }
    }

    func press(_ characters: String, keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags = []) {
        window.firstResponder?.keyDown(
            with: NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode)!)
    }

    func pressEscape() {
        press("\u{1b}", keyCode: 53)
    }

    func scroll(_ amount: Int32, unit: CGScrollEventUnit) {
        let event = CGEvent(
            scrollWheelEvent2Source: nil, units: unit, wheelCount: 1, wheel1: amount, wheel2: 0, wheel3: 0)!
        // Otherwise the event has the keys that are down right now, and ⇧ makes scrolling horizontal.
        event.flags = []
        overlay.scrollWheel(with: NSEvent(cgEvent: event)!)
    }

    func button(_ title: String) -> NSButton {
        func find(in view: NSView) -> NSButton? {
            if let button = view as? NSButton, button.toolTip == title { return button }
            return view.subviews.lazy.compactMap(find).first
        }
        return find(in: overlay)!
    }

    func choose(_ tool: String) {
        button(tool).performClick(nil)
    }

    func type(_ text: String) {
        (window.firstResponder as? NSTextView)?.insertText(
            text, replacementRange: NSRange(location: NSNotFound, length: 0))
    }

    func render() -> Bitmap {
        window.displayIfNeeded()
        CATransaction.flush()
        let bitmap = Bitmap(width: 800, height: 600)
        overlay.layer?.render(in: bitmap.context)
        return bitmap
    }
}

// MARK: - Selecting

@Test func draggingSelectsAnArea() {
    let screen = Screen()
    #expect(screen.selection == nil)
    screen.drag((500, 400), (300, 300), (200, 100))
    #expect(screen.selection == CGRect(x: 200, y: 100, width: 300, height: 300))
    #expect(screen.startedSelections == 1)
}

@Test func aClickSelectsNothing() {
    let screen = Screen()
    screen.drag((500, 400), (502, 401))
    #expect(screen.selection == nil)
    #expect(screen.startedSelections == 0)
}

@Test func aClickOutsideKeepsTheSelection() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.drag((700, 500), (760, 560), (701, 501))
    #expect(screen.selection == CGRect(x: 200, y: 100, width: 300, height: 300))
}

@Test func draggingInsideMovesTheSelection() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.drag((300, 200), (320, 190))
    #expect(screen.selection == CGRect(x: 220, y: 90, width: 300, height: 300))
}

@Test func aHandleCanBeDraggedAcrossTheOppositeEdge() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.drag((500, 250), (300, 250), (150, 250))
    #expect(screen.selection == CGRect(x: 150, y: 100, width: 50, height: 300))
}

@Test func arrowKeysMoveByPixels() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.press("\u{F703}", keyCode: 124, .numericPad)
    screen.press("\u{F701}", keyCode: 125, [.numericPad, .shift])
    #expect(screen.selection == CGRect(x: 200.5, y: 105, width: 300, height: 300))
}

@Test func barsHideWhileTheSelectionChanges() {
    let screen = Screen()
    let copy = screen.button("Copy ⌘C")
    #expect(copy.isHiddenOrHasHiddenAncestor)
    screen.send(.leftMouseDown, at: (200, 100))
    screen.send(.leftMouseDragged, at: (500, 400))
    #expect(copy.isHiddenOrHasHiddenAncestor)
    screen.send(.leftMouseUp, at: (500, 400))
    #expect(!copy.isHiddenOrHasHiddenAncestor)
}

@Test func clearingTheSelectionHidesTheBars() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.overlay.clearSelection()
    #expect(screen.selection == nil)
    #expect(screen.button("Copy ⌘C").isHiddenOrHasHiddenAncestor)
}

/// Merely deactivating a colour well makes AppKit create the colour panel, which costs 20 MB.
@Test func closingDoesNotCreateTheColorPanel() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.window.close()
    #expect(!NSColorPanel.sharedColorPanelExists)
}

// MARK: - Drawing

@Test func aToolDrawsInsideAndStaysOn() throws {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Line")
    screen.drag((250, 150), (350, 300))
    screen.drag((250, 300), (350, 150))
    #expect(screen.marks.count == 2)
    #expect(screen.selection == CGRect(x: 200, y: 100, width: 300, height: 300))
    guard case .line(let start, let end) = try #require(screen.marks.first).shape else {
        Issue.record("not a line")
        return
    }
    #expect(start == CGPoint(x: 250, y: 150))
    #expect(end == CGPoint(x: 350, y: 300))
}

@Test func aPressOutsideWithAToolDoesNothing() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Pencil")
    screen.drag((600, 450), (700, 550))
    #expect(screen.marks.isEmpty)
    #expect(screen.selection == CGRect(x: 200, y: 100, width: 300, height: 300))
}

@Test func choosingTheActiveToolTurnsItOff() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Pencil")
    screen.choose("Pencil")
    screen.drag((300, 200), (310, 200))
    #expect(screen.marks.isEmpty)
    #expect(screen.selection?.minX == 210)
}

@Test func undoAndRedoStepThroughMarks() {
    let screen = Screen()
    let undo = screen.button("Undo ⌘Z")
    screen.drag((200, 100), (500, 400))
    screen.choose("Line")
    #expect(!undo.isEnabled)
    screen.drag((250, 150), (350, 300))
    screen.drag((250, 300), (350, 150))

    undo.performClick(nil)
    #expect(screen.marks.count == 1)
    screen.overlay.redo(nil)
    #expect(screen.marks.count == 2)
    screen.overlay.undo(nil)
    screen.overlay.undo(nil)
    #expect(screen.marks.isEmpty)
    #expect(!undo.isEnabled)
}

@Test func shiftMakesASquareAndALevelLine() throws {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Rectangle")
    screen.drag((400, 300), (340, 280), holding: .shift)
    screen.choose("Line")
    screen.drag((250, 200), (350, 210), holding: .shift)
    guard case .rectangle(let rect) = screen.marks[0].shape, case .line(_, let end) = screen.marks[1].shape
    else {
        Issue.record("unexpected shapes")
        return
    }
    #expect(rect == CGRect(x: 340, y: 240, width: 60, height: 60))
    #expect(abs(end.x - 350) < 0.001 && abs(end.y - 200) < 0.001)
}

@Test func scrollingChangesTheSizeOfTheToolWithinItsLimits() {
    let screen = Screen()
    screen.preferences.lineWidth = 3
    screen.drag((200, 100), (500, 400))
    screen.scroll(1, unit: .line)
    #expect(screen.preferences.lineWidth == 3)

    screen.choose("Line")
    screen.scroll(1, unit: .line)
    #expect(abs(screen.preferences.lineWidth - 3.664) < 0.001)
    screen.drag((250, 200), (450, 200))
    #expect(screen.overlay.screenshot?.annotations.last?.size == 4)

    // As many points as one notch counts for, however they are split up.
    for _ in 0..<50 { screen.scroll(2, unit: .pixel) }
    #expect(abs(screen.preferences.lineWidth - 4.475) < 0.001)

    for _ in 0..<40 { screen.scroll(-1, unit: .line) }
    #expect(screen.preferences.lineWidth == 1)
}

@Test func marksStayWhereTheyAreWhenTheSelectionMoves() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Line")
    screen.drag((250, 200), (450, 200))
    screen.choose("Line")
    screen.drag((300, 300), (400, 300))
    #expect(screen.selection == CGRect(x: 300, y: 100, width: 300, height: 300))

    let isRed = { (pixel: [Int]) in pixel[0] > 200 && pixel[1] < 60 && pixel[2] < 60 }
    let line = screen.render().area(where: isRed)
    // Clipped at the left edge of the selection; the round cap ends half a line width after x = 450.
    #expect(line == CGRect(x: 300, y: 198.5, width: 151.5, height: 3))
}

@Test func onlyTheSelectionIsLit() {
    let screen = Screen()
    #expect((120...135).contains(screen.render().pixel(400, 100)[0]))
    screen.drag((200, 100), (500, 400))
    let picture = screen.render()
    #expect(picture.pixel(250, 150) == [255, 255, 255, 255])
    #expect(picture.pixel(250, 390) == [0, 0, 255, 255])
    #expect((120...135).contains(picture.pixel(100, 150)[0]))
    #expect((120...135).contains(picture.pixel(100, 500)[2]))
}

// MARK: - Typing

@Test func escapeKeepsTypedText() throws {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Text")
    screen.click(250, 200)
    screen.type("Привет")
    #expect(screen.marks.count == 1)
    screen.pressEscape()
    #expect(screen.window.firstResponder === screen.overlay)
    #expect(screen.actions.isEmpty)
    guard case .text(let text, _) = try #require(screen.marks.first).shape else {
        Issue.record("not a text")
        return
    }
    #expect(text == "Привет")
    screen.pressEscape()
    #expect(screen.actions == ["close"])
}

@Test func emptyTextLeavesNoMark() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Text")
    screen.click(250, 200)
    screen.type(" \n")
    screen.click(400, 350)
    #expect(screen.marks.isEmpty)
    #expect(screen.window.firstResponder === screen.overlay)
}

@Test func textDoesNotMoveWhenTypingEnds() {
    let screen = Screen()
    screen.preferences.fontSize = 25
    screen.drag((200, 100), (780, 280))
    screen.choose("Text")
    screen.click(600, 140)
    screen.type("Several words that wrap\nбуквы")
    let isRed = { (pixel: [Int]) in pixel[0] > 200 && pixel[1] < 60 && pixel[2] < 60 }
    let typed = screen.render().area(where: isRed)
    screen.pressEscape()
    #expect(typed.height > 70)
    #expect(screen.render().area(where: isRed) == typed)
}

@Test func finishingATextPutsTheToolAway() {
    let screen = Screen()
    screen.placeLabel()
    #expect(screen.label?.text == "Label")
    screen.click(400, 400)
    #expect(screen.marks.count == 1)
    #expect(screen.window.firstResponder === screen.overlay)
    screen.drag((400, 400), (410, 400))
    #expect(screen.selection?.minX == 210)
}

@Test func draggingATextMovesItAndNotTheSelection() throws {
    let screen = Screen()
    screen.placeLabel()
    let start = try #require(screen.label).origin
    screen.drag((310, 200), (350, 260), (360, 280))
    #expect(screen.label?.origin == CGPoint(x: start.x + 50, y: start.y + 80))
    #expect(screen.selection == CGRect(x: 200, y: 100, width: 500, height: 400))
    screen.overlay.undo(nil)
    #expect(screen.label?.origin == start)
    screen.overlay.redo(nil)
    #expect(screen.label?.origin == CGPoint(x: start.x + 50, y: start.y + 80))
}

@Test func aTextCannotBeDraggedOutOfTheSelection() throws {
    let screen = Screen()
    screen.placeLabel()
    let start = try #require(screen.label).origin
    screen.drag((310, 200), (780, 590))
    #expect(screen.label?.origin == CGPoint(x: start.x + 390, y: start.y + 300))
}

@Test func doubleClickingATextEditsItInPlace() throws {
    let screen = Screen()
    screen.placeLabel()
    screen.choose("Line")
    screen.drag((250, 300), (350, 300))
    screen.choose("Line")
    let start = try #require(screen.marks.first)
    screen.doubleClick(310, 200)
    let entry = try #require(screen.window.firstResponder as? NSTextView)
    #expect(entry.string == "Label")
    #expect(screen.marks.first == start)
    entry.setSelectedRange(NSRange(location: 5, length: 0))
    screen.type("s")
    screen.pressEscape()
    #expect(screen.marks.count == 2)
    #expect(screen.marks.first?.shape == .text("Labels", at: CGPoint(x: 300, y: start.textFrame!.minY)))
    screen.overlay.undo(nil)
    #expect(screen.marks.first == start)
}

@Test func openingATextWithoutAChangeIsNoUndoStep() {
    let screen = Screen()
    screen.placeLabel()
    screen.doubleClick(310, 200)
    screen.pressEscape()
    screen.overlay.undo(nil)
    #expect(screen.marks.isEmpty)
}

@Test func emptyingATextRemovesIt() throws {
    let screen = Screen()
    screen.placeLabel()
    screen.doubleClick(310, 200)
    let entry = try #require(screen.window.firstResponder as? NSTextView)
    entry.selectAll(nil)
    screen.type("")
    screen.pressEscape()
    #expect(screen.marks.isEmpty)
    screen.overlay.undo(nil)
    #expect(screen.label?.text == "Label")
}

@Test func pullingACornerResizesTheTextFromTheOppositeOne() throws {
    let screen = Screen()
    screen.placeLabel()
    screen.click(310, 200)
    let old = try #require(screen.marks.first?.textFrame)
    // The handles sit 6 points beside and 4 points above or below the text.
    screen.drag(
        (old.maxX + 6, old.maxY + 4), (old.maxX + 20, old.maxY + 10),
        (old.maxX + 6 + old.width, old.maxY + 4 + old.height))
    #expect(screen.label?.size == 40)
    #expect(screen.label?.origin == old.origin)
    #expect(screen.preferences.fontSize == 40)
    screen.overlay.undo(nil)
    #expect(screen.label?.size == 20)

    screen.click(310, 200)
    screen.drag((old.minX - 6, old.minY - 4), (old.minX - 6 - old.width, old.minY - 4 - old.height))
    let new = try #require(screen.marks.first?.textFrame)
    #expect(screen.label?.size == 40)
    #expect(abs(new.maxX - old.maxX) <= 0.5 && abs(new.maxY - old.maxY) <= 0.5)
}

@Test func aCornerCanBePulledWhileTyping() throws {
    let screen = Screen()
    screen.preferences.fontSize = 20
    screen.drag((200, 100), (700, 500))
    screen.choose("Text")
    screen.click(300, 200)
    screen.type("Label")
    let old = try #require(screen.window.firstResponder as? NSTextView).frame
    screen.drag((old.maxX + 6, old.maxY + 4), (old.maxX + 6 + old.width, old.maxY + 4 + old.height))
    #expect(try #require(screen.label).size >= 39)
    #expect(screen.label?.origin == old.origin)
}

@Test func scrollingResizesTheSelectedTextInOneUndoStep() {
    let screen = Screen()
    screen.placeLabel()
    screen.click(310, 200)
    screen.scroll(1, unit: .line)
    screen.scroll(1, unit: .line)
    #expect(screen.label?.size == 30)
    screen.overlay.undo(nil)
    #expect(screen.label?.size == 20)
}

@Test func deleteRemovesOnlyTheSelectedText() {
    let screen = Screen()
    screen.placeLabel()
    screen.press("\u{7f}", keyCode: 51)
    #expect(screen.marks.count == 1)
    screen.click(310, 200)
    screen.press("\u{7f}", keyCode: 51)
    #expect(screen.marks.isEmpty)
    screen.overlay.undo(nil)
    #expect(screen.label?.text == "Label")
}

@Test func undoWhileTypingActsOnTheText() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Line")
    screen.drag((250, 300), (350, 300))
    screen.choose("Text")
    screen.click(250, 200)
    screen.type("word")
    screen.overlay.undo(nil)
    #expect((screen.window.firstResponder as? NSTextView)?.string == "")
    #expect(screen.marks.count == 1)
}

@Test func undoneLettersTakeTheCurrentStyle() throws {
    let screen = Screen()
    screen.preferences.fontSize = 18
    screen.drag((200, 100), (500, 400))
    screen.choose("Text")
    screen.click(250, 200)
    let entry = try #require(screen.window.firstResponder as? NSTextView)
    let edits = try #require(entry.undoManager)
    edits.groupsByEvent = false
    edits.beginUndoGrouping()
    screen.type("word")
    edits.endUndoGrouping()
    edits.beginUndoGrouping()
    entry.deleteBackward(nil)
    edits.endUndoGrouping()
    screen.scroll(1, unit: .line)
    screen.overlay.undo(nil)

    let text = try #require(entry.textStorage)
    var sizes: [CGFloat] = []
    text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { font, _, _ in
        if let font = font as? NSFont { sizes.append(font.pointSize) }
    }
    #expect(text.string == "word")
    #expect(sizes == [22])
}

@Test func copyWhileTypingTakesTheScreenshot() throws {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Text")
    screen.click(250, 200)
    screen.type("word")
    let entry = try #require(screen.window.firstResponder as? NSTextView)

    let copy = NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    copy.target = entry
    let menu = NSMenu()
    menu.addItem(copy)
    menu.update()
    #expect(copy.isEnabled)

    entry.copy(nil)
    #expect(screen.actions == ["copy"])
    #expect(screen.marks.count == 1)
}

@Test func aLongTextIsDrawnOnlyAsFarAsTheDisplayGoes() {
    let screen = Screen()
    screen.drag((200, 100), (500, 400))
    screen.choose("Text")
    screen.click(250, 200)
    screen.type(String(repeating: "line\n", count: 500))
    screen.pressEscape()

    func tallest(_ layer: CALayer) -> CGFloat {
        (layer.sublayers ?? []).map(tallest).reduce(layer.bounds.height, max)
    }
    #expect(screen.marks.count == 1)
    #expect(screen.overlay.layer.map(tallest) == 600)
}

// MARK: - Commands

@Test func theCopyCommandReachesTheDelegate() {
    let screen = Screen()
    let copy = NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    #expect(!screen.overlay.validateUserInterfaceItem(copy))
    screen.drag((200, 100), (500, 400))
    #expect(screen.overlay.validateUserInterfaceItem(copy))
    screen.window.firstResponder?.tryToPerform(#selector(NSText.copy(_:)), with: nil)
    #expect(screen.actions == ["copy"])
}

@Test func selectAllTakesTheWholeDisplay() {
    let screen = Screen()
    screen.window.firstResponder?.tryToPerform(#selector(NSText.selectAll(_:)), with: nil)
    #expect(screen.selection == CGRect(x: 0, y: 0, width: 800, height: 600))
}
