#!/bin/bash
# rehearse.sh FROM_TAG fresh|remembered|working|later|cut
# Installs an older release on a disposable GitHub Mac, chooses the update in
# the app like a person would, and records what appears on the screen.
#   fresh       a first start with the welcome window
#   remembered  an account that stays signed in
#   working     cards, a running and a paused counter, notes and study history
#   later       the notice is postponed first
#   cut         the connection breaks in the middle of the download
set -uo pipefail
[[ ${GITHUB_ACTIONS:-} == true && -n ${ORBIT_REHEARSAL:-} ]] || { echo 'Only for a disposable GitHub Mac.' >&2; exit 2; }
[[ $# == 2 && $1 =~ ^orbit-mac-[0-9]+$ && $2 =~ ^(fresh|remembered|working|later|cut)$ ]] || exit 2
cd "$(dirname "$0")"
state="$2" out="$ORBIT_REHEARSAL" quiet=; mkdir -p "$out"
work="$(mktemp -d)"
app=/Applications/Orbit.app
[[ ! -e $app ]] || { echo 'Orbit is already installed here.' >&2; exit 2; }
xcrun swiftc -swift-version 5 ax.swift -o "$work/ax" || exit 1
ax(){ "$work/ax" "$@"; }
curl -fsSL -o "$work/old.zip" "https://github.com/bedirhancceylan/Orbit/releases/download/$1/Orbit-macOS.zip" || exit 1
ditto -x -k "$work/old.zip" "$work/old" && mv "$work/old/Orbit.app" "$app"
build(){ plutil -extract CFBundleVersion raw "$app/Contents/Info.plist" 2>/dev/null; }
first="$(build)"
newest="$(curl -fsSL https://github.com/bedirhancceylan/Orbit/releases/latest/download/Orbit-macOS.json |
    python3 -Ic 'import base64, json, sys; print(json.loads(base64.b64decode(json.load(sys.stdin)["payload"]))["build"])')"
sw_vers; echo "installed build $first, newest release ${newest:-unknown}"; codesign -dvv "$app" 2>&1 | grep -E 'Signature|TeamIdentifier|CDHash='
data="$HOME/Library/Application Support/KiyiDesktop"
# This Mac belongs to nobody, so it stays out of the count of active installations.
defaults write local.kiyi.desktop Orbit.Active.Declined -bool true
if [[ $state == remembered ]]; then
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
elif [[ $state != fresh ]]; then
    # The card about a new version waits while a counter runs, so "later" needs a quiet desk.
    [[ $state != later ]] || quiet=quiet
    mkdir -p -m 700 "$data"; python3 -I profile.py seed "$data/layout.json" $quiet; chmod 600 "$data/layout.json"
fi
shot(){ screencapture -x "$out/$1.png" 2>/dev/null; }
see(){ shot "$1"; ax Orbit dump > "$out/$1.txt" 2>&1; }
press(){ local word; for word in "$@"; do ax Orbit press "$word" && return 0; done; echo "no button: $*"; return 1; }
says(){ grep -qE "$1" "$out/$2.txt" && echo "PASS $3" || { echo "FAIL $3"; failed=1; }; }
hides(){ grep -qE "$1" "$out/$2.txt" && { echo "FAIL $3"; failed=1; } || echo "PASS $3"; }
ends(){ [[ "$1" == "$2" ]] && echo "PASS $3" || { echo "FAIL $3 ($1 instead of $2)"; failed=1; }; }
failed=0
# The newest line of the published news, in both languages.
news="$(curl -fsSL https://api.github.com/repos/bedirhancceylan/Orbit/releases/latest | python3 -Ic 'import json, re, sys
rows = [x[2:].strip() for x in json.load(sys.stdin)["body"].splitlines() if x.startswith("- ")]
print("|".join(re.escape(rows[i]) for i in (0, len(rows) // 2)) if rows else "no news")' || echo 'no news')"
echo "newest news: $news"
watch(){ # SECONDS: stops soon after the new build has started
    local start=$SECONDS line seen=0 n=0
    while (( SECONDS - start < $1 )); do
        line="$((SECONDS-start)) s, build $(build), Orbit $(pgrep -x Orbit | tr '\n' ' '), helper $(pgrep -x OrbitRelease | tr '\n' ' '), agent $(pgrep -x SecurityAgent | tr '\n' ' '), leftovers $(ls -d /Applications/.OrbitUpdate.* 2>/dev/null | wc -l | tr -d ' ')"
        echo "$line" >> "$out/timeline.txt"
        pgrep -x SecurityAgent > /dev/null && agent=1
        (( n++ % 3 )) || shot "update-$(printf %03d $((SECONDS-start)))"
        [[ "$(build)" != "$first" ]] && pgrep -x Orbit > /dev/null && ! pgrep -x OrbitRelease > /dev/null && (( seen++ > 1 )) && break
        sleep 1
    done
}
agent=0
open "$app"; sleep 12; see 01-open
if [[ $state == fresh ]]; then
    press Start Continue local; sleep 6; see 02-welcome
fi
open "$app"; sleep 7; see 03-catalog; ax Orbit windows > "$out/03-windows.txt" 2>&1
if [[ -f "$data/layout.json" ]]; then cp "$data/layout.json" "$out/before.json"; fi
hides 'read-only|Salt okunur' 03-catalog 'the invented desk is accepted'
offer='Update available|Yeni sürüm mevcut'
says "$offer" 03-catalog 'the newer version is offered'

if [[ $state == later ]]; then
    says 'Update Now|Şimdi Güncelle' 03-catalog 'the card in the corner offers the update'
    press Later 'Daha sonra' || failed=1
    sleep 2; see 04-later
    hides 'Update Now|Şimdi Güncelle' 04-later 'the notice is gone after Later'
    osascript -e 'tell application "Orbit" to quit' || pkill -x Orbit; sleep 4
    open "$app"; sleep 14; see 05-again
    hides 'Update Now|Şimdi Güncelle' 05-again 'the notice stays away after a new start'
    open "$app"; sleep 5; see 06-catalog
    says "$offer" 06-catalog 'the catalog still offers it'
fi
if [[ $state == cut ]]; then
    # Only the hosts of the release files slow down, then vanish.
    addresses="$(for host in release-assets.githubusercontent.com objects.githubusercontent.com; do dig +short $host; done | grep -E '^[0-9.]+$' | sort -u | paste -sd, -)"
    sudo dnctl pipe 1 config bw 2500Kbit/s
    echo "dummynet in quick proto tcp from { $addresses } to any pipe 1" | sudo pfctl -q -f - ; sudo pfctl -q -e
fi
press 'Update Now' 'Şimdi Güncelle' 'Update available' 'Yeni sürüm' || failed=1
if [[ $state == cut ]]; then
    sleep 14; see 10-slow; says 'Downloading|İndiriliyor' 10-slow 'the download shows its progress'
    printf 'block drop quick from any to { %s }\nblock drop quick from { %s } to any\n' "$addresses" "$addresses" | sudo pfctl -q -f - ; echo "cut at $(date +%T)"
    for n in 1 2 3 4 5 6 7 8 9 10; do sleep 5; see 11-cut; grep -qE 'could not be completed|tamamlanamadı|not installed|kurulamadı' "$out/11-cut.txt" && break; done
    says 'not installed|kurulamadı|could not be completed|tamamlanamadı' 11-cut 'the broken download is explained'
    ends "$(build)" "$first" 'the installed Orbit is untouched'
    codesign --verify --deep --strict "$app" && echo 'PASS its signature is intact' || failed=1
    pgrep -x Orbit > /dev/null && echo 'PASS Orbit goes on' || failed=1
    python3 -I profile.py compare "$out/before.json" "$data/layout.json" $quiet || failed=1
    sudo pfctl -q -d; sudo dnctl -q flush
    press 'Try Again' 'Yeniden dene' 'Update available' 'Yeni sürüm' || failed=1
    sleep 3; press 'Update Now' 'Şimdi Güncelle'
fi
watch 90
# The card about the update leaves by itself after fourteen seconds.
for n in 1 2 3 4 5 6 7 8; do see 89-card; grep -qE 'Orbit is updated|Orbit güncellendi' "$out/89-card.txt" && break; sleep 1; done
says 'Orbit is updated|Orbit güncellendi' 89-card 'the card says that Orbit is updated'
press "What’s New" Yenilikler || failed=1
sleep 2; see 91-news
grep -oE 'AXStaticText \| .*' "$out/91-news.txt" | tail -12
says "$news" 91-news 'the card names what is new'
sleep 6; see 90-after; ax Orbit windows > "$out/90-windows.txt" 2>&1; ax SecurityAgent dump > "$out/90-agent.txt" 2>&1
ends "$(build)" "$newest" 'the newest release is installed'
ends "$agent" 0 'no password window'
ends "$(ls -d /Applications/.OrbitUpdate.* 2>/dev/null | wc -l | tr -d ' ')" 0 'nothing is left over'
codesign --verify --deep --strict "$app" && echo 'PASS the new signature' || failed=1
hides 'Update Now|Şimdi Güncelle' 90-after 'the same version is not offered again'
# An account without cards has nothing to compare.
if [[ -f "$out/before.json" && $state != remembered ]]; then sleep 2; cp "$data/layout.json" "$out/after.json"; python3 -I profile.py compare "$out/before.json" "$out/after.json" $quiet || failed=1; fi
osascript -e 'tell application "Orbit" to quit' || pkill -x Orbit; sleep 4
open "$app"; sleep 14; open "$app"; sleep 5; see 92-restart
hides "$offer" 92-restart 'nor after a new start'
pluginkit -m -v -p com.apple.widgetkit-extension | grep -i kiyi || echo 'no widgets are known'
log show --last 6m --style compact --predicate '(process == "tccd" OR process == "syspolicyd" OR process == "SecurityAgent" OR process == "securityd" OR process == "OrbitRelease" OR process == "sandboxd" OR process == "kernel") AND (eventMessage CONTAINS[c] "orbit" OR eventMessage CONTAINS[c] "kiyi")' 2>/dev/null | tail -400 > "$out/system.log"
echo "== what every second looked like"; cat "$out/timeline.txt"
echo "== crash reports"; ls -la "$HOME/Library/Logs/DiagnosticReports" /Library/Logs/DiagnosticReports 2>/dev/null | grep -i orbit; for f in "$HOME"/Library/Logs/DiagnosticReports/Orbit*; do [[ -f $f ]] && head -c 6000 "$f"; done
echo "== helper and launch"; log show --last 8m --style compact --predicate '(eventMessage CONTAINS[c] "orbit" OR eventMessage CONTAINS[c] "kiyi") AND (process == "OrbitRelease" OR process == "OrbitBusy" OR process == "open" OR process == "launchservicesd" OR process == "CoreServicesUIAgent" OR process == "loginwindow" OR process == "securityd" OR process == "tccd")' 2>/dev/null | cut -c1-260 | tail -80
echo "RESULT from $1 ($state), now build $(build), failed $failed" | tee "$out/result.txt"
exit $failed
