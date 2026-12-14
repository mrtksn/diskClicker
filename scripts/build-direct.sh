#!/bin/bash
# Builds the direct download version of Disk Clicker: not sandboxed, signed
# with Developer ID, notarized, and zipped for a GitHub release.
#
# One-time setup, to store notarization credentials in your keychain
# (use an app-specific password from appleid.apple.com):
#   xcrun notarytool store-credentials diskclicker-notary \
#       --apple-id you@example.com --team-id 6HX53F48JT
#
# Usage: scripts/build-direct.sh          (build, sign, notarize)
#        NOTARIZE=0 scripts/build-direct.sh   (skip notarization, for local testing)
set -euo pipefail

cd "$(dirname "$0")/.."
OUT="build/direct"
PROFILE="${NOTARY_PROFILE:-diskclicker-notary}"
rm -rf "$OUT"
mkdir -p "$OUT"

xcodebuild archive \
    -project diskClicker.xcodeproj \
    -scheme diskClicker \
    -configuration Release \
    -archivePath "$OUT/DiskClicker.xcarchive" \
    CODE_SIGN_ENTITLEMENTS=scripts/direct.entitlements \
    | grep -E "error:|warning:|ARCHIVE (SUCCEEDED|FAILED)"

xcodebuild -exportArchive \
    -archivePath "$OUT/DiskClicker.xcarchive" \
    -exportOptionsPlist scripts/ExportOptions-direct.plist \
    -exportPath "$OUT/export" \
    | grep -E "error:|EXPORT (SUCCEEDED|FAILED)"

APP="$OUT/export/diskClicker.app"
VERSION=$(defaults read "$PWD/$APP/Contents/Info.plist" CFBundleShortVersionString)
ZIP="$OUT/DiskClicker-$VERSION-direct.zip"

# Fail loudly if the sandbox somehow came back.
if codesign -d --entitlements - "$APP" 2>/dev/null | grep -q app-sandbox; then
    echo "error: direct build is sandboxed" >&2
    exit 1
fi

if [ "${NOTARIZE:-1}" = "1" ]; then
    ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
    xcrun notarytool submit "$OUT/notarize.zip" --keychain-profile "$PROFILE" --wait
    xcrun stapler staple "$APP"
    rm "$OUT/notarize.zip"
fi

ditto -c -k --keepParent "$APP" "$ZIP"
echo "Built $ZIP"
