import CoreGraphics

/// The area being cropped, in points of the display, y down. Always inside the display, on whole
/// pixels and at least one pixel in size.
nonisolated struct Selection: Equatable {
    /// One edge, or the two that meet in a corner. Raw values match `NSCursor.FrameResizePosition`.
    struct Edges: OptionSet {
        let rawValue: UInt
        static let top = Edges(rawValue: 1 << 0)
        static let left = Edges(rawValue: 1 << 1)
        static let bottom = Edges(rawValue: 1 << 2)
        static let right = Edges(rawValue: 1 << 3)
    }

    enum Part: Equatable {
        case inside, outside
        case edges(Edges)
    }

    private(set) var rect: CGRect
    private let display: CGSize
    /// Pixels per point.
    private let scale: CGFloat

    init(from start: CGPoint, to end: CGPoint, display: CGSize, scale: CGFloat) {
        self.display = display
        self.scale = scale
        rect = .zero
        (rect.origin.x, rect.size.width) = span(start.x, end.x, limit: display.width)
        (rect.origin.y, rect.size.height) = span(start.y, end.y, limit: display.height)
    }

    func moved(by offset: CGVector) -> Selection {
        var moved = self
        moved.rect.origin.x = snap(rect.minX + offset.dx, limit: display.width - rect.width)
        moved.rect.origin.y = snap(rect.minY + offset.dy, limit: display.height - rect.height)
        return moved
    }

    /// Moves the given edges; one that is dragged past the opposite edge comes out on its other
    /// side. `edges` in the result are the ones under the pointer afterwards.
    func resized(_ edges: Edges, by offset: CGVector) -> (selection: Selection, edges: Edges) {
        var resized = self
        var held: Edges = []
        if !edges.isDisjoint(with: [.left, .right]) {
            let isLeft = edges.contains(.left)
            let fixed = isLeft ? rect.maxX : rect.minX
            let moving = (isLeft ? rect.minX : rect.maxX) + offset.dx
            (resized.rect.origin.x, resized.rect.size.width) = span(fixed, moving, limit: display.width)
            held.insert(moving < fixed ? .left : .right)
        }
        if !edges.isDisjoint(with: [.top, .bottom]) {
            let isTop = edges.contains(.top)
            let fixed = isTop ? rect.maxY : rect.minY
            let moving = (isTop ? rect.minY : rect.maxY) + offset.dy
            (resized.rect.origin.y, resized.rect.size.height) = span(fixed, moving, limit: display.height)
            held.insert(moving < fixed ? .top : .bottom)
        }
        return (resized, held)
    }

    /// The four corners, then the midpoints of the top, bottom, left and right edges.
    var handles: [CGPoint] {
        [
            CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.midX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.midY), CGPoint(x: rect.maxX, y: rect.midY),
        ]
    }

    /// What a press at `point` grabs. With `handlesOnly` the edges between the handles count as
    /// inside or outside, so that a tool can draw right up to them.
    func part(at point: CGPoint, handlesOnly: Bool) -> Part {
        let reach: CGFloat = 8
        let near = edges(near: point, within: reach)
        let isCorner = !near.isDisjoint(with: [.left, .right]) && !near.isDisjoint(with: [.top, .bottom])
        let isMidpoint = abs(point.x - rect.midX) <= reach || abs(point.y - rect.midY) <= reach
        if isCorner || (isMidpoint && !near.isEmpty) {
            return .edges(near)
        }
        if !handlesOnly {
            let edge = edges(near: point, within: 5)
            if !edge.isEmpty { return .edges(edge) }
        }
        return rect.contains(point) ? .inside : .outside
    }

    private func edges(near point: CGPoint, within reach: CGFloat) -> Edges {
        guard rect.insetBy(dx: -reach, dy: -reach).contains(point) else { return [] }
        // Less reach inwards on a small selection, or there would be nothing left to move it by.
        let inwardX = min(reach, rect.width / 4)
        let inwardY = min(reach, rect.height / 4)
        var edges: Edges = []
        if point.x <= rect.minX + inwardX {
            edges.insert(.left)
        } else if point.x >= rect.maxX - inwardX {
            edges.insert(.right)
        }
        if point.y <= rect.minY + inwardY {
            edges.insert(.top)
        } else if point.y >= rect.maxY - inwardY {
            edges.insert(.bottom)
        }
        return edges
    }

    private func snap(_ value: CGFloat, limit: CGFloat) -> CGFloat {
        (min(max(value, 0), limit) * scale).rounded() / scale
    }

    private func span(_ a: CGFloat, _ b: CGFloat, limit: CGFloat) -> (start: CGFloat, length: CGFloat) {
        let ends = (snap(a, limit: limit), snap(b, limit: limit))
        let length = max(abs(ends.0 - ends.1), 1 / scale)
        return (min(ends.0, ends.1, limit - length), length)
    }
}
