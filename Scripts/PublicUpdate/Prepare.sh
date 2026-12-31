#!/bin/bash
# Feed exactly 32 raw Ed25519 private bytes on stdin. No publishing or identity changes.
set -euo pipefail
umask 077
[[ $# == 2 ]] || { echo 'Prepare.sh <Orbit.app> <new output folder>' >&2; exit 2; }
app="$1"
out="$2"
[[ "$app" == /* ]] || app="$PWD/$app"
[[ "$out" == /* ]] || out="$PWD/$out"
cd "$(dirname "$0")/../.."
[[ "${app##*/}" == Orbit.app && -d "$app" && ! -L "$app" && ! -e "$out" && ! -L "$out" ]]
codesign --verify --deep --strict --all-architectures "$app"
for binary in MacOS/Orbit Helpers/OrbitRelease Helpers/OrbitBusy PlugIns/OrbitWidgets.appex/Contents/MacOS/OrbitWidgets; do
    file="$app/Contents/$binary"
    [[ -x "$file" && ! -L "$file" ]]
    for arch in arm64 x86_64; do xcrun lipo "$file" -verify_arch "$arch"; done
done
work="$(mktemp -d -t OrbitPrepare)"
trap 'rm -rf -- "$work"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library Sources/Engine/OrbitRelease.swift Scripts/PublicUpdate/Prepare.swift -o "$work/prepare"
mkdir "$work/assets"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$work/assets/Orbit-macOS.zip"
"$work/prepare" "$app" "$work/assets"
mkdir "$out"
mv "$work/assets/Orbit-macOS.json" "$work/assets/Orbit-macOS.zip" "$out/"
