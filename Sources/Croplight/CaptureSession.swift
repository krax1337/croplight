import AppKit
import UniformTypeIdentifiers

/// One use of the tool: freezes every display, lets the user crop and mark one of them, then
/// copies, saves, prints or shares the result.
final class CaptureSession: NSObject {
    /// A sharing service works on after its session is over, and AppKit holds its delegate weakly.
    /// Not every service reports back, so the last one may stay here until the next share.
    private static var sharing: CaptureSession?

    private let preferences: Preferences
    private let fileName = CaptureSession.fileName(for: .now)
    private let screenFrames = NSScreen.screens.map(\.frame)
    private var previousApp = NSWorkspace.shared.frontmostApplication
    private var panels: [OverlayPanel] = []
    /// Resumed when the overlay has to go, with the screenshot to copy if there is one.
    private var finished: CheckedContinuation<Screenshot?, Never>?
    /// Whether a save, print or share is under way. The overlays on other displays stay usable meanwhile.
    private var isDelivering = false
    private var printed: CheckedContinuation<Bool, Never>?
    private var picker: NSSharingServicePicker?
    private var sharedFile: URL?

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    /// Returns once the overlay is gone and the result is delivered.
    ///
    /// Throws `SCStreamError.userDeclined` when macOS does not let the app record the screen.
    func run() async throws {
        panels = try await ScreenCapture.freezeDisplays().map { screen, image in
            OverlayPanel(screen: screen, image: image, preferences: preferences)
        }
        // Pictures of displays that have changed meanwhile would not fit them.
        guard !panels.isEmpty, NSScreen.screens.map(\.frame) == screenFrames else { return }

        NotificationCenter.default.addObserver(
            self, selector: #selector(screenParametersDidChange),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appDidActivate),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        for panel in panels {
            panel.overlay.delegate = self
            panel.orderFrontRegardless()
        }
        activePanel?.makeKey()

        let screenshot = await withCheckedContinuation { finished = $0 }

        closePanels()
        if Self.sharing !== self {
            returnFocus()
        }
        if let screenshot {
            let png = try await screenshot.png(at: preferences.outputScale(for: screenshot.scale))
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(png, forType: .png)
        }
    }

    private func finish(copying screenshot: Screenshot? = nil) {
        finished?.resume(returning: screenshot)
        finished = nil
    }

    /// The one that gets the keyboard: with the selection, else under the pointer.
    private var activePanel: OverlayPanel? {
        // `NSMouseInRect` because at the very top of a display the pointer is at `maxY`.
        let pointer = NSEvent.mouseLocation
        return panels.first { $0.overlay.screenshot != nil }
            ?? panels.first { NSMouseInRect(pointer, $0.frame, false) } ?? panels.first
    }

    /// An overlay on screen, which may belong to a later session.
    private static var visibleOverlay: NSWindow? {
        NSApp.windows.first { $0 is OverlayPanel && $0.isVisible }
    }

    private func closePanels() {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        for panel in panels {
            for sheet in panel.sheets {
                panel.endSheet(sheet, returnCode: .cancel)
            }
            panel.close()
        }
        panels = []
    }

    /// Sheets and sharing services make the app active. The user goes on where they were, unless they
    /// are taking the next screenshot already.
    private func returnFocus() {
        guard NSApp.isActive, Self.visibleOverlay == nil, let previousApp, previousApp != .current
        else { return }
        NSApp.yieldActivation(to: previousApp)
        previousApp.activate(from: .current)
    }

    /// Also posted when only the Dock or a colour profile changed, which the overlay survives.
    @objc private func screenParametersDidChange() {
        if NSScreen.screens.map(\.frame) != screenFrames {
            finish()
        }
    }

    /// ⌘Tab works under the overlay too, and would give the keyboard to an app nobody can see.
    @objc private func appDidActivate(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        // The lock screen has to keep it.
        guard let app, app != .current, app.bundleIdentifier != "com.apple.loginwindow" else { return }
        previousApp = app
        Task {
            // AppKit notices only a moment later that the overlay has lost the keyboard.
            try? await Task.sleep(for: .milliseconds(300))
            if !isDelivering { activePanel?.makeKey() }
        }
    }

    static func fileName(for date: Date, in timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "Screenshot \(formatter.string(from: date)).png"
    }
}

// MARK: - Actions

extension CaptureSession: OverlayViewDelegate {
    func overlayDidStartSelection(_ overlay: OverlayView) {
        for panel in panels where panel.overlay !== overlay {
            panel.overlay.clearSelection()
        }
    }

    func overlay(_ overlay: OverlayView, perform action: OverlayView.Action) {
        switch action {
        case .close:
            finish()
        case .copy:
            if let screenshot = overlay.screenshot {
                finish(copying: screenshot)
            }
        case .save:
            deliver(from: overlay, by: save)
        case .print:
            deliver(from: overlay, by: sendToPrinter)
        case .share(let anchor):
            deliver(from: overlay) { try await self.share($0, over: $1, from: anchor) }
        }
    }

