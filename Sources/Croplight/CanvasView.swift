import AppKit

/// Everything on the overlay that is not a control: the frozen image, the dim around the
/// selection, its border and handles, the marks and the size badge.
///
/// Built from layers, so a mouse move only changes frames. Nothing is drawn again except the mark
/// being made.
final class CanvasView: NSView {
    private let shades = (0..<4).map { _ in CALayer() }
    private let edges = (0..<4).map { _ in CAShapeLayer() }
    private let handles = (0..<8).map { _ in CALayer() }
    /// Clips the marks to the selection. Its bounds start at the selection's origin, so the marks
    /// inside keep the display's coordinates.
    private let crop = CALayer()
    private var marks: [MarkLayer] = []
    private let badge = CALayer()
    private let badgeText = CATextLayer()

    private static let handleSize: CGFloat = 7
    private static let badgePadding = CGSize(width: 7, height: 3)

    init(display: CGImage, scale: CGFloat, size: CGSize) {
        super.init(frame: CGRect(origin: .zero, size: size))
        let root = CALayer()
        layer = root
        wantsLayer = true

        let image = CALayer()
        image.contents = display
        image.frame = bounds
        root.addSublayer(image)
        crop.masksToBounds = true
        root.addSublayer(crop)

        for shade in shades {
            shade.backgroundColor = CGColor(gray: 0, alpha: 0.5)
            root.addSublayer(shade)
        }
        for edge in edges {
            edge.backgroundColor = CGColor(gray: 0, alpha: 0.6)
            edge.strokeColor = .white
            edge.lineWidth = 1
            edge.lineDashPattern = [4, 4]
            edge.contentsScale = scale
            root.addSublayer(edge)
        }
        for handle in handles {
            handle.bounds.size = CGSize(width: Self.handleSize, height: Self.handleSize)
            handle.backgroundColor = .white
            handle.borderColor = CGColor(gray: 0, alpha: 0.6)
            handle.borderWidth = 1
            root.addSublayer(handle)
        }

        badge.backgroundColor = CGColor(gray: 0, alpha: 0.65)
        badge.cornerRadius = 5
        badgeText.contentsScale = scale
        badge.addSublayer(badgeText)
        root.addSublayer(badge)

        show(nil, badgeFrame: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Sets the text of the badge and returns the size the badge needs for it.
    func setBadge(_ text: String) -> CGSize {
        let string = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
                .foregroundColor: NSColor.white,
            ])
        let size = CGSize(width: ceil(string.size().width), height: ceil(string.size().height))
        withoutAnimation {
            badgeText.string = string
            badgeText.frame = CGRect(
                origin: CGPoint(x: Self.badgePadding.width, y: Self.badgePadding.height), size: size)
        }
        return CGSize(
            width: size.width + 2 * Self.badgePadding.width,
            height: size.height + 2 * Self.badgePadding.height)
    }

    /// Lights the selection; with `nil` the whole display is dimmed.
    func show(_ selection: Selection?, badgeFrame: CGRect?) {
        withoutAnimation {
            let lit = selection?.rect ?? CGRect(x: 0, y: bounds.maxY, width: 0, height: 0)
            shades[0].frame = CGRect(x: 0, y: 0, width: bounds.width, height: lit.minY)
            shades[1].frame = CGRect(x: 0, y: lit.maxY, width: bounds.width, height: bounds.maxY - lit.maxY)
            shades[2].frame = CGRect(x: 0, y: lit.minY, width: lit.minX, height: lit.height)
            shades[3].frame = CGRect(
                x: lit.maxX, y: lit.minY, width: bounds.maxX - lit.maxX, height: lit.height)

            crop.frame = lit
            crop.bounds.origin = lit.origin

            for layer in edges + handles { layer.isHidden = selection == nil }
            if let selection {
                placeBorder(around: selection.rect)
                placeHandles(of: selection)
            }

            badge.isHidden = badgeFrame == nil
            if let badgeFrame { badge.frame = badgeFrame }
        }
    }

    /// Draws only the marks that differ from the ones shown before.
    func show(marks annotations: [Annotation]) {
        withoutAnimation {
            while marks.count > annotations.count { marks.removeLast().removeFromSuperlayer() }
            for (mark, annotation) in zip(marks, annotations) where mark.annotation != annotation {
                mark.annotation = annotation
            }
            for annotation in annotations.dropFirst(marks.count) {
                let mark = MarkLayer(annotation, on: bounds, scale: edges[0].contentsScale)
                marks.append(mark)
                crop.addSublayer(mark)
            }
        }
    }

    /// The border runs just outside the selection, where it hides nothing that will be saved, except
    /// along the edge of the display.
    private func placeBorder(around rect: CGRect) {
        let outer = rect.insetBy(dx: -1, dy: -1).intersection(bounds)
        edges[0].frame = CGRect(x: outer.minX, y: outer.minY, width: outer.width, height: 1)
        edges[1].frame = CGRect(x: outer.minX, y: outer.maxY - 1, width: outer.width, height: 1)
        edges[2].frame = CGRect(x: outer.minX, y: outer.minY, width: 1, height: outer.height)
        edges[3].frame = CGRect(x: outer.maxX - 1, y: outer.minY, width: 1, height: outer.height)
        for edge in edges {
            let line = CGMutablePath()
            line.move(to: edge.bounds.width > 1 ? CGPoint(x: 0, y: 0.5) : CGPoint(x: 0.5, y: 0))
            line.addLine(
                to: edge.bounds.width > 1
                    ? CGPoint(x: edge.bounds.maxX, y: 0.5) : CGPoint(x: 0.5, y: edge.bounds.maxY))
            edge.path = line
        }
    }

    private func placeHandles(of selection: Selection) {
        let inset = Self.handleSize / 2
        let visible = bounds.insetBy(dx: inset, dy: inset)
        for (index, (handle, point)) in zip(handles, selection.handles).enumerated() {
            handle.position = CGPoint(
                x: min(max(point.x, visible.minX), visible.maxX),
                y: min(max(point.y, visible.minY), visible.maxY))
            // Midpoints would run into the corners of a small selection.
            let side = index < 6 ? selection.rect.width : selection.rect.height
            handle.isHidden = index >= 4 && side < 4 * Self.handleSize
        }
    }

    private func withoutAnimation(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

nonisolated private final class MarkLayer: CALayer {
    var annotation: Annotation {
        didSet { fit() }
    }
    private let display: CGRect

    init(_ annotation: Annotation, on display: CGRect, scale: CGFloat) {
        self.annotation = annotation
        self.display = display
        super.init()
        contentsScale = scale
        fit()
    }

    /// Core Animation copies layers with this.
    override init(layer: Any) {
        let mark = layer as! MarkLayer
        annotation = mark.annotation
        display = mark.display
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Covers what the annotation paints on the display, with bounds in the display's coordinates. A long
    /// pasted text goes on far below it.
    private func fit() {
        let painted = annotation.bounds.integral.intersection(display)
        let area = painted.isNull ? .zero : painted
        bounds = area
        position = CGPoint(x: area.midX, y: area.midY)
        setNeedsDisplay()
    }

    override func draw(in context: CGContext) {
        annotation.draw(in: context)
    }
}
