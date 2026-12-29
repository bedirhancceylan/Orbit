#!/bin/bash
# Build a local, one-time setup app. Never invoked by the consumer DMG.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
[[ $# == 0 || ( $# == 1 && "$1" == --prepare ) ]] || exit 64
[[ $EUID -ne 0 && -d .git && ! -L dist && ! -L .build ]]
mkdir -p .build dist
area="$(mktemp -d "$PWD/.build/developer-setup.XXXXXXXX")"
trap 'rm -rf -- "$area"' EXIT
app="$area/Orbit-Developer-Setup.app"
dest="$PWD/dist/Orbit-Developer-Setup.app"
bin="$app/Contents/MacOS"
res="$app/Contents/Resources"
mkdir -p "$bin" "$res/Tools/Scripts/"{QA,Packaging} "$area/home" "$area/tmp"
export CLANG_MODULE_CACHE_PATH="$area/Modules" SWIFT_MODULECACHE_PATH="$area/Modules"
/usr/bin/python3 -I - "$app" <<'PY'
from pathlib import Path
import sys,plistlib
with (Path(sys.argv[1])/'Contents/Info.plist').open('wb') as f:
    plistlib.dump(dict(CFBundleName='Orbit Developer Update',CFBundleExecutable='Agent',
        CFBundleIdentifier='local.kiyi.desktop.developer-update',CFBundleVersion='3',
        CFBundleShortVersionString='1.2',LSUIElement=True,CFBundlePackageType='APPL'), f)
PY
xcrun swiftc -parse-as-library -O Scripts/DeveloperUpdate/Agent.swift -o "$bin/Agent"
xcrun swiftc -O Scripts/Packaging/OrbitBusy.swift -o "$bin/OrbitBusy"
xcrun swiftc -O Scripts/Packaging/Update.swift -o "$bin/Update"
"$bin/OrbitBusy" --self-test
cp Scripts/DeveloperUpdate/runner.py "$res/"
cp Scripts/{build,sources}.sh "$res/Tools/Scripts/"
cp Scripts/QA/DistributionPrivacy.swift "$res/Tools/Scripts/QA/"
cp Scripts/Packaging/{Icon,ServiceOrigin}.swift "$res/Tools/Scripts/Packaging/"
cp Package.swift "$res/Tools/"
git rev-parse --verify HEAD > "$res/baseline.txt"
/usr/bin/python3 -IB "$res/runner.py" origin > "$res/remote.txt"
# The first local build may contain unpushed fixes. Never label it as HEAD.
# Do not include any developer workspace, Git metadata or support files.
mkdir -p "$area/source"
cp -R Sources Resources "$area/source/"
cp -R "$res/Tools/Scripts" "$area/source/"
if [[ -n "$(find "$area/source" -type l -print -quit)" ]]; then exit 1; fi
(
    cd "$area/source"
    export TMPDIR="$area/tmp" HOME="$area/home" CFFIXED_USER_HOME="$area/home"
    /usr/bin/python3 -IB "$res/runner.py" source-id > "$res/seed-source.txt"
    unset ORBIT_DEVELOPER_SHA ORBIT_SERVICE_URL
    if service="$(plutil -extract OrbitServiceURL raw /Applications/Orbit.app/Contents/Info.plist 2>/dev/null)"; then
        export ORBIT_SERVICE_URL="$service"
    fi
    bash Scripts/build.sh --developer
)
seed="$area/source/.build/Developer/Orbit.app"
ditto -c -k --norsrc --noextattr --keepParent "$seed" "$res/local.zip"
cp "$seed/Contents/Resources/Orbit.icns" "$res/Orbit.icns"
plutil -insert CFBundleIconFile -string Orbit.icns "$app/Contents/Info.plist"
for tool in "$bin/"*; do codesign --force --sign - --timestamp=none "$tool"; done
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
/usr/bin/python3 -I "$res/runner.py" verify
if [[ -e "$dest" || -L "$dest" ]]; then
    [[ ! -L "$dest" && "$(plutil -extract CFBundleIdentifier raw "$dest/Contents/Info.plist")" == local.kiyi.desktop.developer-update ]]
    mv "$dest" "$area/previous.app"
fi
mv "$app" "$dest" || { [[ ! -d "$area/previous.app" ]] || mv "$area/previous.app" "$dest"; exit 1; }
echo "$dest"
if [[ $# == 0 ]]; then /usr/bin/open -n "$dest" --args --setup; fi
