<div align="center">

<img src="docs/icon.svg" width="96" alt="">

# Croplight

**Press, drag, done.** A tiny native screenshot tool for macOS: the screen freezes and dims, you light up the part you want, draw on it if you like, and copy, save, print or share it. The simplicity of Lightshot, without the cloud.

[![CI](https://github.com/krax1337/croplight/actions/workflows/ci.yml/badge.svg)](https://github.com/krax1337/croplight/actions/workflows/ci.yml)
[![macOS 26+](https://img.shields.io/badge/macOS-26%2B%20%C2%B7%20Apple%20silicon-33373F?logo=apple&logoColor=white)](#-install)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](Package.swift)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-green)](LICENSE)

<img src="docs/screen.webp" width="860" alt="A dimmed satellite photo with one lit area. An arrow, an ellipse and the words Uzynaral Strait are drawn on it, the drawing tools stand to its right, and the share, print, copy, save and close buttons below">

</div>

## ✨ Why

- 🎯 **One gesture.** Press <kbd>⇧</kbd><kbd>⌘</kbd><kbd>9</kbd>, drag, <kbd>⌘</kbd><kbd>C</kbd>. The tools appear next to the selection, and there is no editor window to go through.
- 🧊 **A frozen screen.** Every display is captured the moment you press the shortcut, so a playing video or a moving chart stands still while you choose the area.
- ✏️ **Draw in place.** Pencil, line, arrow, ellipse, rectangle, marker and text, with undo. Marks stay sharp at full Retina resolution.
- 🪶 **Small.** A 0.2 MB download, 0.6 MB installed and about 15 MB of memory between screenshots, more once you have opened macOS's own save, print or color panel. Plain AppKit, no bundled frameworks, no background work.
- 🔒 **Private.** No account, no upload, no update check: it makes no network connections.

Independent project, not affiliated with Skillbrains or Lightshot.

## 📦 Install

Requirements: macOS 26 or later on Apple silicon.

```sh
brew install --cask krax1337/tap/croplight
```

Keep the full name. Since version 6 Homebrew loads casks from other people's taps only after you trust them, and installing by the full name trusts this one cask and nothing else in the tap. If you tapped `krax1337/tap` before and want the short name, run `brew trust --cask krax1337/tap/croplight` first.

> [!NOTE]
> **Croplight is signed, but not notarised by Apple**, which takes a paid developer account. macOS would normally refuse to open such an app after a download, so the cask removes the quarantine flag from it. How to check the download, or to build it yourself instead, is below.

<details>
<summary><b>📥 Without Homebrew</b></summary>

Download `Croplight-<version>.zip` from the [latest release](https://github.com/krax1337/croplight/releases/latest), unpack it, move Croplight to Applications and run:

```sh
xattr -dr com.apple.quarantine /Applications/Croplight.app
```

</details>

<details>
<summary><b>🔏 Verify the download</b></summary>

```sh
shasum -a 256 --check SHA256SUMS
gh attestation verify Croplight-<version>.zip --repo krax1337/croplight \
  --signer-workflow krax1337/croplight/.github/workflows/release.yml \
  --source-ref refs/tags/v<version>
```

The second command checks the build provenance: that the archive was built by this repository's [Release workflow](.github/workflows/release.yml) from the tagged commit.

Every release is signed with the same certificate. In a clone of this repository, this checks the installed app against it:

```sh
codesign --verify --strict -R packaging/signing-requirement.txt /Applications/Croplight.app
```

</details>

<details>
<summary><b>🛠 Build from source</b></summary>

You need Xcode 26 or its Command Line Tools (Swift 6.2 or later with the macOS 26 SDK).

```sh
git clone https://github.com/krax1337/croplight && cd croplight
scripts/bundle.sh
```

The result, `build/Croplight Dev.app`, has its own name and bundle ID, so it asks for its own permission and does not disturb an installed release. It is signed ad hoc: after a rebuild macOS sees a different app, and you have to allow it again.

</details>

## 🚀 First run

1. **Open** Croplight. It has no Dock icon, look for the dashed rectangle in the menu bar.
2. **Allow** it to record the screen. macOS asks the first time; turn Croplight on under **System Settings › Privacy & Security › Screen & System Audio Recording**. If it is not in the list, click **+** and choose it in Applications. While the permission is missing, Croplight opens its settings window with a button that leads there.
3. **Let macOS quit and reopen** Croplight when it offers to.
4. **Press** <kbd>⇧</kbd><kbd>⌘</kbd><kbd>9</kbd>.

## 🖱 Using it

Drag out an area on any display. Drag inside it to move it, or drag an edge or a handle to resize it. The badge above it shows the size in pixels.

| Tool | Draws |
| --- | --- |
| **Pencil** | A freehand line |
| **Line**, **Arrow** | A straight line, with or without a head |
| **Ellipse**, **Rectangle** | An outline |
| **Marker** | A wide translucent stroke, for highlighting |
| **Text** | Click where it should start and type. Return adds a line, a click elsewhere finishes and puts the tool away. Then drag the text to move it, pull a corner to resize it, double-click to edit it |
| **Color** | The colour of the next mark |
| **Undo** | Takes back the last change to the marks |

- **A tool stays on** until you click it again. Only then does dragging move the selection. Text is the exception: it is put away after each text.
- **Scroll** to change the size of the pencil, the marker or the text. The pointer shows the size and colour you will get.
- **Hold <kbd>⇧</kbd>** for straight lines in 45° steps, circles and squares.
- **Marks stay on the picture.** Moving or resizing the selection changes what is cropped, never where a mark is.

| Key | Action |
| --- | --- |
| <kbd>⇧</kbd><kbd>⌘</kbd><kbd>9</kbd> | Take a screenshot, from any app |
| <kbd>⌘</kbd><kbd>C</kbd> | Copy and close |
| <kbd>⌘</kbd><kbd>S</kbd> | Save as PNG |
| <kbd>⌘</kbd><kbd>P</kbd> | Print |
| <kbd>⌘</kbd><kbd>Z</kbd> / <kbd>⇧</kbd><kbd>⌘</kbd><kbd>Z</kbd> | Undo / redo a change to the marks |
| <kbd>⌫</kbd> | Delete the selected text |
| <kbd>⌘</kbd><kbd>A</kbd> | Select the whole display |
| Arrow keys | Move the selection by one pixel, with <kbd>⇧</kbd> by ten |
| <kbd>Esc</kbd> | Finish the text, or close without a screenshot |

## 🔧 Settings

Menu bar icon › **Settings…**

| Setting | Default | Meaning |
| --- | --- | --- |
| **Capture screenshot** | <kbd>⇧</kbd><kbd>⌘</kbd><kbd>9</kbd> | The shortcut. Click it and press another one, or clear it and use the menu |
| **Image size** | 100% | Width and height of screenshots from a Retina display. 100% keeps every pixel, 75% and 50% make smaller images. Other displays always give the full size |
| **Open at login** | Off | Start Croplight with your Mac |

Colour, line widths and text size are remembered as you last used them.

## 🔁 Replacing Lightshot

1. **Quit Lightshot** from its menu bar icon. Both apps use <kbd>⇧</kbd><kbd>⌘</kbd><kbd>9</kbd> by default.
2. **Remove it from login items:** System Settings › General › Login Items & Extensions, select Lightshot, click **−**. Then move it to the Trash.
3. **To use <kbd>⇧</kbd><kbd>⌘</kbd><kbd>3</kbd>** or another shortcut that macOS keeps for itself, turn that one off in System Settings › Keyboard › Keyboard Shortcuts… › Screenshots, then record it in Croplight's settings.

## ⚠️ What it does not do

- **No upload and no links.** To send a screenshot, share it or paste it.
- **No image search**, no screen recording, no scrolling capture.
- **No macOS before 26 and no Intel Macs.**
- **macOS may ask again.** From time to time it wants you to confirm that Croplight may still record the screen. That is a macOS rule for apps of this kind, and Croplight cannot turn it off.

## 🔒 Privacy

Croplight makes no network connections: there is no networking code in it. The screen is captured only when you press the shortcut or choose **Take Screenshot**. The picture stays in memory until the overlay closes, and goes only where you send it: the clipboard, a file, a printer or the app you share it with. Sharing goes through a temporary file, which is deleted by a later share. Settings are kept in the app's own preferences file.

The threat notes and how to report a vulnerability: [SECURITY.md](SECURITY.md).

## 🙏 Credits

The idea and the layout of the tools come from [Lightshot](https://app.prntscr.com) by Skillbrains, which made screenshots this simple in the first place. Croplight is an independent project written from scratch: it is not affiliated with Skillbrains or Lightshot and contains none of their code or artwork.

The picture above shows Lake Balkhash, photographed from the International Space Station by Mike Barratt, NASA ([iss071e012112](https://images.nasa.gov/details/iss071e012112)).

How to report a bug or send a change: [CONTRIBUTING.md](CONTRIBUTING.md). Licence: [Apache-2.0](LICENSE).
