#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts="$PWD/Scripts"
if [[ ${1:-} == --stage ]]; then cd .build/Staged; else cd dist; fi
shasum -a 256 -c SHA256SUMS
codesign --verify --deep --strict --verbose=2 Orbit.app
for arch in arm64 x86_64; do xcrun lipo -verify_arch "$arch" Orbit.app/Contents/MacOS/Orbit; done
"$scripts/dmg.sh" verify "$PWD/Orbit.app" "$PWD/Orbit.dmg"
echo "Disk imajı içindeki uygulama Orbit.app ile eşleşiyor."
