#!/bin/bash
# quit.sh TAG: does this release close when it is asked to?
set -uo pipefail
[[ ${GITHUB_ACTIONS:-} == true ]] || exit 2
cd "$(dirname "$0")"; work="$(mktemp -d)"; app=/Applications/Orbit.app; data="$HOME/Library/Application Support/KiyiDesktop"
sw_vers -productVersion
xcrun swiftc -swift-version 5 ax.swift -o "$work/ax" || exit 1
defaults write local.kiyi.desktop Orbit.Active.Declined -bool true
for tag in "$@"; do for state in quiet working catalog; do
    rm -rf "$app" "$data" "$work/old"
    curl -fsSL -o "$work/old.zip" "https://github.com/bedirhancceylan/Orbit/releases/download/$tag/Orbit-macOS.zip" || exit 1
    ditto -x -k "$work/old.zip" "$work/old" && mv "$work/old/Orbit.app" "$app"
    mkdir -p -m 700 "$data"; python3 -I profile.py seed "$data/layout.json" $([[ $state == quiet ]] && echo quiet); chmod 600 "$data/layout.json"
    open "$app"; sleep 14; [[ $state != catalog ]] || { open "$app"; sleep 6; }
    pid="$(pgrep -x Orbit)"; start=$SECONDS
    osascript -e 'with timeout of 40 seconds' -e 'tell application "Orbit" to quit' -e 'end timeout' 2>&1 &
    for ((i=0;i<40;i++)); do kill -0 "$pid" 2>/dev/null || break; sleep 1
        if (( i == 8 )); then sample "$pid" 2 -mayDie 2>/dev/null | sed -n '/Call graph/,/Total number/p' | head -90; "$work/ax" Orbit dump | grep -E 'AXWindow|AXSheet|AXDialog' | head; fi
    done
    wait %1 2>/dev/null
    kill -0 "$pid" 2>/dev/null && echo "RESULT $tag $state: still open after $((SECONDS-start)) s" || echo "RESULT $tag $state: closed after $((SECONDS-start)) s"
    pkill -9 -x Orbit; sleep 2
done; done
