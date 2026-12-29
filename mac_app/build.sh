#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
APP="$ROOT/dist/robotControl.app"
CONTENTS="$APP/Contents"
ARCH="$(uname -m)"

rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"

cp "$ROOT/mac_app/Info.plist" "$CONTENTS/Info.plist"
if [[ -f "$ROOT/mac_app/AppIcon.icns" ]]; then
  cp "$ROOT/mac_app/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"
fi

swiftc \
  -target "${ARCH}-apple-macos13.0" \
  -parse-as-library \
  -O \
  "$ROOT/mac_app/AppDelegate.swift" \
  -o "$CONTENTS/MacOS/robotControl" \
  -framework Cocoa \
  -framework WebKit \
  -framework AVFoundation

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP" >/dev/null
fi

if [[ -w /Applications ]]; then
  rm -rf "/Applications/robotControl.app"
  cp -R "$APP" "/Applications/robotControl.app"
  print "Installed: /Applications/robotControl.app"
fi

print "Built: $APP"
