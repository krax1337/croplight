import AppKit
import Carbon.HIToolbox

/// A shortcut that works in every app for as long as this object lives.
///
/// Carbon on purpose: every other API for global shortcuts needs a permission from the user.
final class HotKey {
    private let action: () -> Void
    private var registration: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// `nil` when macOS refuses the shortcut, which it does for one this app already holds.
    init?(_ shortcut: Shortcut, action: @escaping () -> Void) {
        self.action = action
        let id = EventHotKeyID(signature: 0x4352_4F50, id: 1)  // CROP
        guard
            RegisterEventHotKey(
                UInt32(shortcut.keyCode), UInt32(shortcut.carbonModifiers), id,
                GetApplicationEventTarget(), 0, &registration) == noErr
        else { return nil }

        var pressed = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, context in
                let hotKey = Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue()
                MainActor.assumeIsolated { hotKey.action() }
                return noErr
            },
            1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    isolated deinit {
        if let handler { RemoveEventHandler(handler) }
        if let registration { UnregisterEventHotKey(registration) }
    }
}
