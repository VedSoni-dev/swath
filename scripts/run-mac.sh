#!/bin/bash
# Runs Swath in a phone-sized window on this Mac, on sample files only. usage: scripts/run-mac.sh [screen] [extra args]
# screens: start welcome clean months contacts settings duplicates similar screenshots blurry videos 2026-12
set -euo pipefail
cd "$(dirname "$0")/.."
APP=build/dd/Build/Products/Debug-maccatalyst/Swath.app
if [ -z "${NOBUILD:-}" ]; then
  xcodegen generate -q
  xcodebuild -project Swath.xcodeproj -scheme Swath -configuration Debug -destination 'platform=macOS,variant=Mac Catalyst' \
    -derivedDataPath build/dd CODE_SIGN_IDENTITY=- build 2>&1 | grep -E 'error:|BUILD'
fi
SCREEN=${1:-clean}; shift || true
SWATH_SAMPLES="$PWD/build/fixtures" exec "$APP/Contents/MacOS/Swath" -screen "$SCREEN" "$@"
