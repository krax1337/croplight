import AppKit

enum Tool: CaseIterable {
    case pencil, line, arrow, ellipse, rectangle, marker, text

    var name: String {
        switch self {
        case .pencil: "Pencil"
        case .line: "Line"
        case .arrow: "Arrow"
        case .ellipse: "Ellipse"
        case .rectangle: "Rectangle"
        case .marker: "Marker"
        case .text: "Text"
        }
    }

    var symbol: String {
        switch self {
        case .pencil: "pencil.and.scribble"
        case .line: "line.diagonal"
        case .arrow: "line.diagonal.arrow"
        case .ellipse: "circle"
        case .rectangle: "rectangle"
        case .marker: "highlighter"
        case .text: "textformat"
        }
    }

    /// The preference that holds this tool's line width or font size.
    var size: ReferenceWritableKeyPath<Preferences, CGFloat> {
        switch self {
        case .marker: \.markerWidth
        case .text: \.fontSize
        default: \.lineWidth
        }
    }

    var sizeRange: ClosedRange<CGFloat> {
        switch self {
        case .marker: Preferences.markerWidths
        case .text: Preferences.fontSizes
        default: Preferences.lineWidths
        }
    }

    /// What a drag through `points` draws, `nil` while it is too short to draw anything.
    ///
    /// `isConstrained` keeps strokes straight in 45° steps and makes ellipses and rectangles as
    /// wide as they are high.
    func shape(through points: [CGPoint], isConstrained: Bool) -> Annotation.Shape? {
        guard let start = points.first, let end = points.last else { return nil }
        let isClick = max(abs(end.x - start.x), abs(end.y - start.y)) < 2
        let straightEnd = isConstrained ? Self.straighten(end, from: start) : end

        switch self {
        case .pencil: return .pencil(isConstrained ? [start, straightEnd] : points)
        case .marker: return .marker(isConstrained ? [start, straightEnd] : points)
        case .line: return isClick ? nil : .line(from: start, to: straightEnd)
        case .arrow: return isClick ? nil : .arrow(from: start, to: straightEnd)
        case .ellipse:
            return isClick ? nil : .ellipse(Self.box(from: start, to: end, isSquare: isConstrained))
        case .rectangle:
            return isClick ? nil : .rectangle(Self.box(from: start, to: end, isSquare: isConstrained))
        case .text: return nil
        }
    }

    /// The point nearest to `end` on a line through `start` at a multiple of 45°.
    private static func straighten(_ end: CGPoint, from start: CGPoint) -> CGPoint {
        let (dx, dy) = (end.x - start.x, end.y - start.y)
        let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
        let length = dx * cos(angle) + dy * sin(angle)
        return CGPoint(x: start.x + length * cos(angle), y: start.y + length * sin(angle))
    }

    private static func box(from start: CGPoint, to end: CGPoint, isSquare: Bool) -> CGRect {
        var (dx, dy) = (end.x - start.x, end.y - start.y)
        if isSquare {
            let side = max(abs(dx), abs(dy))
            dx = dx < 0 ? -side : side
            dy = dy < 0 ? -side : side
        }
        return CGRect(x: start.x, y: start.y, width: dx, height: dy).standardized
    }
}
