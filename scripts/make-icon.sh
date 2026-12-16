#!/bin/bash
# Regenerates Resources/AppIcon.icns and Resources/AppIcon-Dark.icns.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
swiftc -O scripts/make-icon.swift -o "$TMP/make-icon"
"$TMP/make-icon" "$TMP"
iconutil -c icns "$TMP/AppIcon.iconset" -o Resources/AppIcon.icns
iconutil -c icns "$TMP/AppIcon-Dark.iconset" -o Resources/AppIcon-Dark.icns
rm -rf "$TMP"
echo "✓ Resources/AppIcon.icns, Resources/AppIcon-Dark.icns"
