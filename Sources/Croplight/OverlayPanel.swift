import AppKit

/// Covers one display, menu bar and Dock included, with its frozen image. Takes the keyboard without
/// activating the app.
final class OverlayPanel: NSPanel {
    let overlay: OverlayView

    init(screen: NSScreen, image: CGImage, preferences: Preferences) {
        overlay = OverlayView(
            display: image, scale: CGFloat(image.width) / screen.frame.width, preferences: preferences)
        super.init(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        // Above the menu bar and the Dock. Any higher and the share menu would open underneath.
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        // The image is in the display's own colour space: a matching window shows it unconverted.
        colorSpace = screen.colorSpace
        isOpaque = true
        hasShadow = false
        isMovable = false
        animationBehavior = .none
        hidesOnDeactivate = false
        // Another app stays active under the overlay.
        allowsToolTipsWhenApplicationIsInactive = true
        isReleasedWhenClosed = false
        contentView = overlay
        makeFirstResponder(overlay)
    }

    override var canBecomeKey: Bool { true }

    /// AppKit would otherwise move the panel below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
