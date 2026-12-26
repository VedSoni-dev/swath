#!/bin/bash
# Builds the unsigned iPhone app file for a release. Iris, AltStore or SideStore signs it with the person's own Apple ID.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' project.yml)
xcodegen generate -q
rm -rf build/ipa && mkdir -p build/ipa/Payload
xcodebuild -project Swath.xcodeproj -scheme Swath -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build 2>/dev/null | grep -E 'error:|BUILD'
cp -R build/dd/Build/Products/Release-iphoneos/Swath.app build/ipa/Payload/
xattr -cr build/ipa/Payload
(cd build/ipa && COPYFILE_DISABLE=1 zip -qry "Swath-$VERSION.ipa" Payload && shasum -a 256 "Swath-$VERSION.ipa" > SHA256SUMS.txt && cat SHA256SUMS.txt)
ls -la build/ipa/*.ipa
