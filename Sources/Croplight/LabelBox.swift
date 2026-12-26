import AppKit

/// The box around the text that is being typed or is selected, with a handle in each corner.
final class LabelBox: NSView {
    private static let corners: [Selection.Edges] = [
        [.top, .left], [.top, .right], [.bottom, .left], [.bottom, .right],
    ]
    private static let handleSize: CGFloat = 8
    private static let gap = CGSize(width: 6, height: 4)

    private var hasHandles = false

    init() {
        super.init(frame: .zero)
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(around text: CGRect, hasHandles: Bool) {
        self.hasHandles = hasHandles
        let margin = Self.handleSize / 2
        frame = text.insetBy(dx: -Self.gap.width - margin, dy: -Self.gap.height - margin)
        isHidden = false
        needsDisplay = true
    }

    /// The corner whose handle is at `point`, in the coordinates of the superview.
    func corner(at point: CGPoint) -> Selection.Edges? {
        guard !isHidden, hasHandles else { return nil }
        let reach: CGFloat = 6
        return Self.corners.first {
            let handle = position(of: $0)
            return abs(frame.minX + handle.x - point.x) <= reach
                && abs(frame.minY + handle.y - point.y) <= reach
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlAccentColor.setStroke()
        NSBezierPath(rect: border).stroke()
        guard hasHandles else { return }
        NSColor.white.setFill()
        for corner in Self.corners {
            let center = position(of: corner)
            let side = Self.handleSize - 1
            let handle = NSBezierPath(
                rect: CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side))
            handle.fill()
            handle.stroke()
        }
    }

    private var border: CGRect {
        bounds.insetBy(dx: Self.handleSize / 2, dy: Self.handleSize / 2)
    }

    private func position(of corner: Selection.Edges) -> CGPoint {
        CGPoint(
            x: corner.contains(.left) ? border.minX : border.maxX,
            y: corner.contains(.top) ? border.minY : border.maxY)
    }
}
