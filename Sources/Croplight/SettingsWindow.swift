import AppKit
import ServiceManagement

final class SettingsWindow: NSWindow {
    /// Set when a capture was refused. The preflight check can still say yes then, because it does not
    /// see a permission that was taken away while the app was running.
    var captureWasDeclined = false {
        didSet { updatePermissionNotice() }
    }

    private let preferences: Preferences
    private let setGlobalShortcut: (Shortcut?) -> Bool

    private let permissionNotice = NSStackView()
    private let grid = NSGridView()
    private let recorder = ShortcutRecorder()
    private let shortcutMessage = NSTextField(wrappingLabelWithString: "")
    private let imageSize = NSPopUpButton()
    private let openAtLogin = NSButton(checkboxWithTitle: "Open at login", target: nil, action: nil)
    private let loginMessage = NSTextField(wrappingLabelWithString: "")

    /// - Parameter setGlobalShortcut: Makes the shortcut the one that takes a screenshot, `nil` for none.
    ///   Returns `false` when macOS refuses it.
    init(preferences: Preferences, setGlobalShortcut: @escaping (Shortcut?) -> Bool) {
        self.preferences = preferences
        self.setGlobalShortcut = setGlobalShortcut
        super.init(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        title = "Croplight Settings"
        isReleasedWhenClosed = false

        recorder.shortcut = preferences.shortcut
        recorder.delegate = self
        for size in Preferences.imageSizes {
            imageSize.addItem(withTitle: size == 100 ? "100% (full size)" : "\(size)%")
            imageSize.lastItem?.tag = size
        }
        imageSize.selectItem(withTag: preferences.imageSize)
        imageSize.toolTip = "For Retina displays. Screenshots of other displays always keep their full size."
        imageSize.target = self
        imageSize.action = #selector(changeImageSize)
        openAtLogin.target = self
        openAtLogin.action = #selector(changeOpenAtLogin)

        buildContents()
        updatePermissionNotice()
        updateOpenAtLogin()
        show(nil, in: loginMessage)
        applyShortcut()
        layoutIfNeeded()
        center()
    }

    override func becomeKey() {
        super.becomeKey()
        updatePermissionNotice()
        updateOpenAtLogin()
    }

    override func resignKey() {
        super.resignKey()
        recorder.cancelRecording()
    }

    override func close() {
        recorder.cancelRecording()
        super.close()
    }

    private func buildContents() {
        let title = NSTextField(labelWithString: "Allow Croplight to record the screen")
        title.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        let steps = NSTextField(
            wrappingLabelWithString: """
                Turn on Croplight under Screen & System Audio Recording. If it is not in the list, click + \
                and choose it in Applications. macOS then asks to quit and reopen Croplight.
                """)
        steps.isSelectable = false
        let openSettings = NSButton(
            title: "Open System Settings", target: self, action: #selector(openPrivacySettings))
        openSettings.keyEquivalent = "\r"
        permissionNotice.orientation = .vertical
        permissionNotice.alignment = .leading
        permissionNotice.spacing = 8
        permissionNotice.setViews([title, steps, openSettings], in: .top)
        permissionNotice.setCustomSpacing(4, after: title)

        for message in [shortcutMessage, loginMessage] {
            message.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            message.isSelectable = false
        }

        let imageSizeLabel = NSTextField(labelWithString: "Image size:")
        imageSize.setAccessibilityTitleUIElement(imageSizeLabel)
        grid.addRow(with: [NSTextField(labelWithString: "Capture screenshot:"), recorder])
        grid.addRow(with: [NSGridCell.emptyContentView, shortcutMessage])
        grid.addRow(with: [imageSizeLabel, imageSize]).yPlacement = .center
        for control in [openAtLogin, loginMessage] {
            grid.addRow(with: [NSGridCell.emptyContentView, control])
        }
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .none
        grid.row(at: 0).yPlacement = .center
        grid.rowSpacing = 8
        grid.columnSpacing = 8

        grid.column(at: 1).width = 220
        grid.cell(for: shortcutMessage)?.row?.bottomPadding = 4

        let stack = NSStackView(views: [permissionNotice, grid])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        let contents = NSView()
        contents.addSubview(stack)
        contentView = contents

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contents.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: contents.bottomAnchor, constant: -20),
            stack.leadingAnchor.constraint(equalTo: contents.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: contents.trailingAnchor, constant: -20),
            grid.widthAnchor.constraint(equalTo: stack.widthAnchor),
            imageSize.widthAnchor.constraint(equalTo: recorder.widthAnchor),
            steps.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
    }

    /// Shows the text in the row of `label`, or no such row when there is nothing to say.
    private func show(_ message: String?, in label: NSTextField) {
        label.stringValue = message ?? ""
        grid.cell(for: label)?.row?.isHidden = message == nil
        guard let message else { return }
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    // MARK: Shortcut

    private func applyShortcut() {
        let shortcut = recorder.shortcut
        let isRefused = !setGlobalShortcut(shortcut)
        show(
            isRefused
                ? shortcut.map { "macOS did not accept \($0.displayText). Record another shortcut." } : nil,
            in: shortcutMessage)
    }

    // MARK: Screenshots

    @objc private func changeImageSize() {
        preferences.imageSize = imageSize.selectedTag()
    }

    // MARK: Permission

    private func updatePermissionNotice() {
        permissionNotice.isHidden = CGPreflightScreenCaptureAccess() && !captureWasDeclined
    }

    @objc private func openPrivacySettings() {
        NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    // MARK: Login item

    private func updateOpenAtLogin() {
        let isEnabled = SMAppService.mainApp.status == .enabled
        openAtLogin.state = isEnabled ? .on : .off
        if isEnabled { show(nil, in: loginMessage) }
    }

    @objc private func changeOpenAtLogin() {
        let service = SMAppService.mainApp
        let isWanted = openAtLogin.state == .on
        var message: String?
        do {
            if isWanted { try service.register() } else { try service.unregister() }
        } catch {
            message = "Croplight's login item could not be changed: \(error.localizedDescription)"
        }
        if isWanted, service.status == .requiresApproval {
            message = "Turn on Croplight under Login Items in System Settings."
            SMAppService.openSystemSettingsLoginItems()
        }
        show(message, in: loginMessage)
        updateOpenAtLogin()
    }
}

extension SettingsWindow: ShortcutRecorderDelegate {
    func shortcutRecorderDidStart(_ recorder: ShortcutRecorder) {
        show(nil, in: shortcutMessage)
        _ = setGlobalShortcut(nil)
    }

    func shortcutRecorderDidFinish(_ recorder: ShortcutRecorder) {
        if recorder.shortcut != preferences.shortcut { preferences.shortcut = recorder.shortcut }
        applyShortcut()
    }

    func shortcutRecorder(_ recorder: ShortcutRecorder, didReject reason: String) {
        show(reason, in: shortcutMessage)
    }
}
