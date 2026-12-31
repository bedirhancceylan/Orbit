#!/bin/bash
# Shows Orbit's widgets in the real gallery of a disposable GitHub Mac: are they
# offered, are they drawn on the desktop, do their buttons reach the app, does an
# update arrive and does a downloaded app behave the same. See Docs/Widgets.md.
set -uo pipefail
[[ ${GITHUB_ACTIONS:-} == true && -n ${ORBIT_PROBE:-} ]] || { echo 'Only for a disposable GitHub Mac.' >&2; exit 2; }
cd "$(dirname "$0")/../.."
out="$ORBIT_PROBE"; mkdir -p "$out"; work="$(mktemp -d)"; here=.github/widgets
sw_vers; uname -m; csrutil status
sdk="$(xcrun --sdk macosx --show-sdk-path)"; arch="$(uname -m)"
for tool in Look Hand; do xcrun swiftc -swift-version 5 "$here/$tool.swift" -o "$work/$tool" || exit 1; done
look(){ "$work/Look" "$@"; }; hand(){ "$work/Hand" "$@"; }; shot(){ screencapture -x "$out/$1.png" 2>/dev/null; }
step(){ printf '\n== %s\n' "$*"; }
id=local.kiyi.desktop register=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
diary="$HOME/orbit-orders.txt" installed=/Applications/Orbit.app sheet=
build(){ # NUMBER
    local app="$work/$1/Orbit.app"
    mkdir -p "$app/Contents/MacOS"
    cp Resources/Info.plist "$app/Contents/Info.plist"; plutil -replace CFBundleVersion -string "$1" "$app/Contents/Info.plist"
    cp "$here/Host.swift" "$work/main.swift"
    xcrun swiftc -swift-version 5 -sdk "$sdk" -target "$arch-apple-macosx15.0" "$work/main.swift" Sources/Desk/Desktop/{OrbitFormat,WidgetBridge,SystemPlaces}.swift \
        Sources/Desk/UI/ColorValue.swift Sources/Desk/System/BatteryCharge.swift Sources/Desk/SystemWidgets/Widget{Feed,Orders,Sample}.swift Sources/Desk/SystemWidgets/WidgetInk.swift -o "$app/Contents/MacOS/Orbit" || return 1
    bash Scripts/widgets.sh "$app" - "$arch" || return 1
    codesign --force --sign - --timestamp=none "$app" && codesign --verify --deep --strict "$app"
}
install(){ # NUMBER [ARGUMENT]
    pkill -x Orbit; sleep 1; rm -rf "$installed"; ditto "$work/$1/Orbit.app" "$installed"
    "$register" -u "$work/$1/Orbit.app" 2>/dev/null; "$register" -f -R -trusted "$installed"
    open "$installed" --args "${2:---turkish}"
}
gallery(){ # NAME: the fourth line of the menu of the desktop, from the first empty place
    local point x y
    osascript -e 'tell application "Finder" to activate' -e 'tell application "Finder" to close every window'; sleep 1
    for point in "900 430" "740 430" "560 640" "900 640" "420 700"; do
        read -r x y <<< "$point"
        hand right $x $y; sleep 1.5; shot "$1-menu"; hand click $((x+79)) $((y+93))
        for _ in 1 2 3 4 5; do sleep 1; sheet="$(look NotificationCenter find widget-add-sheet-done)" && { echo "the gallery is open, from $point"; return 0; }; done
        hand key 53; sleep 0.5
    done
    echo 'the gallery did not open'; return 1
}
search(){ local place; place="$(look NotificationCenter find AXSearchField)" && hand click $place; sleep 1; hand type Orbit; sleep 4; }
add(){ # KIND FAMILY: scrolls until the picture is in sight, then clicks it. Measured from the Done button, a small screen has a small gallery.
    local name="$id.widgets:$1:$2" place y n x=$(( ${sheet% *} - 340 )) end="${sheet#* }"
    for n in 1 2 3 4 5 6 7 8 9; do
        place="$(look NotificationCenter find "$name")" || { look NotificationCenter show "$name" || hand wheel $x $((end-240)) -6; sleep 1; continue; }
        y="${place#* }"
        if (( y < end-445 )); then hand wheel $x $((end-240)) 5; elif (( y > end-80 )); then hand wheel $x $((end-240)) -5
        else hand click $place; sleep 1; echo "added $1 $2 at $place"; return; fi
        sleep 0.5
    done
    echo "not in sight: $1 $2 at ${place:-nowhere}"
}
close(){ look NotificationCenter press widget-add-sheet-done || hand key 53; sleep 4; }
press(){ local place; place="$(look NotificationCenter button "$1")" && hand click $place || echo "no button $1"; sleep 3; }

