#!/bin/bash
# Signs the app, has Apple check it, and makes Lens-Lyrics.zip in /tmp/lens-lyrics.
# Uses the Apple account signed in to Xcode. Usage: TEAM="ARCHII LTD (U7GAQQ64VP)" ./release.sh
set -euo pipefail
cd "$(dirname "$0")"
OUT=/tmp/lens-lyrics; ARCHIVE="$OUT/LensLyrics.xcarchive"; APPS="$ARCHIVE/Products/Applications"
ID=$(echo "$TEAM" | sed 's/.*(\(.*\))/\1/')
rm -rf "$OUT"; mkdir -p "$APPS"
SIGN_ID="Developer ID Application: $TEAM" ./build.sh "$APPS"
APP_INFO="$APPS/Lens Lyrics.app/Contents/Info.plist"; INFO="$ARCHIVE/Info.plist"
P=/usr/libexec/PlistBuddy
$P -c "Add :ArchiveVersion integer 2" -c "Add :Name string 'Lens Lyrics'" -c "Add :SchemeName string 'Lens Lyrics'" \
  -c "Add :CreationDate date '$(date)'" -c "Add :ApplicationProperties dict" \
  -c "Add :ApplicationProperties:ApplicationPath string 'Applications/Lens Lyrics.app'" \
  -c "Add :ApplicationProperties:SigningIdentity string 'Developer ID Application: $TEAM'" \
  -c "Add :ApplicationProperties:Team string $ID" "$INFO" >/dev/null
for KEY in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion; do
  $P -c "Add :ApplicationProperties:$KEY string $($P -c "Print :$KEY" "$APP_INFO")" "$INFO"
done
$P -c "Add :method string developer-id" -c "Add :destination string upload" -c "Add :teamID string $ID" \
  -c "Add :signingStyle string manual" -c "Add :signingCertificate string 'Developer ID Application'" "$OUT/options.plist" >/dev/null
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OUT/options.plist" -exportPath "$OUT/upload"
for _ in $(seq 40); do
  xcodebuild -exportNotarizedApp -archivePath "$ARCHIVE" -exportPath "$OUT/app" >/dev/null 2>&1 && break
  sleep 15
done
xcrun stapler validate "$OUT/app/Lens Lyrics.app"
ditto -c -k --keepParent "$OUT/app/Lens Lyrics.app" "$OUT/Lens-Lyrics.zip"
echo "Ready: $OUT/Lens-Lyrics.zip"
