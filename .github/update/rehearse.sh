#!/bin/bash
# rehearse.sh FROM_TAG fresh|remembered
# Installs an older release on a disposable GitHub Mac, chooses the update in
# the app like a person would, and records what appears on the screen.
set -uo pipefail
[[ ${GITHUB_ACTIONS:-} == true && -n ${ORBIT_REHEARSAL:-} ]] || { echo 'Only for a disposable GitHub Mac.' >&2; exit 2; }
[[ $# == 2 && $1 =~ ^orbit-mac-[0-9]+$ && $2 =~ ^(fresh|remembered)$ ]] || exit 2
cd "$(dirname "$0")"
out="$ORBIT_REHEARSAL"; mkdir -p "$out"
work="$(mktemp -d)"
app=/Applications/Orbit.app
[[ ! -e $app ]] || { echo 'Orbit is already installed here.' >&2; exit 2; }
xcrun swiftc -swift-version 5 ax.swift -o "$work/ax" || exit 1
ax(){ "$work/ax" "$@"; }
curl -fsSL -o "$work/old.zip" "https://github.com/bedirhancceylan/Orbit/releases/download/$1/Orbit-macOS.zip" || exit 1
ditto -x -k "$work/old.zip" "$work/old" && mv "$work/old/Orbit.app" "$app"
build(){ plutil -extract CFBundleVersion raw "$app/Contents/Info.plist" 2>/dev/null; }
sw_vers; echo "installed build $(build)"; codesign -dvv "$app" 2>&1 | grep -E 'Signature|TeamIdentifier|CDHash='
data="$HOME/Library/Application Support/KiyiDesktop"
# This Mac belongs to nobody, so it stays out of the count of active installations.
defaults write local.kiyi.desktop Orbit.Active.Declined -bool true
if [[ $2 == remembered ]]; then
    # The state after "Remember me": the item belongs to the old build only.
    chain="$HOME/Library/Keychains/rehearsal.keychain-db"
    security create-keychain -p rehearsal "$chain"; security unlock-keychain -p rehearsal "$chain"
    security set-keychain-settings "$chain"
    security list-keychains -d user -s "$chain"; security default-keychain -d user -s "$chain"
    nonce="$(openssl rand -base64 32)"
    security add-generic-password -s local.kiyi.desktop.OrbitSession -a orbit-local://account/session -w "$nonce" -T "$app" "$chain"
    hashes=""
    for arch in arm64 x86_64; do hashes="$hashes,cdhash:$(codesign -dvvv -a $arch "$app" 2>&1 | sed -n 's/^CDHash=//p')"; done
    security set-generic-password-partition-list -S "${hashes#,}" -s local.kiyi.desktop.OrbitSession -k rehearsal "$chain" > /dev/null
    mkdir -p -m 700 "$data"
    remembered="$(printf '%s' "$nonce" | openssl dgst -sha256 -binary | base64)"
    printf '{"first":"Ada","last":"Example","email":"ada@example.com","salt":"%s","verifier":"%s","remembered":"%s"}' \
        "$(openssl rand -base64 16)" "$(openssl rand -base64 32)" "$remembered" > "$data/account.json"
    chmod 600 "$data/account.json"
fi
shot(){ screencapture -x "$out/$1.png" 2>/dev/null; }
open "$app"; sleep 12; shot 01-open; ax Orbit dump > "$out/01-open.txt" 2>&1
if [[ $2 == fresh ]]; then
    ax Orbit press 'Start' || ax Orbit press 'Continue' || ax Orbit press 'local'
    sleep 6; shot 02-welcome; ax Orbit dump > "$out/02-welcome.txt" 2>&1
fi
open "$app"; sleep 8; shot 03-catalog; ax Orbit dump > "$out/03-catalog.txt" 2>&1; ax Orbit windows > "$out/03-windows.txt" 2>&1
start=$SECONDS; old=$(pgrep -x Orbit)
ax Orbit press 'Update available' || ax Orbit press 'Yeni sürüm' || echo 'No update button'
for i in $(seq 10 45); do
    sleep 2
    # A person sees windows of these processes.
    line="$((SECONDS-start)) s, build $(build), Orbit $(pgrep -x Orbit | tr '\n' ' '), helper $(pgrep -x OrbitRelease | tr '\n' ' '), agent $(pgrep -x SecurityAgent | tr '\n' ' '), leftovers $(ls -d /Applications/.OrbitUpdate.* 2>/dev/null | wc -l | tr -d ' ')"
    echo "$line" | tee -a "$out/timeline.txt"
    (( i % 3 == 1 )) && shot "$i-update"
done
ax Orbit windows > "$out/90-windows.txt" 2>&1; ax SecurityAgent dump > "$out/90-agent.txt" 2>&1; ax Orbit dump > "$out/91-orbit.txt" 2>&1; shot 91-end
log show --last 4m --style compact --predicate '(process == "tccd" OR process == "syspolicyd" OR process == "SecurityAgent" OR process == "securityd" OR process == "OrbitRelease" OR process == "sandboxd" OR process == "kernel") AND (eventMessage CONTAINS[c] "orbit" OR eventMessage CONTAINS[c] "kiyi")' 2>/dev/null | tail -400 > "$out/system.log"
ls -la /Applications | grep -i orbit; ls "$HOME/Library/Caches" | grep -i kiyi
echo "RESULT from $1, now build $(build), Orbit $(pgrep -x Orbit | tr '\n' ' ') (was $old), leftovers $(ls -d /Applications/.OrbitUpdate.* 2>/dev/null | wc -l | tr -d ' ')" | tee "$out/result.txt"
