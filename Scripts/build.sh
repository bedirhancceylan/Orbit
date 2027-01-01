#!/bin/bash
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."
[[ $# == 0 || ( $# == 1 && ( "$1" == --stage || "$1" == --developer ) ) ]] || { echo "Scripts/build.sh [--stage|--developer]" >&2; exit 2; }
source Scripts/sources.sh
sdk="$(xcrun --sdk macosx --show-sdk-path)"
service=""
if [[ -n ${ORBIT_SERVICE_URL:-} ]]; then
    service="$(xcrun swift Scripts/Packaging/ServiceOrigin.swift)"
fi
build="$(mktemp -d -t OrbitRelease)"
trap 'rm -rf -- "$build"' EXIT
unset ORBIT_LOCAL_SOURCE
if [[ $# == 0 && -f "$HOME/Library/Application Support/Orbit Developer Update/worktree.json" ]]; then
    ORBIT_LOCAL_SOURCE="$(/usr/bin/python3 -IB Scripts/DeveloperUpdate/local.py snapshot)"
    export ORBIT_LOCAL_SOURCE
fi
dest="$PWD/dist"
if [[ ${1:-} == --stage ]]; then dest="$PWD/.build/Staged"; fi
if [[ ${1:-} == --developer ]]; then
    dest="$PWD/.build/Developer"
    [[ ! -e "$dest/Orbit.app" && ! -L "$dest/Orbit.app" ]] || exit 2
fi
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
    # A restricted local build may not spawn Xcode's nested macro host.
    # Use only the SwiftUI macro library from the selected Apple SDK.
    if [[ ${1:-} == --developer && ${ORBIT_LOCAL_SDK_MACROS:-0} == 1 ]]; then
        macro="$(xcode-select -p)/Platforms/MacOSX.platform/Developer/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib"
        [[ -f "$macro" ]]
        common+=(-Xfrontend -load-plugin-library -Xfrontend "$macro")
    fi
    xcrun swiftc "${common[@]}" -emit-library -static -emit-module -module-name Engine \
      -emit-module-path "$slice/Engine.swiftmodule" Sources/Engine/*.swift -o "$slice/libEngine.a"
    xcrun swiftc "${common[@]}" -j 6 -I "$slice" -L "$slice" -lEngine -module-name Desk \
      "${desk_sources[@]}" -o "$slice/Orbit"
done
xcrun lipo -create "$build/arm64/Orbit" "$build/x86_64/Orbit" -output "$app/Contents/MacOS/Orbit"
# Older lipo consumes every argument after -verify_arch as an architecture.
for arch in arm64 x86_64; do xcrun lipo "$app/Contents/MacOS/Orbit" -verify_arch "$arch"; done
xcrun vtool -show-build "$app/Contents/MacOS/Orbit"
cp Resources/Info.plist "$app/Contents/Info.plist"
if [[ ${1:-} == --developer ]]; then
    # Only the developer build participates in automatic live handoff.
    [[ -f Sources/Desk/Desktop/DeveloperHandoff.swift ]]
    /usr/libexec/PlistBuddy -c "Add :OrbitDeveloperHandoff string 1" "$app/Contents/Info.plist"
fi
if [[ ${1:-} == --developer && -n ${ORBIT_DEVELOPER_SHA:-} ]]; then
    [[ "$ORBIT_DEVELOPER_SHA" =~ ^[0-9a-f]{40}$ ]] || exit 2
    /usr/libexec/PlistBuddy -c "Add :OrbitDeveloperCommit string $ORBIT_DEVELOPER_SHA" "$app/Contents/Info.plist"
fi
if [[ -n $service ]]; then
    /usr/libexec/PlistBuddy -c "Add :OrbitServiceURL string $service" "$app/Contents/Info.plist"
fi
cp Resources/ReadMe.txt "$app/Contents/Resources/Beni Oku.txt"
# macOS asks for a permission in the language of the Mac.
for language in en tr; do
    plutil -lint "Resources/$language.lproj/InfoPlist.strings"
    mkdir "$app/Contents/Resources/$language.lproj"
    cp "Resources/$language.lproj/InfoPlist.strings" "$app/Contents/Resources/$language.lproj/"
done
plutil -lint "$app/Contents/Info.plist"
xcrun swiftc -parse-as-library Sources/Desk/UI/OrbitMark.swift Scripts/Packaging/Icon.swift -o "$build/icon"
"$build/icon" "$build/Orbit.iconset"
iconutil -c icns "$build/Orbit.iconset" -o "$app/Contents/Resources/Orbit.icns"
identity=-
if [[ ${1:-} != --developer ]]; then
    identity="${ORBIT_MAC_IDENTITY:--}"
    if [[ -n ${ORBIT_BUILD_NUMBER:-} ]]; then
        [[ "$ORBIT_BUILD_NUMBER" =~ ^[1-9][0-9]{0,8}$ ]] || exit 2
        plutil -replace CFBundleVersion -string "$ORBIT_BUILD_NUMBER" "$app/Contents/Info.plist"
        # Every release has a name of its own. With one name for all of them nobody
        # can see that an update has arrived.
        name="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
        [[ "$name" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 2
        plutil -replace CFBundleShortVersionString -string "${name%.*}.$ORBIT_BUILD_NUMBER" "$app/Contents/Info.plist"
    fi
    bash Scripts/PublicUpdate/Embed.sh "$app" "${ORBIT_UPDATE_PUBLIC_KEY:-}" "$identity"
    bash Scripts/widgets.sh "$app" "$identity" arm64 x86_64
fi
sign=(--force --sign "$identity")
if [[ "$identity" == - ]]; then sign+=(--timestamp=none); else sign+=(--options runtime --timestamp); fi
codesign "${sign[@]}" "$app"
codesign --verify --deep --strict --verbose=2 "$app"
if [[ ${1:-} == --developer ]]; then
    # The developer helper uses a private checkout, never dist or the user DMG.
    xcrun swift Scripts/QA/DistributionPrivacy.swift "$app"
    mv "$app" "$dest/Orbit.app"
    exit 0
fi
Scripts/dmg.sh package "$app" "$build/Orbit.dmg"
bash Scripts/Packaging/Publish.sh "$app" "$build/Orbit.dmg" "$dest"