step build; build 1 || exit 1; build 2 || exit 1
find "$work/1/Orbit.app/Contents/PlugIns" -type f | sed "s|$work/1/||"; strings -a "$work/1/Orbit.app/Contents/PlugIns/OrbitWidgets.appex/Contents/Resources/Metadata.appintents/extract.actionsdata" | grep -c "$HOME" || true
step 'notification center'
launchctl load -w /System/Library/LaunchAgents/com.apple.notificationcenterui.plist 2>&1; sleep 5; pgrep -lx NotificationCenter
step install; install 1; sleep 6; killall chronod; sleep 4; pluginkit -m -v -p com.apple.widgetkit-extension | grep -i kiyi || echo 'not listed'
ls -la "$HOME/Library/Application Support/KiyiDesktop/Widgets"
step gallery; gallery 01 && search; shot 02-search
look NotificationCenter dump > "$out/02-search.txt" 2>&1; grep -o "$id.widgets:[a-z]*:[A-Za-z]*" "$out/02-search.txt" | sort -u
look NotificationCenter show "$id.widgets:day:systemSmall"; sleep 1; shot 03-search-end
step add; items=('nova systemMedium' 'tasks systemMedium' 'countdown systemSmall' 'study systemSmall')
(( ${sheet#* } < 900 )) || items+=('study systemMedium' 'limits systemMedium' 'day systemSmall' 'nova systemSmall' 'limits systemSmall' 'study systemLarge' 'day systemLarge')
for item in "${items[@]}"; do add $item; done
shot 04-added; close; shot 05-desktop; look NotificationCenter dump > "$out/05-desktop.txt" 2>&1
step 'buttons'; press 'CS 310'; shot 06-started; press Duraklat; shot 07-paused; press 'Sürdür'; press Tamamla; shot 08-resumed
step 'a click beside the buttons'; place="$(look NotificationCenter find 'Tez savunması')" || place="$(look NotificationCenter find 'Bitirme sunumu')"; [[ -n "$place" ]] && hand click $place; sleep 3; cat "$diary"
step 'behind a window'; open -a TextEdit; sleep 3; hand drag 520 94 1500 300; sleep 3; shot 09-behind; pkill -x TextEdit; osascript -e 'tell application "Finder" to activate'; sleep 2
step 'an update in English'; install 2 --english; sleep 3; killall chronod; sleep 9; shot 10-english; look NotificationCenter dump > "$out/10-english.txt" 2>&1; grep -ciE 'Today|Resume|Pause' "$out/10-english.txt"
step 'a button while Orbit is closed'; : > "$diary"; osascript -e 'tell application "Orbit" to quit'; sleep 6; pgrep -lx Orbit; shot 11-closed; press Start; sleep 6; pgrep -lx Orbit; shot 12-reopened; cut -c1-160 "$diary"
step 'a button after a crash'; : > "$diary"; pkill -9 -x Orbit; sleep 2; press Duraklat; sleep 4; shot 13-unanswered
# The first press finds nobody. Then the button becomes a link, sooner or later on a slow Mac.
for n in 2 3 4; do press Duraklat; sleep 5; pgrep -lx Orbit && { echo "opened by press $n"; break; }; done; shot 14-recovered; cut -c1-160 "$diary"
step 'a downloaded app, already allowed'
xattr -r -w com.apple.quarantine "00c1;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$installed"; "$register" -f -R "$installed"; killall chronod; sleep 2; open "$installed"; sleep 8; pgrep -lx Orbit || echo 'does not run'
gallery 15 && search; shot 15-downloaded; look NotificationCenter dump 2>&1 | grep -o "$id.widgets:[a-z]*:[A-Za-z]*" | sort -u | wc -l; close
step system; log show --last 9m --style compact --predicate '(process == "chronod" OR process == "OrbitWidgets" OR process == "linkd" OR process == "sandboxd" OR process == "kernel") AND eventMessage CONTAINS[c] "kiyi"' 2>/dev/null | cut -c1-420 > "$out/system.log"
grep -iE 'deny|denied|crash|exceeded|fail' "$out/system.log" | head -30; ls "$HOME/Library/Logs/DiagnosticReports" 2>/dev/null | grep -i orbit
pkill -x Orbit
true
