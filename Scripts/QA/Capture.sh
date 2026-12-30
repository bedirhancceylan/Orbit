#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ $# == 0 || ( $# == 1 && "$1" == --stage ) ]] || exit 2
mkdir -p .build
# Verify the shipped executable against a new set of captures. Never let a
# WindowServer failure fall back to the previous run's images.
app="$PWD/dist/Orbit.app"
if [[ ${1:-} == --stage ]]; then app="$PWD/.build/Staged/Orbit.app";fi
area="$(mktemp -d "$PWD/.build/Capture.XXXXXXXX")"
trap 'rm -rf -- "$area"' EXIT
mkdir "$area/home" "$area/tmp"
touch "$area/start"
shots=(Category-{time,tools,code,wellbeing,visuals,workspace,system,finance,leisure,everyday,study,campus} Timer-A Timer-Pair Desktop-Scene Desktop-Timer B-Clear B-Dark B-Liquid
       Window-{Launch,Timer-A,Timer-Pair,Gallery,Connections,FirstLogin,Limits,Community,Login,Cities,Company,Join,Welcome,Details,Timer-90,Hub,Menu,Study,Campus,Pomodoro,TimerEditor})
# ScreenCaptureKit can briefly fail at window creation. All captures must
# originate in this invocation, even if one needs a second attempt.
for attempt in 1 2 3; do
    HOME="$area/home" CFFIXED_USER_HOME="$area/home" TMPDIR="$area/tmp" \
    /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network-outbound (remote ip "*:*"))' \
    "$app/Contents/MacOS/Orbit" --visual-check
    missing=()
    for shot in "${shots[@]}"; do
        file=".build/Review/$shot.png"
        if [[ ! -s "$file" || ! "$file" -nt "$area/start" ]]; then missing+=("$shot"); fi
    done
    if [[ ${#missing[@]} == 0 ]]; then
        echo "✓ Güncel görüntü · ${#shots[@]}/${#shots[@]}"
        xcrun swift Scripts/QA/Measure.swift --windows
        exit 0
    fi
    echo "Güncel görüntü bekleniyor · ${missing[*]}" >&2
    if (( attempt < 3 )); then sleep 1; fi
done
exit 1
