#!/bin/bash
# Checks on a disposable GitHub Mac what macOS allows a free, unnotarized app:
# does its widget reach the gallery and the desktop, does its button work, does
# an update arrive, and which panels stay visible while widgets are edited.
set -uo pipefail
[[ ${GITHUB_ACTIONS:-} == true && -n ${ORBIT_PROBE:-} ]] || { echo 'Only for a disposable GitHub Mac.' >&2; exit 2; }
cd "$(dirname "$0")"
out="$ORBIT_PROBE"; mkdir -p "$out"; work="$(mktemp -d)"
sw_vers; uname -m; csrutil status
sdk="$(xcrun --sdk macosx --show-sdk-path)"; arch="$(uname -m)"
for tool in Look Hand Panels; do xcrun swiftc -swift-version 5 "$tool.swift" -o "$work/$tool" || exit 1; done
look(){ "$work/Look" "$@"; }; hand(){ "$work/Hand" "$@"; }; shot(){ screencapture -x "$out/$1.png" 2>/dev/null; }
step(){ printf '\n== %s\n' "$*"; }
id=local.orbit.probe widgets=local.orbit.probe.widgets
data="$HOME/Library/Containers/$widgets/Data"
register=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
mkdir -p "$HOME/Library/Application Support/OrbitProbe"
echo 'shared line' > "$HOME/Library/Application Support/OrbitProbe/reading.txt"
cat > "$work/host.swift" <<'SWIFT'
import AppKit
import WidgetKit
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
WidgetCenter.shared.reloadAllTimelines()
WidgetCenter.shared.getCurrentConfigurations { result in
    let text = "configurations \(result)\n"
    try? text.write(toFile: NSHomeDirectory() + "/Library/Application Support/OrbitProbe/configurations.txt", atomically: true, encoding: .utf8)
}
app.run()
SWIFT
cat > "$work/widgets.entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.temporary-exception.files.home-relative-path.read-only</key><array><string>/Library/Application Support/OrbitProbe/</string></array>
</dict></plist>
PLIST
echo '["AnyResolverProviding","AppEntity","AppEnum","AppExtension","AppIntent","AppIntentsPackage","AppShortcutProviding","AppShortcutsProvider","DynamicOptionsProvider","EntityQuery","ExtensionPointDefining","IntentValueQuery","Resolver","TransientEntity","_AssistantIntentsProvider","_GenerativeFunctionExtractable","_IntentValueRepresentable"]' > "$work/protocols.json"
plist(){ # FILE ID NAME TYPE BUILD
    plutil -create xml1 "$1"
    for pair in "CFBundleIdentifier=$2" "CFBundleName=$3" "CFBundleDisplayName=Orbit Probe" "CFBundleExecutable=$3" "CFBundlePackageType=$4" \
        CFBundleShortVersionString=1.0 "CFBundleVersion=$5" LSMinimumSystemVersion=15.0 CFBundleInfoDictionaryVersion=6.0; do
        plutil -insert "${pair%%=*}" -string "${pair#*=}" "$1"
    done
    plutil -insert CFBundleSupportedPlatforms -json '["MacOSX"]' "$1"
}
build(){ # NUMBER
    local n="$1" area="$work/$1" app ext
    app="$area/Orbit Probe.app"; ext="$app/Contents/PlugIns/OrbitProbeWidgets.appex"
    mkdir -p "$app/Contents/MacOS" "$ext/Contents/MacOS" "$ext/Contents/Resources"
    echo "let BUILD = $n" > "$area/Build.swift"
    xcrun swiftc -swift-version 5 -sdk "$sdk" -target "$arch-apple-macosx15.0" "$work/host.swift" -o "$app/Contents/MacOS/Orbit Probe" || return 1
    xcrun swiftc -swift-version 5 -parse-as-library -application-extension -O -wmo -module-name OrbitProbeWidgets -sdk "$sdk" -target "$arch-apple-macosx15.0" \
        -emit-const-values-path "$area/values.swiftconstvalues" -Xfrontend -const-gather-protocols-file -Xfrontend "$work/protocols.json" \
        Probe.swift "$area/Build.swift" -Xlinker -e -Xlinker _NSExtensionMain -o "$ext/Contents/MacOS/OrbitProbeWidgets" || return 1
    plist "$app/Contents/Info.plist" "$id" 'Orbit Probe' APPL "$n"
    plutil -insert LSUIElement -bool true "$app/Contents/Info.plist"
    plist "$ext/Contents/Info.plist" "$widgets" OrbitProbeWidgets 'XPC!' "$n"
    plutil -insert NSExtension -json '{"NSExtensionPointIdentifier":"com.apple.widgetkit-extension"}' "$ext/Contents/Info.plist"
    # What Xcode does after compiling, so that the system knows the button.
    printf '%s\n' "$PWD/Probe.swift" "$area/Build.swift" > "$area/sources.list"; echo "$area/values.swiftconstvalues" > "$area/values.list"
    xcrun appintentsmetadataprocessor --toolchain-dir "$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain" --module-name OrbitProbeWidgets --sdk-root "$sdk" \
        --xcode-version "$(xcodebuild -version | awk '/Build/{print $3}')" --platform-family macOS --deployment-target 15.0 --bundle-identifier "$widgets" \
        --target-triple "$arch-apple-macosx15.0" --source-file-list "$area/sources.list" --swift-const-vals-list "$area/values.list" \
        --binary-file "$ext/Contents/MacOS/OrbitProbeWidgets" --output "$ext/Contents/Resources" --compile-time-extraction --deployment-aware-processing 2>&1 | tail -4
    ls "$ext/Contents/Resources"
    codesign --force --sign - --timestamp=none --entitlements "$work/widgets.entitlements" "$ext" && codesign --force --sign - --timestamp=none "$app" &&
        codesign --verify --deep --strict "$app"
}
install(){ # NUMBER
    pkill -x 'Orbit Probe'; sleep 1; rm -rf '/Applications/Orbit Probe.app'
    ditto "$work/$1/Orbit Probe.app" '/Applications/Orbit Probe.app'
    # One known copy only. A second one could answer for the widget.
    "$register" -u "$work/$1/Orbit Probe.app" 2>/dev/null
    "$register" -f -R -trusted '/Applications/Orbit Probe.app'
    open '/Applications/Orbit Probe.app'
}
menu(){ # Opens "Edit Widgets…" from the menu of the desktop.
    osascript -e 'tell application "Finder" to activate' ; sleep 1
    hand right 900 430; sleep 2; shot "$1-menu"
    look Finder dump | grep -i 'menuitem' | tail -30 > "$out/$1-menu.txt"
    local place; place="$(look Finder find 'Edit Widgets')" && { echo "menu item at $place"; hand click $place; } || { echo 'menu item by keyboard'; hand type 'Edit W'; hand key 36; }
    for _ in 1 2 3 4 5 6 7 8; do sleep 1; look NotificationCenter find 'widget-add-sheet-done' > /dev/null && { echo 'the gallery is open'; return; }; done
    echo 'the gallery did not open'
}
step tools; build 1 || exit 1; build 2 || exit 1
step 'notification center'
agent=/System/Library/LaunchAgents/com.apple.notificationcenterui.plist
launchctl print "gui/$UID/com.apple.notificationcenterui.agent" 2>&1 | head -4
launchctl enable "gui/$UID/com.apple.notificationcenterui.agent"; launchctl load -w "$agent" 2>&1; launchctl bootstrap "gui/$UID" "$agent" 2>&1
launchctl kickstart "gui/$UID/com.apple.notificationcenterui.agent" 2>&1; sleep 4
ps -axo pid,comm | grep -iE 'NotificationCenter|chronod|WindowManager|Dock$' | grep -v grep
step install; install 1; sleep 6; killall chronod; sleep 4
pluginkit -m -A -D -v -p com.apple.widgetkit-extension | grep -i 'orbit' || echo 'not listed'
"$work/Panels" "$out/diary.txt" & panels=$!
sleep 3; shot 01-panels
step 'the gallery opens'; echo "edit $(date +%T)"; menu 02
for i in 2 3 4; do sleep $i; shot "03-gallery-$i"; done
hand list > "$out/03-windows.txt"
look NotificationCenter dump > "$out/03-gallery.txt" 2>&1; wc -l "$out/03-gallery.txt"; grep -i 'orbit' "$out/03-gallery.txt" | head
step search; place="$(look NotificationCenter find Search)" && hand click $place; sleep 1; hand type 'Orbit'; sleep 4; shot 04-search
look NotificationCenter dump > "$out/04-search.txt" 2>&1; grep -i 'orbit' "$out/04-search.txt" | head -20
step 'add to the desktop'
place="$(grep -i 'orbit' "$out/04-search.txt" | grep -iE 'button|image|group|cell' | tail -1 | sed -E 's/.*\[([0-9]+ [0-9]+) .*/\1/')"; echo "place $place"
[[ -n "$place" ]] && hand click $place; sleep 5; shot 05-added
look NotificationCenter dump > "$out/05-added.txt" 2>&1
look NotificationCenter press Done || hand key 53; echo "done $(date +%T)"; sleep 5; shot 06-after
hand list > "$out/06-windows.txt"; look NotificationCenter dump > "$out/06-after.txt" 2>&1; grep -iE 'orbit|press' "$out/06-after.txt" | head
step 'diary of the extension'; find "$data/Documents" -name diary.txt -exec cat {} \; 2>&1 | tail -20
step 'the button'; place="$(look NotificationCenter find 'Press 0')" && { hand click $place; sleep 4; shot 07-pressed; }
defaults read "$data/Library/Preferences/$widgets.plist" 2>&1 | head -5
step 'an update'; install 2; sleep 3; shot 08-update-early; killall chronod; sleep 8; shot 08-update; look NotificationCenter dump 2>&1 | grep -iE 'orbit|press' | head
find "$data/Documents" -name diary.txt -exec tail -5 {} \; ; cat "$HOME/Library/Application Support/OrbitProbe/configurations.txt"
step 'edit again'; echo "edit $(date +%T)"; menu 09; sleep 5; shot 09-edit; hand list > "$out/09-windows.txt"
look NotificationCenter press Done || hand key 53; echo "done $(date +%T)"; sleep 3; shot 10-back
step 'show desktop and Mission Control'
hand key 103; sleep 3; shot 11-show-desktop; hand key 103; sleep 2; open -a 'Mission Control'; sleep 3; shot 12-mission-control; hand key 53; sleep 2
# A person downloads a disk image. Its files keep the mark of the download until
# macOS has asked once. The second value is the mark after "Open Anyway".
for mark in 00c1 0081; do
    step "a downloaded app, mark $mark"; pkill -x 'Orbit Probe'; sleep 1
    xattr -r -w com.apple.quarantine "$mark;$(printf %x "$(date +%s)");Safari;$(uuidgen)" '/Applications/Orbit Probe.app'
    "$register" -f -R '/Applications/Orbit Probe.app'; killall chronod; sleep 3
    ( open '/Applications/Orbit Probe.app' ) & sleep 6; shot "13-downloaded-$mark"; pgrep -lx 'Orbit Probe' || echo 'does not run'
    look NotificationCenter dump 2>&1 | grep -iE 'orbit|press' | head -4
    if pgrep -x CoreServicesUIAgent > /dev/null; then echo 'macOS asks first'; pkill -x CoreServicesUIAgent; sleep 1; fi
    menu "14-$mark"; place="$(look NotificationCenter find Search)" && { hand click $place; sleep 1; hand type 'Orbit'; }; sleep 4; shot "15-search-$mark"
    look NotificationCenter dump 2>&1 | grep -i 'orbitprobe:system' | sort -u | head -5
    look NotificationCenter press Done || hand key 53; sleep 2
done
kill "$panels"; pkill -x 'Orbit Probe'
step 'what an app could notice'; grep -vE 'workspace NSWorkspace(Will|Did)(Launch|Terminate)' "$out/diary.txt" | cut -c1-190 | head -150
step system
log show --last 8m --style compact --predicate '(process == "chronod" OR process == "pkd" OR process == "NotificationCenter" OR process == "amfid" OR process == "kernel" OR process == "syspolicyd" OR process == "OrbitProbeWidgets" OR process == "linkd" OR process == "runningboardd") AND eventMessage CONTAINS[c] "orbit"' 2>/dev/null | cut -c1-420 > "$out/system.log"
wc -l "$out/system.log"; grep -iE 'purg|ignor|reject|denied|deny|not allowed|restricted|error|added ext' "$out/system.log" | head -40
true
