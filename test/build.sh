#!/bin/bash
# Prepares /tmp/ll for e2e.mjs: a test copy of the app with its own settings, and the fake Spotify.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p /tmp/ll
../mac/build.sh /tmp/ll
APP="/tmp/ll/Lens Lyrics.app"
plutil -replace CFBundleIdentifier -string uk.co.archii.lenslyrics.test "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
swiftc -O fake-spotify.swift -o /tmp/ll/fake
cd /tmp/ll && { [ -f package.json ] || npm init -y >/dev/null; } && npm i playwright-core >/dev/null
echo "Ready. Now run: node test/e2e.mjs"
