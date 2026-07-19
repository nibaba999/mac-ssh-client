#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/LinkEase SSH.app"
ICON_SOURCE="$ROOT/image/icon.png"
ICONSET="$ROOT/AppBundle/LinkEaseSSH.iconset"

cd "$ROOT"
swift build -c release

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mkdir -p "$ICONSET"
sips -z 16 16 "$ICON_SOURCE" --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32 "$ICON_SOURCE" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32 "$ICON_SOURCE" --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64 "$ICON_SOURCE" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128 "$ICON_SOURCE" --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256 "$ICON_SOURCE" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256 "$ICON_SOURCE" --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512 "$ICON_SOURCE" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512 "$ICON_SOURCE" --out "$ICONSET/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$ICON_SOURCE" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/LinkEaseSSH.icns"
cp "$ROOT/AppBundle/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/.build/release/LinkEaseSSH" "$APP/Contents/MacOS/LinkEaseSSH"
xcrun clang -Os "$ROOT/AppBundle/LinkEaseAskPass.c" -o "$APP/Contents/MacOS/LinkEaseAskPass"
xcrun strip -x -S "$APP/Contents/MacOS/LinkEaseSSH"
chmod +x "$APP/Contents/MacOS/LinkEaseSSH"
chmod +x "$APP/Contents/MacOS/LinkEaseAskPass"

echo "Built: $APP"
