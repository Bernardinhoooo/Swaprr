#!/bin/bash
# Builds build/Swaprr.app with swiftc — no Xcode or SwiftPM needed.
# The app is universal: it runs on Apple Silicon and Intel Macs.
#   scripts/build-app.sh          build
#   scripts/build-app.sh --open   build and open the app
set -euo pipefail
cd "$(dirname "$0")/.."

WEBP_VERSION="v1.5.0"
WEBP="vendor/libwebp-src"
MIN_MACOS="14.0"
ARCHS=(arm64 x86_64)

# 1. libwebp, universal (macOS reads WebP but can't write it)
if [ ! -f "$WEBP/.universal-$WEBP_VERSION" ]; then
  echo "→ A compilar libwebp $WEBP_VERSION…"
  [ -d "$WEBP" ] || git clone --quiet --depth 1 --branch "$WEBP_VERSION" https://github.com/webmproject/libwebp "$WEBP"
  make -s -C "$WEBP" -f makefile.unix clean >/dev/null 2>&1 || true
  make -s -C "$WEBP" -f makefile.unix -j8 src/libwebp.a sharpyuv/libsharpyuv.a \
    CFLAGS="-O2 -DNDEBUG -mmacosx-version-min=$MIN_MACOS -arch arm64 -arch x86_64" >/dev/null
  touch "$WEBP/.universal-$WEBP_VERSION"
fi

# 2. The app, once per architecture, then glued together
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
echo "→ A compilar Swaprr $VERSION…"
mkdir -p build/obj
SLICES=()
for arch in "${ARCHS[@]}"; do
  swiftc Sources/Swaprr/*.swift \
    -O -swift-version 5 -parse-as-library \
    -target "$arch-apple-macosx$MIN_MACOS" \
    -I vendor/CWebP \
    "$WEBP/src/libwebp.a" "$WEBP/sharpyuv/libsharpyuv.a" \
    -module-cache-path build/obj/cache-$arch \
    -o "build/obj/Swaprr-$arch"
  SLICES+=("build/obj/Swaprr-$arch")
done

# 3. The bundle
APP="build/Swaprr.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/Swaprr"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/AppIcon-Dark.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP" 2>/dev/null
echo "✓ $APP ($(lipo -archs "$APP/Contents/MacOS/Swaprr"))"

[ "${1:-}" = "--open" ] && open "$APP"
exit 0
