#!/bin/bash
# Builds build/Swaprr.app with swiftc — no Xcode or SwiftPM needed.
#   scripts/build-app.sh          release build
#   scripts/build-app.sh --open   build and open the app
set -euo pipefail
cd "$(dirname "$0")/.."

WEBP_VERSION="v1.5.0"
WEBP="vendor/libwebp-src"
MIN_MACOS="14.0"
ARCH="$(uname -m)"

# 1. libwebp (macOS reads WebP but can't write it)
if [ ! -f "$WEBP/src/libwebp.a" ]; then
  echo "→ A compilar libwebp $WEBP_VERSION…"
  [ -d "$WEBP" ] || git clone --quiet --depth 1 --branch "$WEBP_VERSION" https://github.com/webmproject/libwebp "$WEBP"
  make -s -C "$WEBP" -f makefile.unix -j8 src/libwebp.a sharpyuv/libsharpyuv.a \
    CFLAGS="-O2 -DNDEBUG -mmacosx-version-min=$MIN_MACOS" >/dev/null
fi

# 2. The app
echo "→ A compilar Swaprr…"
mkdir -p build
swiftc Sources/Swaprr/*.swift \
  -O -swift-version 5 -parse-as-library \
  -target "$ARCH-apple-macosx$MIN_MACOS" \
  -I vendor/CWebP \
  "$WEBP/src/libwebp.a" "$WEBP/sharpyuv/libsharpyuv.a" \
  -o build/Swaprr

# 3. The bundle
APP="build/Swaprr.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mv build/Swaprr "$APP/Contents/MacOS/Swaprr"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP" 2>/dev/null
echo "✓ $APP"

[ "${1:-}" = "--open" ] && open "$APP"
exit 0
