import CoreGraphics
import Testing

@testable import Croplight

private func select(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat) -> Selection {
    Selection(
        from: CGPoint(x: x0, y: y0), to: CGPoint(x: x1, y: y1), display: CGSize(width: 1000, height: 600),
        scale: 2)
}

@Test func selectsBetweenTwoPointsInAnyDirection() {
    #expect(select(300, 200, 100, 50).rect == CGRect(x: 100, y: 50, width: 200, height: 150))
}

@Test func selectionStaysOnTheDisplayAndOnWholePixels() {
    #expect(select(-20, 10.2, 1200, 30.3).rect == CGRect(x: 0, y: 10, width: 1000, height: 20.5))
}

@Test func selectionIsNeverEmpty() {
    #expect(select(100, 50, 200, 50).rect == CGRect(x: 100, y: 50, width: 100, height: 0.5))
    #expect(select(1000, 0, 1000, 100).rect == CGRect(x: 999.5, y: 0, width: 0.5, height: 100))
}

@Test func movingStopsAtTheDisplayEdgeWithoutShrinking() {
    let selection = select(100, 100, 300, 200)
    #expect(
        selection.moved(by: CGVector(dx: 10.3, dy: -5)).rect
            == CGRect(x: 110.5, y: 95, width: 200, height: 100))
    #expect(
        selection.moved(by: CGVector(dx: 5000, dy: -5000)).rect
            == CGRect(x: 800, y: 0, width: 200, height: 100))
}

@Test func resizingAnEdgeLeavesTheOthers() {
    let resized = select(100, 100, 300, 200).resized(.left, by: CGVector(dx: -40, dy: 70))
    #expect(resized.selection.rect == CGRect(x: 60, y: 100, width: 240, height: 100))
    #expect(resized.edges == .left)
}

@Test func resizingACornerPastTheOppositeOneTurnsItOver() {
    let resized = select(100, 100, 300, 200).resized([.right, .bottom], by: CGVector(dx: -250, dy: -120))
    #expect(resized.selection.rect == CGRect(x: 50, y: 80, width: 50, height: 20))
    #expect(resized.edges == [.left, .top])
}

@Test func handlesAreEasyToHit() {
    let selection = select(100, 100, 300, 200)
    #expect(selection.part(at: CGPoint(x: 94, y: 93), handlesOnly: true) == .edges([.left, .top]))
    #expect(selection.part(at: CGPoint(x: 306, y: 195), handlesOnly: true) == .edges([.right, .bottom]))
    #expect(selection.part(at: CGPoint(x: 205, y: 206), handlesOnly: true) == .edges(.bottom))
    #expect(selection.part(at: CGPoint(x: 90, y: 90), handlesOnly: true) == .outside)
}

@Test func edgesBetweenHandlesResizeOnlyWithoutATool() {
    let selection = select(100, 100, 300, 200)
    let onTopEdge = CGPoint(x: 150, y: 102)
    #expect(selection.part(at: onTopEdge, handlesOnly: false) == .edges(.top))
    #expect(selection.part(at: onTopEdge, handlesOnly: true) == .inside)
}

@Test func aSmallSelectionCanStillBeMoved() {
    #expect(select(100, 100, 112, 112).part(at: CGPoint(x: 106, y: 106), handlesOnly: false) == .inside)
}
