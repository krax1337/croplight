# Security policy

## Reporting a vulnerability

Please report vulnerabilities privately through GitHub: **Security → Report a vulnerability** on this repository. Do not open a public issue.

Include the affected version, steps to reproduce and the impact. You will get an acknowledgement within a few days.

## Supported versions

Only the latest release receives fixes.

## Verifying a release

Every archive on the Releases page is built and signed by the `Release` workflow from the tagged commit. The workflow refuses a tag that does not match the version in `Resources/Info.plist` and a section in `CHANGELOG.md`, builds without any dependency cache, uses only actions pinned to a commit, and stops if the packaged app does not satisfy [`packaging/signing-requirement.txt`](packaging/signing-requirement.txt).

```sh
shasum -a 256 --check SHA256SUMS
gh attestation verify Croplight-<version>.zip --repo krax1337/croplight \
  --signer-workflow krax1337/croplight/.github/workflows/release.yml \
  --source-ref refs/tags/v<version>
codesign --verify --strict -R packaging/signing-requirement.txt /Applications/Croplight.app
```

The first command checks that the archive is the one that was published, the second that this workflow built it from that tag, the third that the installed app is signed with the project's certificate. The third needs a clone of this repository.

## Scope notes

- **The certificate is self-signed.** It proves that two releases come from the same key, not who holds the key, and Apple has not scanned the app. The Homebrew cask removes the quarantine flag, so Gatekeeper does not check it either. What you rely on is the checksum in the cask and the build provenance above.
- **The Screen Recording permission** is what macOS protects here, and Croplight holds it for as long as you leave it on. macOS ties it to the app's signature, so a program signed with another key does not inherit it. The app runs with the hardened runtime and no entitlements, which keeps other programs from injecting code into it to use that permission.
- **When it captures.** Only when the shortcut is pressed or **Take Screenshot** is chosen. Every display is captured, because you choose the area afterwards. The images are kept in memory only and are released when the overlay closes.
- **Where a screenshot goes.** Nowhere without an action of yours. Once it is on the clipboard, any app can read it, and Universal Clipboard may hand it to your other devices. A saved file is an ordinary PNG with no protection of its own.
- **What it sends.** Nothing. There is no networking code, no telemetry and no update check.
- **What it stores.** The settings, in `~/Library/Preferences/io.github.krax1337.croplight.plist`, and no history. **Share** is the one action that needs a file of its own: it writes the picture to a `Croplight` folder in your user's private temporary directory and leaves it there, because the app you share with may read it later. Files older than a day are deleted the next time you share, and when you close the share menu without choosing anything the file is deleted at once.
