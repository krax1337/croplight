import AppKit

/// The menu bar of an accessory app is never shown. Its main menu is what turns ⌘C, ⌘S and the like into
/// actions for the responder chain, whatever the keyboard layout.
enum MainMenu {
    static func make() -> NSMenu {
        let menu = NSMenu()
        menu.items = [
            submenu(
                "Croplight",
                [
                    NSMenuItem(
                        title: "Settings…", action: #selector(AppDelegate.showSettings), keyEquivalent: ","),
                    NSMenuItem(
                        title: "Quit Croplight", action: #selector(AppDelegate.quit), keyEquivalent: "q"),
                ]),
            submenu(
                "File",
                [
                    NSMenuItem(
                        title: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w"),
                    NSMenuItem(
                        title: "Save…", action: #selector(NSDocument.save(_:)), keyEquivalent: "s"),
                    NSMenuItem(
                        title: "Print…", action: #selector(NSDocument.printDocument), keyEquivalent: "p"),
                ]),
            submenu(
                "Edit",
                [
                    NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"),
                    NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"),
                    NSMenuItem(title: "Cut", action: #selector(NSText.cut), keyEquivalent: "x"),
                    NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
                    NSMenuItem(title: "Paste", action: #selector(NSText.paste), keyEquivalent: "v"),
                    NSMenuItem(title: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a"),
                ]),
        ]
        return menu
    }

    private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: title)
        submenu.items = items
        item.submenu = submenu
        return item
    }
}
