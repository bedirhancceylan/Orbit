#!/bin/bash
# Standard staging bundles only. Run before signing the host.
set -euo pipefail
umask 022
[[ $# == 3 ]] || { echo 'Embed.sh <staged Orbit.app> <public key or empty> <identity or ->' >&2; exit 2; }
app="$1"
pin="$2"
identity="$3"
[[ "$app" == /* ]] || app="$PWD/$app"
cd "$(dirname "$0")/../.."
info="$app/Contents/Info.plist"
helpers="$app/Contents/Helpers"
[[ -d "$app" && ! -L "$app" && ! -L "$app/Contents" && -f "$info" && ! -L "$info" ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$info")" == local.kiyi.desktop ]]
[[ ! -e "$helpers" && ! -L "$helpers" ]]
for key in OrbitDeveloperHandoff OrbitDeveloperCommit OrbitUpdatePublicKey; do
    if plutil -extract "$key" raw "$info" > /dev/null 2>&1; then exit 2; fi
done
[[ -n "$pin" ]] || exit 0
work="$(mktemp -d -t OrbitEmbed)"
trap 'rm -rf -- "$work"' EXIT
cp Scripts/Packaging/Update.swift "$work/main.swift"
cat > "$work/key.swift" <<'SWIFT'
import Foundation
@main enum ValidateKey {
    static func main() { if (try? OrbitRelease.key(CommandLine.arguments[1])) == nil { exit(1) } }
}
SWIFT
xcrun swiftc -swift-version 5 -parse-as-library Sources/Engine/OrbitRelease.swift "$work/key.swift" -o "$work/check"
"$work/check" "$pin" || { echo 'Invalid Orbit update public key.' >&2; exit 2; }
sdk="$(xcrun --sdk macosx --show-sdk-path)"
for arch in arm64 x86_64; do
    flags=(-O -swift-version 5 -target "$arch-apple-macosx15.0" -sdk "$sdk")
    xcrun swiftc "${flags[@]}" Scripts/Packaging/OrbitBusy.swift -o "$work/OrbitBusy.$arch"
    xcrun swiftc "${flags[@]}" -D ORBIT_RELEASE_UPDATE "$work/main.swift" Sources/Engine/OrbitRelease.swift \
        Sources/Engine/SessionRelay.swift \
        Scripts/PublicUpdate/Install.swift -o "$work/OrbitRelease.$arch"
done
mkdir "$work/Helpers"
sign=(--sign "$identity")
if [[ "$identity" == - ]]; then sign+=(--timestamp=none); else sign+=(--options runtime); fi
for tool in OrbitRelease OrbitBusy; do
    path="$work/Helpers/$tool"
    xcrun lipo -create "$work/$tool.arm64" "$work/$tool.x86_64" -output "$path"
    codesign "${sign[@]}" "$path"
    codesign --verify --strict --all-architectures "$path"
done
"$work/Helpers/OrbitBusy" --self-test
mv "$work/Helpers" "$helpers"
plutil -insert OrbitUpdatePublicKey -string "$pin" "$info"
