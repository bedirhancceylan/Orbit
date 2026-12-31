#!/bin/bash
# No network, installations, GUI launches, user profiles, launch agents or publishing.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
work="$(mktemp -d -t OrbitReleaseQA)"
work="$(cd "$work" && pwd -P)"
trap 'rm -rf -- "$work"' EXIT
export HOME="$work/home" CFFIXED_USER_HOME="$work/home" TMPDIR="$work/tmp"
mkdir "$HOME" "$TMPDIR"
common=(-swift-version 5 -module-cache-path "$work/modules")
cp Scripts/Packaging/Update.swift "$work/main.swift"
xcrun swiftc "${common[@]}" -parse-as-library Sources/Engine/OrbitRelease.swift Scripts/QA/PublicUpdate.swift -o "$work/check"
"$work/check" "$work"
xcrun swiftc "${common[@]}" -D ORBIT_RELEASE_UPDATE -D ORBIT_UPDATE_TESTS \
    Sources/Engine/OrbitRelease.swift Sources/Engine/SessionRelay.swift Scripts/PublicUpdate/Install.swift "$work/main.swift" -o "$work/install"
app="$work/Orbit.app"
mkdir -p "$app/Contents/MacOS"
cp Resources/Info.plist "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string 15 "$app/Contents/Info.plist"
Scripts/PublicUpdate/Embed.sh "$app" "" -
[[ ! -e "$app/Contents/Helpers" ]]
if Scripts/PublicUpdate/Embed.sh "$app" "invalid" - 2>/dev/null; then exit 1; fi
pin="$(cat "$work/pin")"
Scripts/PublicUpdate/Embed.sh "$app" "$pin" -
echo 'int main(void) { return 0; }' > "$work/stub.c"
xcrun clang -arch arm64 -arch x86_64 -mmacosx-version-min=15.0 "$work/stub.c" -o "$app/Contents/MacOS/Orbit"
codesign --force --sign - --timestamp=none "$app"
mkdir "$work/old"
ditto "$app" "$work/old/Orbit.app"
plutil -replace CFBundleVersion -string 16 "$app/Contents/Info.plist"
# The new version brings widgets for the gallery of macOS. The old one has none.
widgets="$app/Contents/PlugIns/OrbitWidgets.appex"
mkdir -p "$widgets/Contents/MacOS" "$widgets/Contents/Resources/Metadata.appintents"
cp Resources/Widgets.plist "$widgets/Contents/Info.plist"
cp "$app/Contents/MacOS/Orbit" "$widgets/Contents/MacOS/OrbitWidgets"
for file in extract.actionsdata version.json; do echo '{}' > "$widgets/Contents/Resources/Metadata.appintents/$file"; done
codesign --force --sign - --timestamp=none --entitlements Resources/Widgets.entitlements "$widgets"
codesign --force --sign - --timestamp=none "$app"
if Scripts/PublicUpdate/Prepare.sh "$app" "$work/missing" </dev/null 2>/dev/null; then exit 1; fi
[[ ! -e "$work/missing" ]]
Scripts/PublicUpdate/Prepare.sh "$app" "$work/assets" <"$work/test.key" >"$work/tag"
[[ "$(cat "$work/tag")" == orbit-mac-16 ]]
rm "$work/test.key"
echo 'PASS no-key behavior, universal ad-hoc host and helpers, offline release preparation'
for test in running paused rollback refused stuck corrupt current developer locked upgrade session unexpected; do
    path="$work/$test"
    mkdir -m 700 "$path" "$path/fixture"
    cp "$work/assets/"* "$path/"
    ditto "$work/old/Orbit.app" "$path/fixture/Orbit.app"
    (
        cd "$path"
        expected=15
        rc=0
        phase=ready
        case "$test" in
            running|paused) phase="$test"; expected=16 ;;
            locked) rc=75 ;;
            rollback) export ORBIT_TEST_SWAP=fail; rc=1 ;;
            refused) export ORBIT_TEST_SWAP=refuse; rc=77 ;;
            # Both versions stay complete, the new one in place and the old one beside it.
            stuck) export ORBIT_TEST_SWAP=stuck; expected=16; rc=1 ;;
            corrupt) printf x >>Orbit-macOS.zip; rc=1 ;;
            current) plutil -replace CFBundleVersion -string 16 fixture/Orbit.app/Contents/Info.plist; expected=16; rc=1 ;;
            developer) plutil -insert OrbitDeveloperHandoff -string 1 fixture/Orbit.app/Contents/Info.plist; rc=1 ;;
            upgrade|session) expected=16 ;;
            unexpected) rc=1 ;;
        esac
        if [[ "$test" == current || "$test" == developer ]]; then
            codesign --force --sign - --timestamp=none fixture/Orbit.app
        fi
        cat >layout.json <<JSON
{"version":1,"items":[{"id":"80FF07CA-75E9-4D68-83AC-44498BA60FF6","kind":"timer","origin":[0,0],"compact":false,"locked":false,"floating":false,"finish":"Cam","accent":"Bal","scale":1,"label":"","options":{},"timer":{"minutes":5,"activeMinutes":5,"tone":"Glass","length":"Bir kez","phase":{"$phase":{}}}}],"preferences":{"style":"Cam","scale":1,"hidden":true}}
JSON
        cp layout.json original.json
        before="$(stat -f %i fixture/Orbit.app)"
        result=0
        if [[ "$test" == locked ]]; then
            python3 -IB - "$work/install" >log 2>&1 <<'PYTHON' || result=$?
import fcntl, os, subprocess, sys
fd = os.open('fixture/Orbit.app', os.O_RDONLY | os.O_DIRECTORY)
fcntl.flock(fd, fcntl.LOCK_EX)
sys.exit(subprocess.call([sys.argv[1], '--github']))
PYTHON
        elif [[ "$test" == session ]]; then
            printf 'example-session' | "$work/install" --github --session >log 2>&1 || result=$?
            ! grep -rq 'example-session' . || { echo 'FAIL session on disk'; exit 1; }
        elif [[ "$test" == unexpected ]]; then
            "$work/install" --github --other >log 2>&1 || result=$?
        else
            "$work/install" --github >log 2>&1 || result=$?
        fi
        [[ "$result" == "$rc" ]] || { cat log; echo "FAIL $test ($result)"; exit 1; }
        [[ "$(plutil -extract CFBundleVersion raw fixture/Orbit.app/Contents/Info.plist)" == "$expected" ]]
        [[ "$expected" == 16 && "$test" != current || "$(stat -f %i fixture/Orbit.app)" == "$before" ]]
        if [[ "$test" == rollback ]]; then grep -q 'Önceki Orbit kurulumu doğrulandı' log; fi
        # The steps of the last attempt stay behind and name the reason, without anything about the person.
        word=
        case "$test" in
            refused) word='reason refused' ;;
            stuck) word='reason changed'; [[ -d "$(ls -d fixture/.OrbitUpdate.*/Orbit.app)" ]] || { echo "FAIL $test, no old version"; exit 1; } ;;
            rollback) word='reason start' ;;
            upgrade) word='replacing is allowed' ;;
        esac
        if [[ -n "$word" ]]; then grep -q "$word" update.log || { cat update.log; echo "FAIL $test, no reason"; exit 1; }; fi
        if [[ -f update.log ]] && grep -qE "$work|/Users/" update.log; then cat update.log; echo "FAIL $test, a path in the log"; exit 1; fi
        cmp original.json layout.json
        codesign --verify --deep --strict fixture/Orbit.app
        echo "PASS $test"
    )
done
