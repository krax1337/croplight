#!/bin/sh
# Build the release binary, assemble the app in build/ and sign it.
#
#   scripts/bundle.sh                                   ad hoc, as "Croplight Dev.app"
#   CODESIGN_IDENTITY=<SHA-1 or name> scripts/bundle.sh  with the release certificate, as "Croplight.app"
#
# CODESIGN_KEYCHAIN=<file> looks the certificate up in that keychain only. On macOS 26 it has to be
# on the user's search list as well.
set -eu

cd "$(dirname "$0")/.."

swift build --configuration release --arch arm64 --product Croplight
binaries=$(swift build --configuration release --arch arm64 --show-bin-path)

# The file name, because that is what macOS shows when it asks for a permission.
app="Croplight.app"
[ -n "${CODESIGN_IDENTITY:-}" ] || app="Croplight Dev.app"

# Assembled in a new directory, which macOS clears with the rest of $TMPDIR.
stage="$(mktemp -d -t croplight-bundle)/$app"
mkdir -p "$stage/Contents/MacOS" "$stage/Contents/Resources"
cp "$binaries/Croplight" "$stage/Contents/MacOS/"
cp Resources/Info.plist "$stage/Contents/"
cp Resources/AppIcon.icns LICENSE NOTICE "$stage/Contents/Resources/"

if [ -n "${CODESIGN_IDENTITY:-}" ]; then
    set -- --sign "$CODESIGN_IDENTITY"
    if [ -n "${CODESIGN_KEYCHAIN:-}" ]; then
        set -- "$@" --keychain "$CODESIGN_KEYCHAIN"
    fi
else
    # macOS ties the Screen Recording permission and the login item to the first signature it sees
    # for a bundle ID, so an ad hoc build must not use the ID of the released app.
    plutil -replace CFBundleIdentifier -string io.github.krax1337.croplight.dev "$stage/Contents/Info.plist"
    plutil -replace CFBundleName -string "Croplight Dev" "$stage/Contents/Info.plist"
    plutil -replace CFBundleDisplayName -string "Croplight Dev" "$stage/Contents/Info.plist"
    set -- --sign -
fi
codesign --force --options runtime --timestamp=none "$@" "$stage"

# --delete: nothing of an earlier bundle may stay behind.
mkdir -p build
rsync --archive --delete "$stage" build/
codesign --verify --strict --verbose=2 "build/$app"
