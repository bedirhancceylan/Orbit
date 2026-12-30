#!/bin/bash
# Run from the repository root. Each run gets an empty app home.
set -euo pipefail
umask 077
source Scripts/sources.sh
out="$PWD/.build/ShellReview"
mkdir -p "$out/Modules"
work="$(mktemp -d "$out/Session.XXXXXXXX")"
mkdir -p "$work/Home" "$work/Temp"
export HOME="$work/Home" CFFIXED_USER_HOME="$work/Home" TMPDIR="$work/Temp" ORBIT_TEST_ROOT="$work/Temp"
common=(-j 2 -swift-version 5 -target "$(uname -m)-apple-macosx15.0" -module-cache-path "$out/Modules" -I "$out" -L "$out")
# Source paths come from the in-repository inventory. No filenames or user
# data from the desktop are copied into the module or the gallery.
build_module() {
    local module="$1" file stem
    shift
    local map="$out/$module.map.json"
    local objects=()
    (
        printf '{"":{"swift-dependencies":".build/ShellReview/%s.master.swiftdeps"}' "$module"
        for file in "$@"; do
            stem=".build/ShellReview/$module-${file//\//_}"
            printf ',"%s":{"object":"%s.o","swift-dependencies":"%s.swiftdeps"}' "$file" "$stem" "$stem"
        done
        printf '}\n'
    ) > "$map"
    for file in "$@"; do objects+=("$out/$module-${file//\//_}.o"); done
    xcrun swiftc "${common[@]}" -parse-as-library -enable-testing -DORBIT_INK_QA -module-name "$module" \
        -emit-module -emit-module-path "$out/$module.swiftmodule" -incremental -emit-object \
        -output-file-map "$map" "$@"
    for file in "${objects[@]}"; do test -s "$file"; done
    /usr/bin/libtool -static -o "$out/lib$module.a" "${objects[@]}"
}
build_module Engine Sources/Engine/*.swift
build_module Desk "${desk_library[@]}"
xcrun swiftc "${common[@]}" -parse-as-library Scripts/QA/ShellReview.swift -lDesk -lEngine -o "$out/review"
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' "$out/review" "$@"
