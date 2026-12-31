#!/bin/bash
# helper.sh [close]: runs the real updater of older versions and of this one in /Applications of a
# disposable GitHub Mac, against new versions that open well, slowly, once or never, and
# against a macOS that refuses the change. Uses a key of its own and no network.
set -uo pipefail
[[ ${GITHUB_ACTIONS:-} == true ]] || { echo 'Only for a disposable GitHub Mac.' >&2; exit 2; }
cd "$(dirname "$0")/../.."; here="$PWD"
target=/Applications/Orbit.app; [[ ! -e $target ]] || { echo 'Orbit is already installed here.' >&2; exit 2; }
work="$(mktemp -d)"; work="$(cd "$work" && pwd -P)"
xcrun swiftc -swift-version 5 .github/update/Stub.swift -o "$work/Stub" || exit 1
xcrun swiftc -swift-version 5 -parse-as-library Sources/Engine/OrbitRelease.swift Scripts/QA/PublicUpdate.swift -o "$work/check" && "$work/check" "$work" > /dev/null || exit 1
xcrun swiftc -swift-version 5 -parse-as-library Sources/Engine/OrbitRelease.swift Scripts/PublicUpdate/Prepare.swift -o "$work/prepare" || exit 1
pin="$(cat "$work/pin")"
make(){ # FOLDER SOURCE BUILD BEHAVIOUR
    local app="$1/Orbit.app"; mkdir -p "$app/Contents/MacOS"
    cp "$2/Resources/Info.plist" "$app/Contents/Info.plist"; cp "$work/Stub" "$app/Contents/MacOS/Orbit"
    plutil -replace CFBundleVersion -string "$3" "$app/Contents/Info.plist"; plutil -insert Behaviour -string "$4" "$app/Contents/Info.plist"
    (cd "$2" && bash Scripts/PublicUpdate/Embed.sh "$app" "$pin" - > /dev/null 2>&1) || { echo "cannot build the updater of $2"; exit 1; }
    codesign --force --sign - --timestamp=none "$app" 2>/dev/null
}
old=("this|$here")
for row in "115|aacdfe8" "125|7122cda"; do
    mkdir -p "$work/src-${row%|*}"; git archive "${row#*|}" | tar x -C "$work/src-${row%|*}" && old=("${row%|*}|$work/src-${row%|*}" "${old[@]}")
done
for row in "${old[@]}"; do make "$work/old-${row%%|*}" "${row#*|}" 1 good & done; wait
for how in good slow slow-after crash-once crash; do
    make "$work/new-$how" "$here" 2 "$how"; mkdir "$work/assets-$how"
    ditto -c -k --keepParent --norsrc --noextattr "$work/new-$how/Orbit.app" "$work/assets-$how/Orbit-macOS.zip"
    "$work/prepare" "$work/new-$how/Orbit.app" "$work/assets-$how" < "$work/test.key" > /dev/null || exit 1
done
failed=0
try(){ # OLD HOW EXPECTED
    local how="$2" folder="$HOME/Library/Caches/local.kiyi.desktop.Release.$(uuidgen)" start end build state
    [[ $how != refused ]] || how=good
    pkill -9 -x Orbit; sleep 1; chflags nouchg "$target" 2>/dev/null; rm -rf "$target" /Applications/.OrbitUpdate.* /tmp/orbit-*; rm -f "$HOME/Library/Logs/Orbit-Update.log"
    ditto "$work/old-$1/Orbit.app" "$target"; mkdir -m 700 "$folder"; cp "$work/assets-$how/"* "$folder/"
    [[ $2 != refused ]] || chflags uchg "$target"
    printf '%s' "$folder" > /tmp/orbit-go; open -g "$target"; start=$SECONDS; sleep 4
    while pgrep -x OrbitRelease > /dev/null && (( SECONDS - start < 75 )); do sleep 0.5; done
    end=$((SECONDS - start)); sleep 1
    build="$(plutil -extract CFBundleVersion raw "$target/Contents/Info.plist")"; pgrep -x Orbit > /dev/null && state=open || state=closed
    closed=$(grep -c '^1 closes' /tmp/orbit-stub.log)
    local got="$build $state closed$closed"
    # Versions that are already out cannot change any more. What they do is a finding.
    if [[ $1 != this ]]; then echo "FOUND from $1, new version $2: $got, $end s"
    elif [[ "$got" == "$3" ]]; then echo "PASS from $1, new version $2: $got, $end s"
    else echo "FAIL from $1, new version $2: $got instead of $3, $end s"; failed=1; fi
    if [[ $1 == this ]]; then sed 's/^/        /' "$HOME/Library/Logs/Orbit-Update.log"; else sed 's/^/        /' /tmp/orbit-updater.log; fi
    sed 's/^/        app: /' /tmp/orbit-stub.log
    [[ $(ls -d /Applications/.OrbitUpdate.* 2>/dev/null | wc -l) -eq 0 ]] || echo '        something is left over'
    chflags nouchg "$target" 2>/dev/null; rm -rf "$folder"
}
if [[ ${1:-} == close ]]; then
    # Does the updater notice that Orbit has closed? Up to 125 it asked AppKit alone.
    for n in 1 2; do try 115 good; try 125 good; done
    for n in 1 2 3 4 5; do try this good '2 open closed1'; done
    pkill -9 -x Orbit; rm -rf "$target"; exit $failed
fi
echo '== what the updaters of older versions do'
for how in good slow slow-after; do try 115 $how; done
for how in good slow crash-once refused; do try 125 $how; done
echo '== this version'
try this good '2 open closed1'
try this slow '2 open closed1'
try this slow-after '2 open closed1'
try this crash-once '2 open closed1'
try this crash '1 open closed1'
try this refused '1 open closed0'
pkill -9 -x Orbit; rm -rf "$target"
exit $failed
