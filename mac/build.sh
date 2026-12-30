#!/bin/bash
# Builds "Lens Lyrics.app" into a folder outside iCloud, whose file tags break signing.
# Usage: ./build.sh [output folder, default /Applications]
set -euo pipefail
cd "$(dirname "$0")"
APP="${1:-/Applications}/Lens Lyrics.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp images/MenuIcon.svg images/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Lens Lyrics</string>
<key>CFBundleIdentifier</key><string>uk.co.archii.lenslyrics</string>
<key>CFBundleExecutable</key><string>LensLyrics</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Lens Lyrics checks the position in the song so the words stay in time.</string>
</dict></plist>
PLIST
BIN="$APP/Contents/MacOS/LensLyrics"
for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $ARCH-apple-macos13.0 main.swift PageAddress.swift -o "$BIN-$ARCH"
done
lipo -create "$BIN-arm64" "$BIN-x86_64" -output "$BIN"
rm "$BIN-arm64" "$BIN-x86_64"
# SIGN_ID="Developer ID Application: ..." makes a build that other Macs open without a warning.
codesign --force --options runtime ${SIGN_ID:+--timestamp} --entitlements entitlements.plist --sign "${SIGN_ID:--}" "$APP"
echo "Built $APP"
