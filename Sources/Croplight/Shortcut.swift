import AppKit
import Carbon.HIToolbox

/// A key combination that works in every app.
nonisolated struct Shortcut: Equatable, Sendable {
    /// Virtual key code (`kVK_…`), so the combination does not depend on the keyboard layout.
    var keyCode: Int
    /// Only ⌃, ⌥, ⇧ and ⌘.
    var modifiers: NSEvent.ModifierFlags

    static let allowedModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    /// Whether taking the combination away from every other app leaves the keyboard usable.
    var isAcceptable: Bool {
        !modifiers.isDisjoint(with: [.control, .option, .command]) || Self.functionKeys.contains(keyCode)
    }

    var carbonModifiers: Int {
        Self.modifierKeys.reduce(0) { modifiers.contains($1.flag) ? $0 | $1.carbon : $0 }
    }

    /// Whether macOS has the combination turned on for itself, for example ⇧⌘3.
    @MainActor var isUsedByMacOS: Bool {
        var hotKeys: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&hotKeys) == noErr,
            let hotKeys = hotKeys?.takeRetainedValue() as? [[String: Any]]
        else { return false }
        return isEnabled(in: hotKeys)
    }

    /// - Parameter hotKeys: Entries in the format of `CopySymbolicHotKeys`.
    func isEnabled(in hotKeys: [[String: Any]]) -> Bool {
        hotKeys.contains { hotKey in
            guard hotKey[kHISymbolicHotKeyEnabled] as? Bool == true,
                hotKey[kHISymbolicHotKeyCode] as? Int == keyCode,
                let modifiers = hotKey[kHISymbolicHotKeyModifiers] as? Int
            else { return false }
            // Arrows and function keys always carry the fn flag. On any other key it means that 🌐 is
            // part of the shortcut: 🌐⌃F is not ⌃F.
            let needsGlobe = modifiers & Int(kEventKeyModifierFnMask) != 0 && !setsFunctionFlag
            return !needsGlobe && modifiers & Self.carbonModifierMask == carbonModifiers
        }
    }

    /// As in a menu, for example `⇧⌘9`.
    @MainActor var displayText: String {
        Self.modifierKeys.filter { modifiers.contains($0.flag) }.map(\.symbol).joined() + keyName
    }

    /// The character that stands for the key in `NSMenuItem.keyEquivalent`.
    @MainActor var keyEquivalent: String {
        Self.specialKeys[keyCode].map { String($0.keyEquivalent) } ?? layoutCharacter ?? ""
    }

    @MainActor private var keyName: String {
        if let special = Self.specialKeys[keyCode] { return special.name }
        guard let character = layoutCharacter else { return "Key \(keyCode)" }
        // The capital of ß is two letters, SS.
        let capital = character.uppercased()
        let name = capital.count == 1 ? capital : character
        return Self.keypadKeys.contains(keyCode) ? "Keypad \(name)" : name
    }

    /// What the key types in the user's Latin layout: with a Russian one active, C must not read С.
    @MainActor private var layoutCharacter: String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = CFDataGetBytePtr(layout).withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) {
            UCKeyTranslate(
                $0, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters)
        }
        let text = String(utf16CodeUnits: characters, count: length)
        guard status == noErr, let first = text.unicodeScalars.first,
            first.properties.generalCategory != .control
        else { return nil }
        return text
    }

    /// AppKit gives exactly the keys that set the fn flag by themselves a character in this range.
    private var setsFunctionFlag: Bool {
        Self.specialKeys[keyCode].map { (0xF700...0xF8FF).contains($0.keyEquivalent.value) } ?? false
    }

    /// In the order in which Apple writes them.
    private static let modifierKeys: [(flag: NSEvent.ModifierFlags, carbon: Int, symbol: String)] = [
        (.control, controlKey, "⌃"),
        (.option, optionKey, "⌥"),
        (.shift, shiftKey, "⇧"),
        (.command, cmdKey, "⌘"),
    ]

    private static let carbonModifierMask = modifierKeys.reduce(0) { $0 | $1.carbon }

    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    /// The keypad keys that type the same character as a key of the main block.
    private static let keypadKeys: Set = [
        kVK_ANSI_Keypad0, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4,
        kVK_ANSI_Keypad5, kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9,
        kVK_ANSI_KeypadDecimal, kVK_ANSI_KeypadDivide, kVK_ANSI_KeypadEquals, kVK_ANSI_KeypadMinus,
        kVK_ANSI_KeypadMultiply, kVK_ANSI_KeypadPlus,
    ]

    /// The keys that type no visible character.
    private static let specialKeys: [Int: (name: String, keyEquivalent: Unicode.Scalar)] = {
        var keys: [Int: (name: String, keyEquivalent: Unicode.Scalar)] = [
            kVK_Space: ("Space", " "),
            kVK_Return: ("↩", "\r"),
            kVK_Tab: ("⇥", "\t"),
            kVK_Escape: ("⎋", "\u{1B}"),
            kVK_Delete: ("⌫", "\u{8}"),
            kVK_ForwardDelete: ("⌦", "\u{F728}"),
            kVK_UpArrow: ("↑", "\u{F700}"),
            kVK_DownArrow: ("↓", "\u{F701}"),
            kVK_LeftArrow: ("←", "\u{F702}"),
            kVK_RightArrow: ("→", "\u{F703}"),
            kVK_Home: ("↖", "\u{F729}"),
            kVK_End: ("↘", "\u{F72B}"),
            kVK_PageUp: ("⇞", "\u{F72C}"),
            kVK_PageDown: ("⇟", "\u{F72D}"),
            kVK_Help: ("Help", "\u{F746}"),
            kVK_ANSI_KeypadEnter: ("⌤", "\u{3}"),
            kVK_ANSI_KeypadClear: ("⌧", "\u{F739}"),
        ]
        for (index, keyCode) in functionKeys.enumerated() {
            keys[keyCode] = ("F\(index + 1)", Unicode.Scalar(NSF1FunctionKey + index)!)
        }
        return keys
    }()
}
