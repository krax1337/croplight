// Renders docs/icon.svg to Resources/AppIcon.icns: `mise run icon`.
import AppKit

let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let iconset = root.appending(path: "build/AppIcon.iconset")
let icns = root.appending(path: "Resources/AppIcon.icns")

/// The drawing without the group `id`. NSImage draws a group even when it has `display="none"`.
func drawing(without id: String) throws -> NSImage {
    let svg = try XMLDocument(contentsOf: root.appending(path: "docs/icon.svg"))
    for group in try svg.nodes(forXPath: "//*[@id='\(id)']") {
        group.detach()
    }
    return NSImage(data: svg.xmlData)!
}

let large = try drawing(without: "small")
let small = try drawing(without: "large")

func png(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!.retagging(with: .sRGB)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    (pixels <= 32 ? small : large).draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    return bitmap.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try png(pixels: points).write(to: iconset.appending(path: "icon_\(points)x\(points).png"))
    try png(pixels: points * 2).write(to: iconset.appending(path: "icon_\(points)x\(points)@2x.png"))
}

let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"),
    arguments: ["--convert", "icns", "--output", icns.path, iconset.path]
)
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
