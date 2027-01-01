#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
source Scripts/sources.sh
mode="${1:-}"; shift || true
case "$mode" in
    ink-corners) tests=(InkCorners);;
    ink-motion) tests=(InkMotionQA);;
    nova-ruler) tests=(GapMotionReview);;
    ink-drop) tests=(InkDrop);;
    ink) tests=(InkQA);;
    ink-energy) tests=(InkEnergy);;
    smoke) tests=(Smoke Interaction Presentation LocalReadings);;
    community) tests=(CommunityQA);;
    focus) tests=(FocusQA);;
    placement) tests=(PlacementQA);;
    controls) tests=(ControlQA);;
    quota-clock) tests=(QuotaClock);;
    live-preview) tests=(LivePreview);;
    preview) tests=(Entry);;
    *) echo "Use ink, ink-corners, ink-motion, nova-ruler, ink-drop, ink-energy, smoke, community, focus, placement, controls, quota-clock, preview or live-preview." >&2; exit 2;;
esac
out="$PWD/.build/QA"
mkdir -p "$out/Modules" "$PWD/.build/Review"
run="$(mktemp -d "$out/run.XXXXXXXX")"
trap 'rm -rf -- "$run"' EXIT
mkdir -p "$run/home" "$run/tmp"
export HOME="$run/home" CFFIXED_USER_HOME="$run/home" TMPDIR="$run/tmp" ORBIT_TEST_ROOT="$run/tmp"
common=(-DORBIT_INK_QA -swift-version 5 -target "$(uname -m)-apple-macosx15.0" -module-cache-path "$out/Modules" -I "$out" -L "$out")
# One static test module per compiler/SDK/source revision. Test processes and
# HOME directories remain independent. Never include QA code in Orbit.app.
source_id="$({ xcrun swiftc --version 2>&1; xcrun --show-sdk-path; uname -m; shasum -a 256 Scripts/qa.sh Scripts/sources.sh Sources/Engine/*.swift "${desk_library[@]}"; } | shasum -a 256 | cut -d' ' -f1)"
if [[ ! -f "$out/libDesk.a" || ! -f "$out/libEngine.a" || ! -f "$out/Desk.swiftmodule" || ! -f "$out/Engine.swiftmodule" || $(cat "$out/modules.id" 2>/dev/null || true) != "$source_id" ]]; then
    rm -f "$out/modules.id"
    xcrun swiftc "${common[@]}" -emit-library -static -emit-module -module-name Engine \
        -emit-module-path "$out/Engine.swiftmodule" Sources/Engine/*.swift -o "$out/libEngine.a"
    xcrun swiftc "${common[@]}" -enable-testing -parse-as-library -emit-library -static -emit-module -module-name Desk \
        -emit-module-path "$out/Desk.swiftmodule" -j 5 "${desk_library[@]}" -o "$out/libDesk.a"
    printf '%s\n' "$source_id" > "$out/modules.id"
fi
files=()
for name in "${tests[@]}"; do
    path="Scripts/QA/$name.swift"
    if [[ "$name" == Entry ]]; then path=Sources/Desk/App/Entry.swift; fi
    { echo '@testable import Desk'; cat "$path"; } > "$run/$name.swift"
    files+=("$run/$name.swift")
done
xcrun swiftc "${common[@]}" -parse-as-library -j 4 "${files[@]}" -lDesk -lEngine -o "$run/check"
case "$mode" in
    community)
        unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy
        export NO_PROXY=127.0.0.1 no_proxy=127.0.0.1
        node Server/client-qa.mjs "$run/check";;
    nova-ruler)
        for scale in 1 2; do
            for lang in 0 1; do
                QA_RASTER=1 QA_SCALE="$scale" QA_EN="$lang" QA_TWELVE="$lang" "$run/check" "$run/ruler-$scale-$lang"
            done
        done;;
    preview) "$run/check" --visual-check;;
    *) "$run/check" "$@";;
esac
