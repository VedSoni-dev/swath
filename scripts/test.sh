#!/bin/bash
# Logic tests, on this Mac (no simulator needed). Makes the sample library on first run.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -d build/fixtures ] || swift scripts/make-fixtures.swift build/fixtures 2>/dev/null
xcodegen generate -q
xcodebuild test -project Swath.xcodeproj -scheme SwathTests -destination 'platform=macOS,variant=Mac Catalyst' \
  -derivedDataPath build/dd 2>&1 | tee build/test.log | grep -v CoreData | grep -E "error:|warning: .*Swath/|Test Case.*(passed|failed)|Executed|TEST (SUCC|FAIL)" | sort -u
