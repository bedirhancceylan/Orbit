#!/bin/bash
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."
[[ $# == 0 || ( $# == 1 && "$1" == --stage ) ]] || { echo "Scripts/build.sh [--stage]" >&2; exit 2; }
source Scripts/sources.sh
sdk="$(xcrun --sdk macosx --show-sdk-path)"
service=""
if [[ -n ${ORBIT_SERVICE_URL:-} ]]; then
    service="$(xcrun swift Scripts/Packaging/ServiceOrigin.swift)"
fi
build="$(mktemp -d -t OrbitRelease)"
trap 'rm -rf -- "$build"' EXIT
dest="$PWD/dist"
if [[ ${1:-} == --stage ]]; then dest="$PWD/.build/Staged"; fi
stage="$build/image"
app="$stage/Orbit.app"
mkdir -p "$dest" "$build/Orbit.iconset" "$app/Contents/MacOS" "$app/Contents/Resources"
# Use the same native SDK and deployment target as the UI and panel tests.
# SwiftBuild on this host linked the deployment version as the SDK version,
# which made AppKit draw the settings with legacy controls.
for arch in arm64 x86_64; do
    slice="$build/$arch"
    mkdir "$slice"
    common=(-swift-version 5 -O -sdk "$sdk" -target "$arch-apple-macosx15.0")
    xcrun swiftc "${common[@]}" -emit-library -static -emit-module -module-name Engine \
      -emit-module-path "$slice/Engine.swiftmodule" Sources/Engine/*.swift -o "$slice/libEngine.a"
    xcrun swiftc "${common[@]}" -j 6 -I "$slice" -L "$slice" -lEngine -module-name Desk \
      "${desk_sources[@]}" -o "$slice/Orbit"
done
xcrun lipo -create "$build/arm64/Orbit" "$build/x86_64/Orbit" -output "$app/Contents/MacOS/Orbit"
for arch in arm64 x86_64; do xcrun lipo -verify_arch "$arch" "$app/Contents/MacOS/Orbit"; done
xcrun vtool -show-build "$app/Contents/MacOS/Orbit"
cp Resources/Info.plist "$app/Contents/Info.plist"
if [[ -n $service ]]; then
    /usr/libexec/PlistBuddy -c "Add :OrbitServiceURL string $service" "$app/Contents/Info.plist"
fi
cp Resources/ReadMe.txt "$app/Contents/Resources/Beni Oku.txt"
plutil -lint "$app/Contents/Info.plist"
xcrun swiftc -parse-as-library Sources/Desk/UI/OrbitMark.swift Scripts/Packaging/Icon.swift -o "$build/icon"
"$build/icon" "$build/Orbit.iconset"
iconutil -c icns "$build/Orbit.iconset" -o "$app/Contents/Resources/Orbit.icns"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict --verbose=2 "$app"
Scripts/dmg.sh package "$app" "$build/Orbit.dmg"
bash Scripts/Packaging/Publish.sh "$app" "$build/Orbit.dmg" "$dest"
