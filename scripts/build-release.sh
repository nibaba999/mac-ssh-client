#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="1.0.0"
APP="$ROOT/dist/LinkEase SSH.app"
RELEASE_DIR="$ROOT/release"
DMG="$RELEASE_DIR/LinkEase-SSH-$VERSION.dmg"
ZIP="$RELEASE_DIR/LinkEase-SSH-$VERSION.zip"
STAGING_ROOT="$(mktemp -d /private/tmp/linkease-release.XXXXXX)"
SIGNED_APP="$STAGING_ROOT/LinkEase SSH.app"
INSTALLER_ROOT="$STAGING_ROOT/installer"

cleanup() {
    rm -rf "$STAGING_ROOT"
}
trap cleanup EXIT

"$ROOT/scripts/build-app.sh"
ditto --norsrc "$APP" "$SIGNED_APP"
xattr -cr "$SIGNED_APP"
codesign --force --deep --sign - "$SIGNED_APP" >/dev/null
codesign --verify --deep --strict "$SIGNED_APP"

# Keep the visible app bundle identical to the signed app delivered in the archives.
rm -rf "$APP"
ditto --norsrc "$SIGNED_APP" "$APP"
xattr -cr "$APP"
codesign --verify --deep --strict "$APP"

mkdir -p "$INSTALLER_ROOT"
ditto --norsrc "$SIGNED_APP" "$INSTALLER_ROOT/LinkEase SSH.app"
ln -s /Applications "$INSTALLER_ROOT/Applications"
mkdir -p "$RELEASE_DIR"

ditto -c -k --keepParent "$SIGNED_APP" "$ZIP"
hdiutil create \
    -volname "LinkEase SSH" \
    -srcfolder "$INSTALLER_ROOT" \
    -format UDZO \
    -ov \
    "$DMG" >/dev/null

echo "DMG: $DMG"
echo "ZIP: $ZIP"
