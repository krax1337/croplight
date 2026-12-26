import CoreGraphics
import Testing

@testable import Croplight

private let display = CGRect(x: 0, y: 0, width: 1440, height: 900)

private func layout(_ selection: CGRect, in usable: CGRect = display) -> ToolbarLayout {
    ToolbarLayout(
        around: selection, in: usable, tools: CGSize(width: 36, height: 290),
        actions: CGSize(width: 170, height: 36), badge: CGSize(width: 90, height: 22))
}

@Test func barsSitRightOfAndUnderASelectionWithRoomAround() {
    let layout = layout(CGRect(x: 400, y: 200, width: 500, height: 400))
    #expect(layout.tools == CGRect(x: 908, y: 310, width: 36, height: 290))
    #expect(layout.actions == CGRect(x: 730, y: 608, width: 170, height: 36))
    #expect(layout.badge == CGRect(x: 400, y: 170, width: 90, height: 22))
}

@Test func barsFlipAtTheBottomRightCorner() {
    let layout = layout(CGRect(x: 940, y: 500, width: 500, height: 400))
    #expect(layout.tools == CGRect(x: 896, y: 610, width: 36, height: 290))
    #expect(layout.actions == CGRect(x: 1270, y: 456, width: 170, height: 36))
    #expect(layout.badge == CGRect(x: 940, y: 470, width: 90, height: 22))
}

@Test func barsMoveInsideWhenTheWholeDisplayIsSelected() {
    let layout = layout(display)
    #expect(layout.tools == CGRect(x: 1396, y: 602, width: 36, height: 290))
    #expect(layout.actions == CGRect(x: 1218, y: 856, width: 170, height: 36))
    #expect(layout.badge == CGRect(x: 8, y: 8, width: 90, height: 22))
}

@Test func badgeMovesInsideAtTheTopEdge() {
    #expect(layout(CGRect(x: 400, y: 0, width: 500, height: 400)).badge.origin == CGPoint(x: 408, y: 8))
}

@Test func controlsStayInUsableSpaceAndApartForEverySelection() {
    let usable = CGRect(x: 4, y: 36, width: 1432, height: 860)
    let sizes: [CGFloat] = [0.5, 20, 60, 150, 320, 700, 900, 1440]
    for x in stride(from: CGFloat(0), to: 1440, by: 35) {
        for y in stride(from: CGFloat(0), to: 900, by: 30) {
            for width in sizes where x + width <= 1440 {
                for height in sizes where y + height <= 900 {
                    let selection = CGRect(x: x, y: y, width: width, height: height)
                    let layout = layout(selection, in: usable)
                    let frames = [layout.tools, layout.actions, layout.badge]
                    let areInside = frames.allSatisfy(usable.contains)
                    let areApart =
                        !frames[0].intersects(frames[1]) && !frames[1].intersects(frames[2])
                        && !frames[0].intersects(frames[2])
                    if !areInside || !areApart {
                        Issue.record("\(selection): \(frames)")
                        return
                    }
                }
            }
        }
    }
}
