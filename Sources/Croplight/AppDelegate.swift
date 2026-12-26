import AppKit
import ScreenCaptureKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = Preferences()
    private var statusItem: NSStatusItem?
    private var hotKey: HotKey?
    private var settings: SettingsWindow?
    private var isCapturing = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = MainMenu.make()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        addStatusItem()
        // The settings window tries again when it opens, and says so when macOS refuses the shortcut.
        _ = setGlobalShortcut(preferences.shortcut)
        // macOS asks the user the first time only. The request also puts the app into the list in System
        // Settings, where a permission that was refused or lost can be turned on.
        if !CGRequestScreenCaptureAccess() { showSettings(nil) }
    }

    /// Opening the app again is the way to the settings for a user whose menu bar hides the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !isCapturing { showSettings(nil) }
        return false
    }

    private func addStatusItem() {
        let menu = NSMenu()
        menu.delegate = self
        menu.items = [
            NSMenuItem(title: "Take Screenshot", action: #selector(takeScreenshot), keyEquivalent: ""),
            NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ","),
            .separator(),
            NSMenuItem(title: "About Croplight", action: #selector(showAbout), keyEquivalent: ""),
            NSMenuItem(title: "Quit Croplight", action: #selector(quit), keyEquivalent: "q"),
        ]
        for item in menu.items { item.target = self }

        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // Bold, because dashes make the symbol paler than its neighbours.
        let image = NSImage(systemSymbolName: "rectangle.dashed", accessibilityDescription: "Croplight")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .bold))
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.menu = menu
        self.statusItem = statusItem
    }

    private func setGlobalShortcut(_ shortcut: Shortcut?) -> Bool {
        // The old registration goes first: macOS refuses a second one for the same keys.
        hotKey = nil
        guard let shortcut else { return true }
        hotKey = HotKey(shortcut) { [unowned self] in takeScreenshot(nil) }
        return hotKey != nil
    }

    // MARK: Actions

    @objc func takeScreenshot(_ sender: Any?) {
        guard !isCapturing else { return }
        isCapturing = true
        Task {
            do {
                defer { isCapturing = false }
                try await CaptureSession(preferences: preferences).run()
                settings?.captureWasDeclined = false
            } catch SCStreamError.userDeclined {
                showSettings(nil)
                settings?.captureWasDeclined = true
            } catch {
                let alert = NSAlert()
                alert.messageText = "The screenshot could not be taken"
                alert.informativeText = error.localizedDescription
                NSApp.activate()
                alert.runModal()
            }
        }
    }

    @objc func showSettings(_ sender: Any?) {
        let settings =
            settings
            ?? SettingsWindow(preferences: preferences) { [unowned self] in setGlobalShortcut($0) }
        settings.delegate = self
        self.settings = settings
        NSApp.activate()
        settings.makeKeyAndOrderFront(nil)
        // macOS may refuse to activate the app, and the window would open behind the others.
        settings.orderFrontRegardless()
    }

    @objc func showAbout(_ sender: Any?) {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(sender)
    }

    @objc func quit(_ sender: Any?) {
        NSApp.terminate(sender)
    }
}

extension AppDelegate: NSMenuItemValidation {
    /// While a capture is running its overlay owns the keyboard: ⌘Q must not throw the drawing away.
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        !isCapturing
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        let shortcut = preferences.shortcut
        menu.items[0].keyEquivalent = shortcut?.keyEquivalent ?? ""
        menu.items[0].keyEquivalentModifierMask = shortcut?.modifiers ?? []
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        settings = nil
    }
}
