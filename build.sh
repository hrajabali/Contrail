#!/bin/sh
# Builds Contrail.app in ./build. Pass --install to copy it to /Applications and launch it.
set -e
cd "$(dirname "$0")"
APP="build/Contrail.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
  Sources/main.swift -o "$APP/Contents/MacOS/Contrail"
cp Info.plist "$APP/Contents/Info.plist"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"

# App icon: render the master PNG if missing, then build every size macOS wants.
[ -f Assets/AppIcon.png ] || swift scripts/make-icon.swift Assets/AppIcon.png
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size Assets/AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) Assets/AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$APP"
echo "Built $APP"

if [ "$1" = "--install" ]; then
  pkill -x Contrail 2>/dev/null || true
  rm -rf "/Applications/Contrail.app"
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/Contrail.app"
  open "/Applications/Contrail.app"
fi
