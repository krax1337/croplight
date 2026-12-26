import AppKit
import Carbon.HIToolbox
import Testing

@testable import Croplight

@Test func displayTextUsesApplesModifierOrder() {
    #expect(Shortcut(keyCode: kVK_ANSI_9, modifiers: [.command, .shift]).displayText == "⇧⌘9")
    #expect(
        Shortcut(keyCode: kVK_Space, modifiers: [.command, .shift, .option, .control]).displayText
            == "⌃⌥⇧⌘Space")
}

@Test(arguments: [
    (kVK_ANSI_C, "C"), (kVK_Return, "↩"), (kVK_Delete, "⌫"), (kVK_ForwardDelete, "⌦"),
    (kVK_LeftArrow, "←"), (kVK_PageDown, "⇟"), (kVK_F1, "F1"), (kVK_F20, "F20"),
    (kVK_ANSI_Keypad5, "Keypad 5"), (kVK_ANSI_KeypadEnter, "⌤"),
])
func displayTextNamesTheKey(keyCode: Int, name: String) {
    #expect(Shortcut(keyCode: keyCode, modifiers: .command).displayText == "⌘" + name)
}

/// A capital letter would add ⇧ to the shortcut shown in the menu.
@Test func menuGetsTheUnshiftedCharacter() {
    #expect(Shortcut(keyCode: kVK_ANSI_C, modifiers: [.command, .shift]).keyEquivalent == "c")
    #expect(Shortcut(keyCode: kVK_F12, modifiers: []).keyEquivalent == "\u{F70F}")
}

@Test func carbonModifiersMatchTheRecordedOnes() {
    #expect(Shortcut(keyCode: kVK_ANSI_9, modifiers: [.command, .shift]).carbonModifiers == 0x300)
    #expect(Shortcut(keyCode: kVK_ANSI_9, modifiers: [.control, .option]).carbonModifiers == 0x1800)
}

@Test func shortcutsThatWouldTakeAwayTypingAreRejected() {
    #expect(!Shortcut(keyCode: kVK_ANSI_A, modifiers: []).isAcceptable)
    #expect(!Shortcut(keyCode: kVK_ANSI_A, modifiers: .shift).isAcceptable)
    #expect(!Shortcut(keyCode: kVK_LeftArrow, modifiers: .shift).isAcceptable)
    #expect(Shortcut(keyCode: kVK_ANSI_A, modifiers: .option).isAcceptable)
    #expect(Shortcut(keyCode: kVK_F13, modifiers: []).isAcceptable)
}

@Test func onlyEnabledSystemShortcutsAreInTheWay() {
    let hotKeys: [[String: Any]] = [
        // ⇧⌘3, turned off by the user.
        [
            "kHISymbolicHotKeyCode": 20, "kHISymbolicHotKeyModifiers": 0x300,
            "kHISymbolicHotKeyEnabled": false,
        ],
        // ⇧⌘4
        ["kHISymbolicHotKeyCode": 21, "kHISymbolicHotKeyModifiers": 0x300, "kHISymbolicHotKeyEnabled": true],
        // ⌃←
        [
            "kHISymbolicHotKeyCode": 123, "kHISymbolicHotKeyModifiers": 0x21000,
            "kHISymbolicHotKeyEnabled": true,
        ],
        // 🌐⌃F
        [
            "kHISymbolicHotKeyCode": 3, "kHISymbolicHotKeyModifiers": 0x21000,
            "kHISymbolicHotKeyEnabled": true,
        ],
    ]
    #expect(!Shortcut(keyCode: kVK_ANSI_3, modifiers: [.command, .shift]).isEnabled(in: hotKeys))
    #expect(Shortcut(keyCode: kVK_ANSI_4, modifiers: [.command, .shift]).isEnabled(in: hotKeys))
    #expect(!Shortcut(keyCode: kVK_ANSI_4, modifiers: .command).isEnabled(in: hotKeys))
    #expect(Shortcut(keyCode: kVK_LeftArrow, modifiers: .control).isEnabled(in: hotKeys))
    #expect(!Shortcut(keyCode: kVK_ANSI_F, modifiers: .control).isEnabled(in: hotKeys))
}
