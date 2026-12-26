import AppKit
import Testing

@testable import Croplight

private let red = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)

private func painted(_ shape: Annotation.Shape, size: CGFloat) -> (bitmap: Bitmap, annotation: Annotation) {
    let bitmap = Bitmap(width: 200, height: 120)
    let annotation = Annotation(shape: shape, color: red, size: size)
    annotation.draw(in: bitmap.context)
    return (bitmap, annotation)
}

@Test(arguments: [
    (Annotation.Shape.pencil([CGPoint(x: 20, y: 20), CGPoint(x: 90, y: 95), CGPoint(x: 160, y: 30)]), 9),
    (.pencil([CGPoint(x: 50, y: 50)]), 9),
    (.line(from: CGPoint(x: 150, y: 90), to: CGPoint(x: 30, y: 20)), 12),
    (.arrow(from: CGPoint(x: 30, y: 90), to: CGPoint(x: 150, y: 20)), 6),
    (.arrow(from: CGPoint(x: 30, y: 50), to: CGPoint(x: 36, y: 50)), 6),
    (.ellipse(CGRect(x: 40, y: 30, width: 100, height: 50)), 10),
    (.rectangle(CGRect(x: 40, y: 30, width: 100, height: 50)), 10),
    (.marker([CGPoint(x: 40, y: 40), CGPoint(x: 120, y: 60)]), 30),
    (.text("Ångström 😀\nпривет", at: CGPoint(x: 20, y: 20)), 24),
])
func paintsOnlyInsideItsBounds(shape: Annotation.Shape, size: CGFloat) {
    let (bitmap, annotation) = painted(shape, size: size)
    let ink = bitmap.area { $0[3] > 0 }
    #expect(!ink.isEmpty)
    #expect(annotation.bounds.insetBy(dx: -0.5, dy: -0.5).contains(ink))
}

@Test func lineRunsFromStartToEndWithYDown() {
    let (bitmap, _) = painted(.line(from: CGPoint(x: 20, y: 20), to: CGPoint(x: 180, y: 100)), size: 6)
    #expect(bitmap.pixel(20, 20) == [255, 0, 0, 255])
    #expect(bitmap.pixel(180, 100) == [255, 0, 0, 255])
    #expect(bitmap.pixel(20, 100)[3] == 0)
    #expect(bitmap.pixel(180, 20)[3] == 0)
}

@Test func arrowTipIsAtItsEndPointAndItsHeadIsWiderThanTheShaft() {
    let (bitmap, _) = painted(.arrow(from: CGPoint(x: 20, y: 60), to: CGPoint(x: 180, y: 60)), size: 4)
    let ink = bitmap.area { $0[3] > 0 }
    #expect(abs(ink.maxX - 180) <= 0.5)
    #expect(bitmap.pixel(165, 64)[3] == 255)
    #expect(bitmap.pixel(100, 64)[3] == 0)
}

@Test func outlinesAreHollowAndRectanglesHaveCorners() {
    let rect = CGRect(x: 40, y: 30, width: 100, height: 50)
    let rectangle = painted(.rectangle(rect), size: 4).bitmap
    #expect(rectangle.area { $0[3] > 0 } == CGRect(x: 38, y: 28, width: 104, height: 54))
    #expect(rectangle.pixel(38.5, 28.5)[3] == 255)
    #expect(rectangle.pixel(90, 55)[3] == 0)

    let ellipse = painted(.ellipse(rect), size: 4).bitmap
    #expect(ellipse.pixel(90, 30)[3] == 255)
    #expect(ellipse.pixel(42, 32)[3] == 0)
    #expect(ellipse.pixel(90, 55)[3] == 0)
}

@Test func markerIsNoDarkerWhereItCrossesItself() {
    let points = [(30, 60), (170, 60), (170, 20), (100, 20), (100, 110)].map { CGPoint(x: $0.0, y: $0.1) }
    let (bitmap, _) = painted(.marker(points), size: 16)
    #expect((90...115).contains(bitmap.pixel(60, 60)[3]))
    #expect(bitmap.pixel(100, 60) == bitmap.pixel(60, 60))
    #expect(bitmap.pixel(100, 100) == bitmap.pixel(60, 60))
}

@Test func textStartsAtItsTopLeftCornerAndRunsDown() {
    let (bitmap, _) = painted(.text("L\nL", at: CGPoint(x: 40, y: 20)), size: 30)
    let ink = bitmap.area { $0[3] > 128 }
    #expect((40...45).contains(ink.minX))
    #expect((20...32).contains(ink.minY))
    // Two lines of 30 pt text.
    #expect((72...92).contains(ink.maxY))
    // The foot of an L is at the bottom right of its stem.
    #expect(bitmap.area { $0[3] > 128 }.maxX > ink.minX + 10)
    #expect(bitmap.pixel(ink.maxX - 1, ink.maxY - 1)[3] > 128)
    #expect(bitmap.pixel(ink.maxX - 1, ink.minY + 1)[3] == 0)
}

@Test func textLooksTheSameDrawnOffTheMainThread() async {
    let annotation = Annotation(shape: .text("Привет", at: CGPoint(x: 10, y: 10)), color: red, size: 24)
    let expected = painted(annotation.shape, size: 24).bitmap.area { $0[3] > 0 }
    let ink = await Task.detached {
        let bitmap = Bitmap(width: 200, height: 120)
        annotation.draw(in: bitmap.context)
        return bitmap.area { $0[3] > 0 }
    }.value
    #expect(ink == expected)
}
