import AppKit
import Carbon.HIToolbox

/// The user's settings. Every copy reads and writes the same `UserDefaults`.
struct Preferences {
    static let defaultShortcut = Shortcut(keyCode: kVK_ANSI_9, modifiers: [.command, .shift])
    static let defaultColor = NSColor(srgbRed: 1, green: 0.22, blue: 0.24, alpha: 1)

    /// The choices for `imageSize`, in percent.
    static let imageSizes = [100, 75, 50]

    static let lineWidths: ClosedRange<CGFloat> = 1...30
    static let markerWidths: ClosedRange<CGFloat> = 6...60
    static let fontSizes: ClosedRange<CGFloat> = 10...96

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// `nil` when the user removed the shortcut.
    ///
    /// Stored as `{keyCode, modifiers}`, with `modifiers` the raw value of `NSEvent.ModifierFlags`.
    /// An empty dictionary is a removed shortcut.
    var shortcut: Shortcut? {
        get {
            guard let stored = defaults.dictionary(forKey: "shortcut") else { return Self.defaultShortcut }
            if stored.isEmpty { return nil }
            guard let keyCode = stored["keyCode"] as? Int, (0..<128).contains(keyCode),
                let modifiers = stored["modifiers"] as? UInt
            else { return Self.defaultShortcut }
            let shortcut = Shortcut(
                keyCode: keyCode,
                modifiers: NSEvent.ModifierFlags(rawValue: modifiers).intersection(Shortcut.allowedModifiers))
            return shortcut.isAcceptable ? shortcut : Self.defaultShortcut
        }
        nonmutating set {
            let stored = newValue.map { ["keyCode": $0.keyCode, "modifiers": Int($0.modifiers.rawValue)] }
            defaults.set(stored ?? [:], forKey: "shortcut")
        }
    }

    /// Width and height of a delivered Retina screenshot, in percent of the pixels on the display.
    var imageSize: Int {
        get {
            let stored = defaults.integer(forKey: "imageSize")
            return Self.imageSizes.contains(stored) ? stored : 100
        }
        nonmutating set { defaults.set(newValue, forKey: "imageSize") }
    }

    /// The colour the next annotation is drawn in.
    ///
    /// Always a plain sRGB colour: annotations are drawn off the main thread, where a dynamic colour
    /// has no appearance to resolve against.
    var color: NSColor {
        get {
            guard let stored = defaults.array(forKey: "color") as? [Double], stored.count == 4,
                stored.allSatisfy((0...1).contains)
            else { return Self.defaultColor }
            return NSColor(srgbRed: stored[0], green: stored[1], blue: stored[2], alpha: stored[3])
        }
        nonmutating set {
            guard let color = newValue.usingColorSpace(.sRGB) else { return }
            defaults.set(
                [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent],
                forKey: "color")
        }
    }

    /// Line width in points of the pencil, line, arrow, ellipse and rectangle.
    var lineWidth: CGFloat {
        get { size(forKey: "lineWidth", in: Self.lineWidths) ?? 3 }
        nonmutating set { defaults.set(newValue, forKey: "lineWidth") }
    }

    /// Line width in points of the marker.
    var markerWidth: CGFloat {
        get { size(forKey: "markerWidth", in: Self.markerWidths) ?? 16 }
        nonmutating set { defaults.set(newValue, forKey: "markerWidth") }
    }

    /// Font size in points of the text tool.
    var fontSize: CGFloat {
        get { size(forKey: "fontSize", in: Self.fontSizes) ?? 18 }
        nonmutating set { defaults.set(newValue, forKey: "fontSize") }
    }

    /// Pixels per point of the image the user gets from a display with `displayScale` pixels per point.
    /// Never below one, where text stops being readable.
    func outputScale(for displayScale: CGFloat) -> CGFloat {
        max(1, displayScale * CGFloat(imageSize) / 100)
    }

    private func size(forKey key: String, in range: ClosedRange<CGFloat>) -> CGFloat? {
        let stored = defaults.double(forKey: key)
        return range.contains(stored) ? stored : nil
    }
}
