#!/bin/bash
# widgets.sh <Orbit.app> <identity or -> <architecture>...
# Builds the widgets for the gallery of macOS into an app that is not signed yet.
# There is no Xcode project, so this also writes what Xcode adds: the list of the
# buttons, without which macOS shows them and does nothing on a click.
set -euo pipefail
umask 022
[[ $# -ge 3 && -f "$1/Contents/Info.plist" && ! -L "$1" ]] || { echo 'Scripts/widgets.sh <Orbit.app> <identity or -> <architecture>...' >&2; exit 2; }
app="$1" identity="$2"; shift 2
[[ "$app" == /* ]] || app="$PWD/$app"
cd "$(dirname "$0")/.."
source Scripts/sources.sh
bundle="$app/Contents/PlugIns/OrbitWidgets.appex"
[[ ! -e "$bundle" && ! -L "$bundle" ]]
work="$(mktemp -d -t OrbitWidgets)"
trap 'rm -rf -- "$work"' EXIT
sdk="$(xcrun --sdk macosx --show-sdk-path)"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
echo '["AnyResolverProviding","AppEntity","AppEnum","AppExtension","AppIntent","AppIntentsPackage","AppShortcutProviding","AppShortcutsProvider","DynamicOptionsProvider","EntityQuery","ExtensionPointDefining","IntentValueQuery","Resolver","TransientEntity","_AssistantIntentsProvider","_GenerativeFunctionExtractable","_IntentValueRepresentable"]' > "$work/protocols.json"
slices=()
for arch in "$@"; do
    xcrun swiftc -swift-version 5 -O -wmo -parse-as-library -application-extension -module-name OrbitWidgets -sdk "$sdk" -target "$arch-apple-macosx15.0" \
        -emit-const-values-path "$work/$arch.swiftconstvalues" -Xfrontend -const-gather-protocols-file -Xfrontend "$work/protocols.json" \
        "${widget_sources[@]}" -Xlinker -e -Xlinker _NSExtensionMain -o "$work/$arch"
    slices+=("$work/$arch")
done
xcrun lipo -create "${slices[@]}" -output "$bundle/Contents/MacOS/OrbitWidgets"
printf '%s\n' "${widget_sources[@]/#/$PWD/}" > "$work/sources.list"
echo "$work/$1.swiftconstvalues" > "$work/values.list"
xcrun appintentsmetadataprocessor --toolchain-dir "$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain" --module-name OrbitWidgets --sdk-root "$sdk" \
    --xcode-version "$(xcodebuild -version | awk '/Build/{print $3}')" --platform-family macOS --deployment-target 15.0 \
    --bundle-identifier local.kiyi.desktop.widgets --target-triple "$1-apple-macosx15.0" --source-file-list "$work/sources.list" \
    --swift-const-vals-list "$work/values.list" --binary-file "$bundle/Contents/MacOS/OrbitWidgets" --output "$bundle/Contents/Resources" \
    --compile-time-extraction --deployment-aware-processing 2>&1 | grep -iE 'error|warning' || true
[[ -s "$bundle/Contents/Resources/Metadata.appintents/extract.actionsdata" ]]
cp Resources/Widgets.plist "$bundle/Contents/Info.plist"
# macOS keeps showing the widgets of an update that has an old number.
for key in CFBundleVersion CFBundleShortVersionString; do
    plutil -replace "$key" -string "$(plutil -extract "$key" raw "$app/Contents/Info.plist")" "$bundle/Contents/Info.plist"
done
sign=(--force --sign "$identity" --entitlements Resources/Widgets.entitlements)
if [[ "$identity" == - ]]; then sign+=(--timestamp=none); else sign+=(--options runtime --timestamp); fi
codesign "${sign[@]}" "$bundle"
codesign --verify --strict --verbose=2 "$bundle"
