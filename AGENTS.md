# Croplight

Menu bar screenshot tool for macOS, a replacement for Lightshot. Swift 6 and AppKit, built with SwiftPM only: there is no Xcode project. Commands are the tasks in `mise.toml`.

## Check a change

1. `mise run lint` and `mise run test` pass.
2. `mise run build` makes `build/Croplight Dev.app`, signed ad hoc. Running it registers a global shortcut and covers every display when pressed, so ask before launching it on a machine somebody is using.
3. A change to the overlay is checked by looking at it: on a Retina and a non-Retina display, over light and dark windows, with the selection in each corner of the screen.
4. A change to `packaging/homebrew`: `brew style` and `brew audit --cask` on the rendered cask in a local tap, and `mise bootstrap packages apply --dry-run`, whose cask reader is stricter than Homebrew's.

## Invariants

- **macOS 26 SDK only.** CI and releases build with Xcode 26. Nothing marked `macos(27.0)` in the headers, even when the local SDK has it.
- **No networking code, no third-party packages, no SwiftUI.** Idle memory, size and the privacy promise in the README depend on it.
- **Nothing runs while idle.** No timers, no polling. Everything a capture allocates is released when the overlay closes.
- **Measure memory on the bundle, opened with `open`.** Only then does `LSEnvironment` in `Info.plist` apply, and without its `MallocSpaceEfficient` malloc keeps the large blocks of every PNG that was encoded.
- **One coordinate space:** points from the display's top-left corner, y down. `OverlayView` is flipped.
- **Marks belong to the frozen screen,** not to the selection. Moving or resizing the selection never moves a mark.
- **Keys go through the main menu and the responder chain,** never by comparing characters: that is what makes ⌘C work on a Russian layout.
- **The module is `MainActor` by default.** Value types and pure functions are `nonisolated`.
- **Tests stay off the user's machine state.** No real screen capture, no `NSPasteboard.general`, no `UserDefaults.standard`, no `SMAppService.register`, no window on screen.
- **Only a release uses the bundle ID `io.github.krax1337.croplight`.** macOS ties the Screen Recording permission and the login item to the first signature it sees for a bundle ID, so an ad hoc build under that ID breaks both for the installed app. `scripts/bundle.sh` switches to `….croplight.dev` when it has no certificate.
- **The signing certificate never changes.** A new one makes every user allow the app again. `packaging/signing-requirement.txt` pins it, and the Release workflow ships nothing that does not satisfy it.
- **No `writable_paths` in the cask.** Homebrew lets a postflight step write to the applications folder anyway, and mise 2026.11.12 rejects the option.

## Conventions

- `Resources/Info.plist` is the only place the version is written, in `CFBundleShortVersionString` and `CFBundleVersion`.
- `Resources/AppIcon.icns` is generated: edit `docs/icon.svg`, then `mise run icon`. The drawing has a separate group for 32 pixels and below.
- GitHub Actions are pinned to a commit SHA with the tag in a comment.
- A release is a tag `vX.Y.Z` that matches `Info.plist` and a `## [X.Y.Z]` section in `CHANGELOG.md`. The steps, and how the certificate was made, are in `CONTRIBUTING.md`.
