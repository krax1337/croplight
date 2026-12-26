import AppKit
import Carbon.HIToolbox
import Testing

@testable import Croplight

@MainActor
final class PreferencesTests {
    /// A path, because removing a suite with a plain name leaves its file in ~/Library/Preferences.
    private let suite = FileManager.default.temporaryDirectory
        .appending(path: "croplight-tests-\(UUID().uuidString)").path
    private let defaults: UserDefaults
    private let preferences: Preferences

    init() {
        defaults = UserDefaults(suiteName: suite)!
        preferences = Preferences(defaults: defaults)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: suite)
        defaults.synchronize()
        try? FileManager.default.removeItem(atPath: suite + ".plist")
    }

    @Test func shortcutIsShiftCommand9UntilTheUserChangesIt() {
        #expect(preferences.shortcut == Shortcut(keyCode: kVK_ANSI_9, modifiers: [.shift, .command]))
    }

    @Test func removedShortcutStaysRemoved() {
        preferences.shortcut = nil
        #expect(Preferences(defaults: defaults).shortcut == nil)
    }

    @Test func shortcutIsStoredAsPlainIntegers() {
        preferences.shortcut = Shortcut(keyCode: kVK_ANSI_X, modifiers: [.command, .control])
        #expect(
            defaults.dictionary(forKey: "shortcut") as? [String: Int] == [
                "keyCode": 7, "modifiers": 0x140000,
            ])
        #expect(preferences.shortcut == Shortcut(keyCode: kVK_ANSI_X, modifiers: [.command, .control]))
    }

    @Test(arguments: [
        ["keyCode": 7],
        ["keyCode": 70_000, "modifiers": 0x100000],
        ["keyCode": -1, "modifiers": 0x100000],
        ["keyCode": 7, "modifiers": -1],
        // X alone could not be typed any more.
        ["keyCode": 7, "modifiers": 0],
    ])
    func unusableStoredShortcutFallsBackToTheDefault(stored: [String: Int]) {
        defaults.set(stored, forKey: "shortcut")
        #expect(preferences.shortcut == Preferences.defaultShortcut)
    }

    @Test func colorSurvivesAsSRGB() {
        preferences.color = NSColor(srgbRed: 0.25, green: 0.5, blue: 0.75, alpha: 0.5)
        let color = preferences.color
        #expect(color.colorSpace == .sRGB)
        #expect(abs(color.redComponent - 0.25) < 0.001)
        #expect(abs(color.greenComponent - 0.5) < 0.001)
        #expect(abs(color.blueComponent - 0.75) < 0.001)
        #expect(abs(color.alphaComponent - 0.5) < 0.001)
    }

    @Test func dynamicColorIsStoredAsAConcreteOne() {
        preferences.color = .systemGreen
        #expect(preferences.color.type == .componentBased)
        #expect(preferences.color.greenComponent > preferences.color.redComponent)
    }

    @Test(arguments: [[], [1, 0, 0], [2, 0, 0, 1], [.nan, 0, 0, 1]] as [[Double]])
    func nonsenseColorFallsBackToRed(stored: [Double]) {
        defaults.set(stored, forKey: "color")
        #expect(preferences.color == NSColor(srgbRed: 1, green: 0.22, blue: 0.24, alpha: 1))
    }

    @Test func sizesOutsideTheirRangeFallBackToTheDefaults() {
        defaults.set(0, forKey: "lineWidth")
        defaults.set(1000, forKey: "markerWidth")
        defaults.set("big", forKey: "fontSize")
        #expect(preferences.lineWidth == 3)
        #expect(preferences.markerWidth == 16)
        #expect(preferences.fontSize == 18)

        preferences.lineWidth = 7.5
        #expect(preferences.lineWidth == 7.5)
    }

    @Test func imageSizeScalesRetinaScreenshotsOnly() {
        #expect(preferences.outputScale(for: 2) == 2)
        preferences.imageSize = 75
        #expect(preferences.outputScale(for: 2) == 1.5)
        #expect(preferences.outputScale(for: 1) == 1)
        preferences.imageSize = 50
        #expect(preferences.outputScale(for: 2) == 1)
        #expect(preferences.outputScale(for: 1) == 1)
    }

    @Test func unknownImageSizeFallsBackToFullResolution() {
        defaults.set(10, forKey: "imageSize")
        #expect(preferences.imageSize == 100)
    }
}
