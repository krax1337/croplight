import AppKit

/// One mark on a screenshot, in the coordinate space of `Screenshot`: points, y down.
nonisolated struct Annotation: Equatable, Sendable {
    enum Shape: Equatable, Sendable {
        case pencil([CGPoint])
        case line(from: CGPoint, to: CGPoint)
        case arrow(from: CGPoint, to: CGPoint)
        case ellipse(CGRect)
        case rectangle(CGRect)
        case marker([CGPoint])
        /// `at` is the top-left corner of the first line.
        case text(String, at: CGPoint)
    }

    var shape: Shape
    var color: NSColor
    /// Line width in points; for text, the font size.
    var size: CGFloat

    static func font(ofSize size: CGFloat) -> NSFont {
        .systemFont(ofSize: size, weight: .medium)
    }

    /// Everything the annotation paints, line width included.
    var bounds: CGRect {
        switch shape {
        case .pencil(let points), .marker(let points):
            strokeBounds(Self.smoothPath(through: points))
        case .line(let start, let end):
            strokeBounds(Self.linePath(from: start, to: end))
        case .arrow(let start, let end):
            arrowBounds(Arrow(from: start, to: end, lineWidth: size))
        case .ellipse(let rect), .rectangle(let rect):
            rect.insetBy(dx: -size / 2, dy: -size / 2)
        case .text(let string, let origin):
            // Glyphs may reach a little outside their line: accents, italics, emoji.
            textFrame(of: string, at: origin).insetBy(dx: -size / 4, dy: -size / 4)
        }
    }

    /// The lines of a text, `nil` for any other mark.
    var textFrame: CGRect? {
        guard case .text(let string, let origin) = shape else { return nil }
        return textFrame(of: string, at: origin)
    }

    private func textFrame(of string: String, at origin: CGPoint) -> CGRect {
        CGRect(
            origin: origin,
            size: attributed(string).boundingRect(with: Self.unlimited, options: Self.textOptions).size)
    }

    /// Draws into a context whose coordinate space is the display's: points, y down.
    func draw(in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        context.setLineWidth(size)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor(color.cgColor)
        context.setFillColor(color.cgColor)

        switch shape {
        case .pencil(let points):
            context.addPath(Self.smoothPath(through: points))
            context.strokePath()
        case .marker(let points):
            context.setStrokeColor(color.withAlphaComponent(0.4).cgColor)
            context.addPath(Self.smoothPath(through: points))
            context.strokePath()
        case .line(let start, let end):
            context.addPath(Self.linePath(from: start, to: end))
            context.strokePath()
        case .arrow(let start, let end):
            let arrow = Arrow(from: start, to: end, lineWidth: size)
            context.setLineWidth(arrow.lineWidth)
            context.addPath(arrow.shaft)
            context.strokePath()
            context.addPath(arrow.head)
            context.fillPath()
        case .ellipse(let rect):
            context.strokeEllipse(in: rect)
        case .rectangle(let rect):
            context.setLineJoin(.miter)
            context.stroke(rect, width: size)
        case .text(let string, let origin):
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            attributed(string).draw(
                with: CGRect(origin: origin, size: Self.unlimited), options: Self.textOptions)
        }
    }

    private static let unlimited = CGSize(
        width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
    /// With these options lines are exactly as tall as in an `NSTextView`.
    private static let textOptions: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]

    private func attributed(_ string: String) -> NSAttributedString {
        NSAttributedString(
            string: string, attributes: [.font: Self.font(ofSize: size), .foregroundColor: color])
    }

    private func strokeBounds(_ path: CGPath) -> CGRect {
        path.boundingBoxOfPath.insetBy(dx: -size / 2, dy: -size / 2)
    }

    private func arrowBounds(_ arrow: Arrow) -> CGRect {
        arrow.shaft.boundingBoxOfPath.insetBy(dx: -arrow.lineWidth / 2, dy: -arrow.lineWidth / 2)
            .union(arrow.head.boundingBoxOfPath)
    }

    private static func linePath(from start: CGPoint, to end: CGPoint) -> CGPath {
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        return path
    }

    /// Runs through the midpoints of neighbouring points and bends towards the points themselves,
    /// which hides the corners of a fast stroke.
    private static func smoothPath(through points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first, let last = points.last else { return path }
        path.move(to: first)
        for (point, next) in zip(points.dropFirst(), points.dropFirst(2)) {
            path.addQuadCurve(
                to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
        }
        path.addLine(to: last)
        return path
    }
}

nonisolated private struct Arrow {
    let shaft: CGPath
    let head: CGPath
    let lineWidth: CGFloat

    init(from start: CGPoint, to tip: CGPoint, lineWidth: CGFloat) {
        let length = hypot(tip.x - start.x, tip.y - start.y)
        let fullHead = 6 + 3 * lineWidth
        let scale = min(1, length / (1.5 * fullHead))
        let headLength = fullHead * scale
        self.lineWidth = lineWidth * scale

        // Built along the x axis with the tip at zero, then turned and moved into place.
        let angle = atan2(tip.y - start.y, tip.x - start.x)
        var placed = CGAffineTransform(translationX: tip.x, y: tip.y).rotated(by: angle)

        let shaft = CGMutablePath()
        shaft.move(to: CGPoint(x: -length, y: 0))
        // The round cap has to end inside the head.
        shaft.addLine(to: CGPoint(x: -0.7 * headLength, y: 0))
        self.shaft = shaft.copy(using: &placed)!

        let head = CGMutablePath()
        head.move(to: .zero)
        head.addLine(to: CGPoint(x: -headLength, y: -0.45 * headLength))
        head.addLine(to: CGPoint(x: -headLength, y: 0.45 * headLength))
        head.closeSubpath()
        self.head = head.copy(using: &placed)!
    }
}
