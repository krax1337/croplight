import AppKit
import ImageIO
import Testing

@testable import Croplight

private typealias Pixel = SIMD3<UInt8>

private let black = Pixel(0, 0, 0)
private let red = Pixel(255, 0, 0)

private func display(_ rows: [[Pixel]], in space: CFString = CGColorSpace.sRGB) -> CGImage {
    let bytes: [UInt8] = rows.joined().flatMap { [$0.x, $0.y, $0.z, 255] }
    return CGImage(
        width: rows[0].count, height: rows.count, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: rows[0].count * 4, space: CGColorSpace(name: space)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
        provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: false,
        intent: .defaultIntent)!
}

/// The pixels as stored, top row first.
private func pixels(of image: CGImage) -> [[Pixel]] {
    let bitmap = NSBitmapImageRep(cgImage: image)
    return (0..<image.height).map { y in
        (0..<image.width).map { x in
            var samples = [Int](repeating: 0, count: 4)
            bitmap.getPixel(&samples, atX: x, y: y)
            return Pixel(UInt8(samples[0]), UInt8(samples[1]), UInt8(samples[2]))
        }
    }
}

/// Every pixel is different: red is its row, green its column.
private let numbered = display(
    (0..<6).map { row in (0..<8).map { column in Pixel(UInt8(row * 10), UInt8(column * 10), 200) } })

@Test func pixelSizeFollowsTheOutputScale() {
    let selection = CGRect(x: 10.5, y: 0, width: 100.5, height: 50)
    #expect(Screenshot.pixelSize(of: selection, at: 2) == (201, 100))
    #expect(Screenshot.pixelSize(of: selection, at: 1) == (101, 50))
}

@Test func cropsTheSelectedAreaTheRightWayUp() {
    let screenshot = Screenshot(
        display: numbered, scale: 1, selection: CGRect(x: 5, y: 1, width: 2, height: 3), annotations: [])
    #expect(
        pixels(of: screenshot.image(at: 1)) == [
            [Pixel(10, 50, 200), Pixel(10, 60, 200)],
            [Pixel(20, 50, 200), Pixel(20, 60, 200)],
            [Pixel(30, 50, 200), Pixel(30, 60, 200)],
        ])
}

@Test func keepsExactPixelsOfAHalfPointSelectionOnARetinaDisplay() {
    let screenshot = Screenshot(
        display: numbered, scale: 2, selection: CGRect(x: 0.5, y: 1.5, width: 1.5, height: 1), annotations: []
    )
    #expect(
        pixels(of: screenshot.image(at: 2)) == [
            [Pixel(30, 10, 200), Pixel(30, 20, 200), Pixel(30, 30, 200)],
            [Pixel(40, 10, 200), Pixel(40, 20, 200), Pixel(40, 30, 200)],
        ])
}

@Test func downscalingFillsTheRoundedSizeUpToItsEdges() {
    let orange = Pixel(240, 140, 20)
    let screenshot = Screenshot(
        display: display(Array(repeating: Array(repeating: orange, count: 8), count: 6)), scale: 2,
        selection: CGRect(x: 0.5, y: 0, width: 3.5, height: 3), annotations: [])
    #expect(
        pixels(of: screenshot.image(at: 1)) == [
            [orange, orange, orange, orange],
            [orange, orange, orange, orange],
            [orange, orange, orange, orange],
        ])
}

@Test func convertsDisplayColoursToSRGB() throws {
    let screenshot = Screenshot(
        display: display([[Pixel(180, 100, 60)]], in: CGColorSpace.displayP3), scale: 1,
        selection: CGRect(x: 0, y: 0, width: 1, height: 1), annotations: [])
    let image = screenshot.image(at: 1)
    #expect(image.colorSpace?.name == CGColorSpace.sRGB)
    // Display P3 (180, 100, 60) is sRGB (192.5, 94.7, 48.9).
    let pixel = pixels(of: image)[0][0]
    #expect((192...194).contains(pixel.x))
    #expect((94...96).contains(pixel.y))
    #expect((48...50).contains(pixel.z))
}

@Test func pngIsOpaqueAndCarriesItsDensity() async throws {
    let screenshot = Screenshot(
        display: numbered, scale: 2, selection: CGRect(x: 0, y: 0, width: 4, height: 3), annotations: [])
    let source = try #require(CGImageSourceCreateWithData(try await screenshot.png(at: 2) as CFData, nil))
    let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    #expect(CGImageSourceGetType(source) as String? == "public.png")
    #expect(properties[kCGImagePropertyPixelWidth] as? Int == 8)
    #expect(properties[kCGImagePropertyPixelHeight] as? Int == 6)
    #expect(properties[kCGImagePropertyDPIWidth] as? Double == 144)
    #expect(properties[kCGImagePropertyDPIHeight] as? Double == 144)
    #expect(properties[kCGImagePropertyHasAlpha] as? Bool != true)
}

private let line = Annotation(
    shape: .line(from: CGPoint(x: 0, y: 14), to: CGPoint(x: 40, y: 14)),
    color: NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), size: 4)

/// The line covers y 12 to 16 of the display, so 2 to 6 points below the top of the crop.
@Test func drawsMarksWhereTheyAreOnTheDisplay() {
    let screenshot = Screenshot(
        display: display(Array(repeating: Array(repeating: black, count: 40), count: 40)), scale: 1,
        selection: CGRect(x: 10, y: 10, width: 20, height: 20), annotations: [line])
    let rows = pixels(of: screenshot.image(at: 2))
    #expect(rows.count == 40)
    #expect(rows[3].allSatisfy { $0 == black })
    #expect(rows[4...11].joined().allSatisfy { $0 == red })
    #expect(rows[12].allSatisfy { $0 == black })
}
