#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
bin="$(swift build -c release --show-bin-path)"
bundle="$PWD/dist/Pendo.app"
contents="$bundle/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Resources/Info.plist "$contents/Info.plist"
plutil -lint "$contents/Info.plist"
install -m 755 "$bin/Pendo" "$contents/MacOS/Pendo"
swift Scripts/Icon.swift .build/Pendo.iconset
iconutil -c icns .build/Pendo.iconset -o "$contents/Resources/Pendo.icns"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
echo "Built $bundle"
