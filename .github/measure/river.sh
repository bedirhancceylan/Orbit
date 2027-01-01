#!/bin/bash
# river.sh [hour] [old commit] [new commit] [seconds]
# Takes the river of two versions apart on one disposable Mac, without building the app.
set -euo pipefail
cd "$(dirname "$0")/../.."
hour="${1:-9}" old="${2:-4510108}" new="${3:-ac257fc}" seconds="${4:-4}"
work="$(mktemp -d -t OrbitRiver)"
trap 'rm -rf -- "$work"' EXIT
build() {
    mkdir "$work/$1"
    for name in Personal/River{Scene,Sky,Animals,Predators,Wildlife,Visit,Shade,Tape,Layers} UI/EndlessMotion UI/Cadence; do
        git show "$2:Sources/Desk/$name.swift" > "$work/$1/${name##*/}.swift"
    done
    xcrun swiftc -swift-version 5 -O -wmo -parse-as-library -module-name River "$work/$1"/*.swift .github/measure/river.swift -o "$work/river-$1" 2> "$work/$1.log" ||
        { grep -A3 'error:' "$work/$1.log" >&2; return 1; }
}
build old "$old" & first=$!
build new "$new" & second=$!
wait "$first"
wait "$second"
: > "$work/raw.tsv"
# Old, new, new, old: a Mac that gets slower or faster meets both.
"$work/river-old" measure old "$hour" 1 "$seconds" "$work/raw.tsv"
"$work/river-new" measure new "$hour" 1 "$seconds" "$work/raw.tsv"
"$work/river-new" measure new "$hour" 2 "$seconds" "$work/raw.tsv"
"$work/river-old" measure old "$hour" 2 "$seconds" "$work/raw.tsv"
"$work/river-new" table "$work/raw.tsv"
