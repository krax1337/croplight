import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// One display's frozen image, the area cropped from it and the marks drawn on it.
///
/// `selection` and `annotations` share one coordinate space: points from the display's top-left
/// corner, y pointing down.
nonisolated struct Screenshot: Sendable {
    /// The whole display at its native resolution.
    let display: CGImage
    /// Pixels of `display` per point.
    let scale: CGFloat
    /// Never empty, and every edge lies on a pixel boundary.
    let selection: CGRect
    /// In drawing order.
    let annotations: [Annotation]

    /// Size in pixels of `selection` when it is delivered at `outputScale` pixels per point.
    static func pixelSize(of selection: CGRect, at outputScale: CGFloat) -> (width: Int, height: Int) {
        (
            max(1, Int((selection.width * outputScale).rounded())),
            max(1, Int((selection.height * outputScale).rounded()))
        )
    }
}

nonisolated extension Screenshot {
    /// The finished picture, opaque and in sRGB, at `outputScale` pixels per point.
    func image(at outputScale: CGFloat) -> CGImage {
        let (width, height) = Self.pixelSize(of: selection, at: outputScale)
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!

        // Rounded because `cropping(to:)` grows a rectangle that is off by a rounding error to the next pixel.
        let crop = CGRect(
            x: (selection.minX * scale).rounded(), y: (selection.minY * scale).rounded(),
            width: (selection.width * scale).rounded(), height: (selection.height * scale).rounded())
        context.interpolationQuality = .high
        context.draw(display.cropping(to: crop)!, in: CGRect(x: 0, y: 0, width: width, height: height))

        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: CGFloat(width) / selection.width, y: -CGFloat(height) / selection.height)
        context.translateBy(x: -selection.minX, y: -selection.minY)
        for annotation in annotations {
            annotation.draw(in: context)
        }
        return context.makeImage()!
    }

    @concurrent func png(at outputScale: CGFloat) async throws -> Data {
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        let properties: [CFString: Any] = [
            kCGImagePropertyDPIWidth: 72 * outputScale,
            kCGImagePropertyDPIHeight: 72 * outputScale,
            // Screenshots come out no larger without filters, in less than half the time.
            kCGImagePropertyPNGDictionary: [kCGImagePropertyPNGCompressionFilter: IMAGEIO_PNG_FILTER_NONE],
        ]
        CGImageDestinationAddImage(destination, image(at: outputScale), properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }

    @concurrent func writePNG(to file: URL, at outputScale: CGFloat) async throws {
        try await png(at: outputScale).write(to: file, options: .atomic)
    }
}
