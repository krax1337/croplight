import CoreGraphics

nonisolated private let gap: CGFloat = 8

/// Where the bars and the size badge go around a selection. They never overlap each other and
/// never leave the usable part of the display.
nonisolated struct ToolbarLayout {
    let tools: CGRect
    let actions: CGRect
    let badge: CGRect

    /// - Parameters:
    ///   - usable: The part of the display where controls may go.
    ///   - tools: Size of the vertical bar.
    ///   - actions: Size of the horizontal bar.
    init(around selection: CGRect, in usable: CGRect, tools: CGSize, actions: CGSize, badge: CGSize) {
        let toolsFrame = Self.placeTools(tools, around: selection, in: usable)
        let actionsFrame = Self.placeActions(actions, around: selection, in: usable, beside: toolsFrame)
        self.tools = toolsFrame
        self.actions = actionsFrame
        self.badge = Self.placeBadge(badge, around: selection, in: usable, bars: [toolsFrame, actionsFrame])
    }

    /// Right of the selection, else left of it, else inside; bottom-aligned.
    private static func placeTools(_ size: CGSize, around selection: CGRect, in usable: CGRect) -> CGRect {
        var frame = CGRect(
            origin: CGPoint(x: selection.maxX + gap, y: selection.maxY - size.height), size: size)
        if frame.maxX > usable.maxX {
            frame.origin.x = selection.minX - gap - size.width
        }
        if frame.minX < usable.minX {
            frame.origin.x = selection.maxX - gap - size.width
            frame.origin.y -= gap
        }
        return frame.moved(into: usable)
    }

    /// Under the selection, else above it, else inside; right-aligned, and beside the tools where
    /// both would take the same place.
    private static func placeActions(
        _ size: CGSize, around selection: CGRect, in usable: CGRect, beside tools: CGRect
    ) -> CGRect {
        var frame = CGRect(
            origin: CGPoint(x: selection.maxX - size.width, y: selection.maxY + gap), size: size)
        if frame.maxY > usable.maxY {
            frame.origin.y = selection.minY - gap - size.height
        }
        if frame.minY < usable.minY {
            frame.origin.x -= gap
            frame.origin.y = selection.maxY - gap - size.height
        }
        frame = frame.moved(into: usable)
        return frame.intersects(tools) ? frame.beside(tools, in: usable) : frame
    }

    /// Above the top-left corner, else inside it, else under the selection, else beside the bars.
    private static func placeBadge(
        _ size: CGSize, around selection: CGRect, in usable: CGRect, bars: [CGRect]
    ) -> CGRect {
        let above = CGPoint(x: selection.minX, y: selection.minY - gap - size.height)
        let inside = CGPoint(x: selection.minX + gap, y: max(selection.minY, usable.minY) + gap)
        let under = CGPoint(x: selection.minX, y: selection.maxY + gap)

        func isFree(_ frame: CGRect) -> Bool {
            usable.contains(frame) && !bars.contains { $0.intersects(frame) }
        }

        let aboveFrame = CGRect(origin: above, size: size).movedHorizontally(into: usable)
        if isFree(aboveFrame) { return aboveFrame }
        let insideFrame = CGRect(origin: inside, size: size)
        if isFree(insideFrame) && selection.contains(insideFrame) { return insideFrame }
        let underFrame = CGRect(origin: under, size: size).movedHorizontally(into: usable)
        if isFree(underFrame) { return underFrame }
        return aboveFrame.moved(into: usable).beside(bars[0].union(bars[1]), in: usable)
    }
}

nonisolated extension CGRect {
    fileprivate func movedHorizontally(into bounds: CGRect) -> CGRect {
        CGRect(x: max(min(minX, bounds.maxX - width), bounds.minX), y: minY, width: width, height: height)
    }

    fileprivate func moved(into bounds: CGRect) -> CGRect {
        var moved = movedHorizontally(into: bounds)
        moved.origin.y = max(min(minY, bounds.maxY - height), bounds.minY)
        return moved
    }

    /// The same rectangle left of `obstacle`, or right of it when there is no room on the left.
    fileprivate func beside(_ obstacle: CGRect, in bounds: CGRect) -> CGRect {
        let left = obstacle.minX - gap - width
        return CGRect(
            x: left >= bounds.minX ? left : obstacle.maxX + gap, y: minY, width: width, height: height)
    }
}
