#!/bin/bash
# Caller supplies an already-signed bundle. Only this temporary volume is mounted.
set -euo pipefail
umask 022
if [[ $# != 3 || ( $1 != package && $1 != verify ) ]]; then
    echo "Usage: Scripts/dmg.sh package|verify /path/Orbit.app /path/Orbit.dmg" >&2
    exit 2
fi
app="$2"
image="$3"
scripts="$(cd "$(dirname "$0")" && pwd -P)"
mkdir -p "$scripts/../.build"
temp="$(mktemp -d "$scripts/../.build/OrbitDMG.XXXXXXXX")"
work="$(cd "$temp" && pwd -P)"
volume="$work/volume"
mkdir "$volume"
mounted=0
detach() {
    for delay in 0 1 2 3; do
        sleep "$delay"
        if hdiutil detach -quiet "$volume"; then mounted=0; return 0; fi
    done
    echo "Orbit geçici diski çıkarılamadı. $volume" >&2
    return 1
}
cleanup() {
    if [[ $mounted -eq 1 ]]; then detach || return 1; fi
    # An unexpected mounted directory must never be recursively removed.
    if [[ -d "$volume" ]]; then rmdir "$volume" || return 1; fi
    rm -rf -- "$work"
}
trap cleanup EXIT
xcrun clang -fobjc-arc -Wno-deprecated-declarations "$scripts/Packaging/DMGLayout.m" \
    -framework CoreServices -framework Foundation -o "$work/layout"
codesign --verify --deep --strict "$app"
if [[ $1 == package ]]; then
    test ! -e "$image"
    xcrun swiftc "$scripts/Packaging/DMGBackground.swift" -o "$work/background"
    "$work/background" "$work"
    # HFS+ keeps the background's CNID stable across read-only conversions.
    size=$(( $(du -sk "$app" | awk '{ print $1 }') / 1024 + 48 ))
    hdiutil create -quiet -fs HFS+ -volname Orbit -size "${size}m" "$work/writable.dmg"
    hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$volume" "$work/writable.dmg"
    mounted=1
    mkdir "$volume/.background"
    tiffutil -cathidpicheck "$work/background-1.tiff" "$work/background-2.tiff" \
        -out "$volume/.background/Orbit.tiff"
    ditto --norsrc --noextattr "$app" "$volume/Orbit.app"
    ln -s /Applications "$volume/Applications"
    cp -X "$app/Contents/Resources/Orbit.icns" "$volume/.VolumeIcon.icns"
    xcrun SetFile -a C "$volume"
    "$work/layout" write "$volume"
    detach
    hdiutil convert -quiet "$work/writable.dmg" -format UDZO -o "$image"
fi
hdiutil verify -quiet "$image"
mkdir -p "$volume"
hdiutil attach -quiet -nobrowse -readonly -noautoopen -mountpoint "$volume" "$image"
mounted=1
codesign --verify --deep --strict --verbose=2 "$volume/Orbit.app"
diff -rq "$app" "$volume/Orbit.app"
test "$(readlink "$volume/Applications")" = /Applications
test -s "$volume/Orbit.app/Contents/Resources/Beni Oku.txt"
test -s "$volume/.VolumeIcon.icns"
test -s "$volume/.background/Orbit.tiff"
"$work/layout" verify "$volume"
detach
echo "DMG içindeki uygulamanın imzası, Finder yerleşimi, arka planı ve Uygulamalar bağlantısı doğrulandı."
