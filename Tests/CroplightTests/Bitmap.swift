import AppKit

/// A transparent bitmap to draw into, in points with y down, and to read pixels back from.
nonisolated struct Bitmap {
    let context: CGContext
    private let scale: Int

    init(width: Int, height: Int, scale: Int = 2) {
        self.scale = scale
        context = CGContext(
            data: nil, width: width * scale, height: height * scale, bitsPerComponent: 8,
            bytesPerRow: width * scale * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: CGFloat(height * scale))
        context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
    }

    var image: CGImage { context.makeImage()! }

    /// Premultiplied red, green, blue and alpha of the pixel at a point.
    func pixel(_ x: CGFloat, _ y: CGFloat) -> [Int] {
        pixel(column: Int(x * CGFloat(scale)), row: Int(y * CGFloat(scale)))
    }

    /// The smallest rectangle, in points, around every pixel that matches.
    func area(where matches: ([Int]) -> Bool) -> CGRect {
        var area = CGRect.null
        for row in 0..<context.height {
            for column in 0..<context.width where matches(pixel(column: column, row: row)) {
                area = area.union(CGRect(x: column, y: row, width: 1, height: 1))
            }
        }
        return area.applying(CGAffineTransform(scaleX: 1 / CGFloat(scale), y: 1 / CGFloat(scale)))
    }

    private func pixel(column: Int, row: Int) -> [Int] {
        let bytes = context.data!.assumingMemoryBound(to: UInt8.self) + row * context.bytesPerRow + column * 4
        return (0..<4).map { Int(bytes[$0]) }
    }
}
