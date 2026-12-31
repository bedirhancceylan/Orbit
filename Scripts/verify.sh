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
for arch in arm64 x86_64; do xcrun lipo Orbit.app/Contents/MacOS/Orbit -verify_arch "$arch"; done
"$scripts/dmg.sh" verify "$PWD/Orbit.app" "$PWD/Orbit.dmg"
echo "Disk imajı içindeki uygulama Orbit.app ile eşleşiyor."
