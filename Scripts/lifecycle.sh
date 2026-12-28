#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
case "$#" in
    0) source_app="$PWD/dist/Orbit.app" ;;
    1) [[ "$1" == --stage ]] || { echo "Scripts/lifecycle.sh [--stage]" >&2; exit 2; }
       source_app="$PWD/.build/Staged/Orbit.app" ;;
    *) echo "Scripts/lifecycle.sh [--stage]" >&2; exit 2 ;;
esac
[[ -x "$source_app/Contents/MacOS/Orbit" && ! -L "$source_app" ]]
[[ -x /usr/bin/sandbox-exec ]] || { echo "Ağ izolasyonu için sandbox-exec gerekli." >&2; exit 1; }
mkdir -p .build
[[ ! -L .build ]]
area="$(mktemp -d "$PWD/.build/Lifecycle.XXXXXXXX")"
trap 'if [[ "$area" == "$PWD/.build/Lifecycle."* ]]; then /bin/rm -r -- "$area"; fi' EXIT
mkdir -p "$area/home" "$area/temp" "$area/Modules" "$area/dist"
export HOME="$area/home" CFFIXED_USER_HOME="$area/home" TMPDIR="$area/temp"
export CLANG_MODULE_CACHE_PATH="$area/Modules" SWIFT_MODULECACHE_PATH="$area/Modules"
app="$area/dist/Orbit.app"
identifier="local.orbit.lifecycle.qa$(/usr/bin/uuidgen | /usr/bin/tr '[:upper:]' '[:lower:]')"
# No changes to dist, .build/Staged, Applications, or their signatures.
codesign --verify --deep --strict "$source_app"
ditto --norsrc --noextattr "$source_app" "$app"
cmp "$app/Contents/MacOS/Orbit" "$source_app/Contents/MacOS/Orbit"
info="$app/Contents/Info.plist"
[[ "$(plutil -extract CFBundleIdentifier raw "$info")" == local.kiyi.desktop ]]
plutil -replace CFBundleIdentifier -string "$identifier" "$info"
if plutil -extract OrbitServiceURL raw "$info" >/dev/null 2>&1; then
    plutil -remove OrbitServiceURL "$info"
fi
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
xcrun swift -module-cache-path "$area/Modules" Scripts/QA/Lifecycle.swift "$identifier"
