#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts="$PWD/Scripts"
project="$PWD"
if [[ ${1:-} == --stage ]]; then cd .build/Staged; else cd dist; fi
shasum -a 256 -c SHA256SUMS
codesign --verify --deep --strict --verbose=2 Orbit.app
bundle="$PWD/Orbit.app"
(cd "$project";xcrun swift Scripts/QA/DistributionPrivacy.swift "$bundle")
widgets=Orbit.app/Contents/PlugIns/OrbitWidgets.appex
for arch in arm64 x86_64; do for file in Orbit.app/Contents/MacOS/Orbit "$widgets/Contents/MacOS/OrbitWidgets"; do xcrun lipo "$file" -verify_arch "$arch"; done; done
for key in CFBundleVersion CFBundleShortVersionString; do
    [[ "$(plutil -extract "$key" raw "$widgets/Contents/Info.plist")" == "$(plutil -extract "$key" raw Orbit.app/Contents/Info.plist)" ]]
done
codesign -d --entitlements - --xml "$widgets" 2>/dev/null | grep -q 'com.apple.security.app-sandbox'
"$scripts/dmg.sh" verify "$PWD/Orbit.app" "$PWD/Orbit.dmg"
echo "Disk imajı içindeki uygulama Orbit.app ile eşleşiyor."
