#!/bin/bash
# Checks on a disposable GitHub Mac what macOS allows a free, unnotarized app:
# does its widget extension reach the gallery, and which panels stay visible
# while widgets are edited.
set -uo pipefail
[[ ${GITHUB_ACTIONS:-} == true && -n ${ORBIT_PROBE:-} ]] || { echo 'Only for a disposable GitHub Mac.' >&2; exit 2; }
cd "$(dirname "$0")"
out="$ORBIT_PROBE"; mkdir -p "$out"; work="$(mktemp -d)"
sw_vers; uname -m
sdk="$(xcrun --sdk macosx --show-sdk-path)"; arch="$(uname -m)"
xcrun swiftc -swift-version 5 ../update/ax.swift -o "$work/ax" || exit 1
xcrun swiftc -swift-version 5 Hand.swift -o "$work/hand" || exit 1
xcrun swiftc -swift-version 5 Panels.swift -o "$work/panels" || exit 1
ax(){ "$work/ax" "$@"; }; hand(){ "$work/hand" "$@"; }; shot(){ screencapture -x "$out/$1.png" 2>/dev/null; }
app="$HOME/Applications/Orbit Probe.app"; ext="$app/Contents/PlugIns/OrbitProbeWidgets.appex"
mkdir -p "$app/Contents/MacOS" "$ext/Contents/MacOS" "$HOME/Library/Application Support/OrbitProbe"
echo 'shared line' > "$HOME/Library/Application Support/OrbitProbe/reading.txt"
cat > "$work/host.swift" <<'SWIFT'
import AppKit
import WidgetKit
let app = NSApplication.shared
app.setActivationPolicy(.regular)
WidgetCenter.shared.reloadAllTimelines()
WidgetCenter.shared.getCurrentConfigurations { print("configurations", $0) }
app.run()
SWIFT
xcrun swiftc -swift-version 5 -sdk "$sdk" -target "$arch-apple-macosx15.0" "$work/host.swift" -o "$app/Contents/MacOS/Orbit Probe" || exit 1
xcrun swiftc -swift-version 5 -parse-as-library -application-extension -O -sdk "$sdk" -target "$arch-apple-macosx15.0" \
    Probe.swift -Xlinker -e -Xlinker _NSExtensionMain -o "$ext/Contents/MacOS/OrbitProbeWidgets" || exit 1
plist(){ # FILE ID NAME TYPE
    plutil -create xml1 "$1"
    for pair in "CFBundleIdentifier=$2" "CFBundleName=$3" "CFBundleDisplayName=$3" "CFBundleExecutable=$3" "CFBundlePackageType=$4" \
        CFBundleShortVersionString=1.0 CFBundleVersion=1 LSMinimumSystemVersion=15.0 CFBundleInfoDictionaryVersion=6.0; do
        plutil -insert "${pair%%=*}" -string "${pair#*=}" "$1"
    done
    plutil -insert CFBundleSupportedPlatforms -json '["MacOSX"]' "$1"
}
plist "$app/Contents/Info.plist" local.orbit.probe 'Orbit Probe' APPL
plist "$ext/Contents/Info.plist" local.orbit.probe.widgets OrbitProbeWidgets 'XPC!'
plutil -insert NSExtension -json '{"NSExtensionPointIdentifier":"com.apple.widgetkit-extension"}' "$ext/Contents/Info.plist"
cat > "$work/ext.entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.temporary-exception.files.home-relative-path.read-only</key><array><string>/Library/Application Support/OrbitProbe/</string></array>
</dict></plist>
PLIST
codesign --force --sign - --timestamp=none --entitlements "$work/ext.entitlements" "$ext" && codesign --force --sign - --timestamp=none "$app" || exit 1
codesign --verify --deep --strict --verbose=2 "$app"
"$work/panels" & panels=$!
sleep 2; shot 01-panels; hand list > "$out/01-panels.txt"
open "$app"; sleep 6
echo '== registered'; pluginkit -m -A -D -v -p com.apple.widgetkit-extension | grep -i orbit || echo 'not listed'
osascript -e 'tell application "Finder" to activate'; sleep 1
size="$(osascript -e 'tell application "Finder" to get bounds of window of desktop')"; echo "desktop $size"
hand right 900 420; sleep 2; shot 02-menu; ax Finder dump | grep -i 'menuitem' | head -40 | tee "$out/02-menu.txt"
# The menu opens at the pointer. "Edit Widgets…" is its fourth line.
hand click 979 512
for i in 1 2 4 8; do sleep $i; shot "03-gallery-$i"; done
hand list > "$out/03-gallery.txt"; ps -axo comm | grep -iE 'notif|widget|chrono|windowmanager|wallpaper' | sort | uniq -c | tee "$out/03-processes.txt"
ax NotificationCenter dump > "$out/03-gallery-ax.txt" 2>&1
hand type 'Orbit'; sleep 4; shot 04-search; ax NotificationCenter dump > "$out/04-search-ax.txt" 2>&1
grep -i 'orbit' "$out/04-search-ax.txt" | head -20
ax NotificationCenter press 'Orbit' ; sleep 3; shot 05-chosen; ax NotificationCenter dump > "$out/05-chosen-ax.txt" 2>&1
hand key 53; sleep 1; ax NotificationCenter press 'Done'; sleep 3; shot 06-after; hand list > "$out/06-after.txt"
# Show Desktop and Mission Control, with the same panels.
hand key 103; sleep 3; shot 07-show-desktop; hand list > "$out/07-show-desktop.txt"; hand key 103; sleep 2
open -a 'Mission Control'; sleep 3; shot 08-mission-control; hand list > "$out/08-mission-control.txt"; hand key 53
echo '== panels'; for f in 01-panels 03-gallery 06-after 07-show-desktop 08-mission-control; do echo "-- $f"; grep '^panels' "$out/$f.txt"; done
echo '== system'; log show --last 3m --style compact --predicate '(process == "chronod" OR process == "pkd" OR process == "NotificationCenter" OR process == "amfid" OR process == "kernel" OR process == "syspolicyd" OR process == "OrbitProbeWidgets") AND eventMessage CONTAINS[c] "orbit"' 2>/dev/null | cut -c1-400 | tee "$out/system.log" | tail -60
kill "$panels"; pkill -x 'Orbit Probe'
# Artifact stores are not reachable from everywhere. Small copies in the log are.
for f in 03-gallery-4 04-search 05-chosen 06-after; do
    sips -s format jpeg -s formatOptions 35 -Z 900 "$out/$f.png" --out "$work/$f.jpg" > /dev/null 2>&1 && { echo "== image $f"; base64 -i "$work/$f.jpg" | fold -w 4000; echo "== end"; }
done
true