    /// Runs an action that may be cancelled, or fail, and then goes back to the overlay.
    private func deliver(
        from overlay: OverlayView, by action: @escaping (Screenshot, NSWindow) async throws -> Void
    ) {
        guard !isDelivering, let window = overlay.window, let screenshot = overlay.screenshot else { return }
        isDelivering = true
        // Without this the keyboard stays with the app the user was in.
        NSApp.activate()
        Task {
            do {
                try await action(screenshot, window)
            } catch {
                await present(error, over: window)
            }
            isDelivering = false
        }
    }

    private func present(_ error: Error, over window: NSWindow) async {
        let alert = NSAlert(error: error)
        NSApp.activate()
        // The user may have closed the overlay while the file was being written, and may have opened the
        // next one, which would hide a window of its own.
        if let overlay = window.isVisible ? window : Self.visibleOverlay {
            await alert.beginSheetModal(for: overlay)
        } else {
            alert.runModal()
        }
    }

    private func save(_ screenshot: Screenshot, over window: NSWindow) async throws {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = fileName
        panel.directoryURL = preferences.saveFolder
        guard await panel.beginSheetModal(for: window) == .OK, let file = panel.url else { return }

        try await screenshot.writePNG(to: file, at: preferences.outputScale(for: screenshot.scale))
        preferences.saveFolder = file.deletingLastPathComponent()
        finish()
    }

    private func sendToPrinter(_ screenshot: Screenshot, over window: NSWindow) async {
        let operation = screenshot.printOperation(at: preferences.outputScale(for: screenshot.scale))
        operation.jobTitle = fileName
        let success = await withCheckedContinuation { continuation in
            printed = continuation
            operation.runModal(
                for: window, delegate: self,
                didRun: #selector(printOperationDidRun(_:success:contextInfo:)), contextInfo: nil)
        }
        if success {
            finish()
        }
    }

    @objc private func printOperationDidRun(
        _ operation: NSPrintOperation, success: Bool, contextInfo: UnsafeMutableRawPointer?
    ) {
        printed?.resume(returning: success)
        printed = nil
    }

    private func share(_ screenshot: Screenshot, over window: NSWindow, from anchor: NSView) async throws {
        let folder = URL.temporaryDirectory.appending(path: "Croplight", directoryHint: .isDirectory)
        let file = try Self.sharedFile(named: fileName, in: folder)
        try await screenshot.writePNG(to: file, at: preferences.outputScale(for: screenshot.scale))
        guard window.isVisible else { return }

        let picker = NSSharingServicePicker(items: [file])
        picker.delegate = self
        self.picker = picker
        sharedFile = file
        picker.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    }

    /// The place for a file to share, cleared of files from more than a day ago. Younger ones may still
    /// be on their way: a service reads its file whenever it gets to it.
    static func sharedFile(named name: String, in folder: URL) throws -> URL {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let dayAgo = Date.now.addingTimeInterval(-24 * 60 * 60)
        for file in try fileManager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
        {
            let modified = try file.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
            if let modified, modified < dayAgo {
                try fileManager.removeItem(at: file)
            }
        }
        return folder.appending(path: name)
    }
}

extension CaptureSession: NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    func sharingServicePicker(
        _ picker: NSSharingServicePicker, delegateFor service: NSSharingService
    ) -> NSSharingServiceDelegate? {
        self
    }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        guard service != nil else {
            // Nobody is going to read the file. If this fails, a later share deletes it.
            if let sharedFile { try? FileManager.default.removeItem(at: sharedFile) }
            return
        }
        Self.sharing = self
        finish()
    }

    func sharingService(_ service: NSSharingService, didShareItems items: [Any]) {
        sharingDidEnd()
    }

    func sharingService(_ service: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        sharingDidEnd()
    }

    private func sharingDidEnd() {
        returnFocus()
        Self.sharing = nil
    }
}

extension Preferences {
    /// Where the user saved last, the Desktop before the first time.
    fileprivate var saveFolder: URL {
        get { defaults.url(forKey: "saveFolder") ?? .desktopDirectory }
        nonmutating set { defaults.set(newValue, forKey: "saveFolder") }
    }
}

extension Screenshot {
    /// Prints on one page, centred, no larger than on screen.
    fileprivate func printOperation(at outputScale: CGFloat) -> NSPrintOperation {
        let image = NSImage(cgImage: image(at: outputScale), size: selection.size)
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.orientation = image.size.width > image.size.height ? .landscape : .portrait
        info.horizontalPagination = .fit
        info.verticalPagination = .fit
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true
        let view = NSImageView(image: image)
        view.setFrameSize(image.size)
        return NSPrintOperation(view: view, printInfo: info)
    }
}
