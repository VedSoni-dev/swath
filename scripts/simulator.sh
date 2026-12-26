#!/bin/bash
# Runs the whole app in a fresh iPhone simulator with the sample photos, videos and contacts, and saves the screenshots.
# usage: scripts/simulator.sh [device name]
set -euo pipefail
cd "$(dirname "$0")/.."
DEVICE=${1:-iPhone 17 Pro}
[ -d build/fixtures ] || swift scripts/make-fixtures.swift build/fixtures
xcodegen generate -q
ID=$(xcrun simctl create "Swath test" "$DEVICE")
trap 'xcrun simctl shutdown "$ID" || true; xcrun simctl delete "$ID" || true' EXIT
xcrun simctl boot "$ID"; xcrun simctl bootstatus "$ID" >/dev/null
xcrun simctl status_bar "$ID" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4
# Photos needs a moment after the first boot before it accepts imports.
for try in 1 2 3 4 5; do xcrun simctl addmedia "$ID" build/fixtures/*.jpg build/fixtures/*.png build/fixtures/*.mov && break; sleep 10; done
xcrun simctl addmedia "$ID" build/fixtures/contacts.vcf
rm -rf build/ui.xcresult build/shots
STATUS=0
xcodebuild test -project Swath.xcodeproj -scheme Swath -destination "id=$ID" -derivedDataPath build/dd -resultBundlePath build/ui.xcresult \
  CODE_SIGNING_ALLOWED=NO 2>&1 | tee build/ui.log | grep -E "error:|Test Case.*(passed|failed)|Executed|TEST (SUCC|FAIL)|BUILD" || STATUS=${PIPESTATUS[0]}
xcrun xcresulttool export attachments --path build/ui.xcresult --output-path build/shots
python3 - <<'P'
import json, os, re
for test in json.load(open("build/shots/manifest.json")):
    for a in test["attachments"]:
        name = re.sub(r"_\d+_[0-9A-F-]{36}", "", a["suggestedHumanReadableName"])
        os.replace("build/shots/" + a["exportedFileName"], "build/shots/" + name)
P
ls build/shots
exit $STATUS
