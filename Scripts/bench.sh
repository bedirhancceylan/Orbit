#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Scripts/sources.sh
out="$PWD/.build/Benchmark"
mkdir -p "$out/Modules"
sandbox="$(mktemp -d "$out/test.XXXXXXXX")"
trap 'if [[ "$sandbox" == "$out"/test.* ]]; then /bin/rm -r "$sandbox"; fi' EXIT
mkdir "$sandbox/home" "$sandbox/tmp"
export HOME="$sandbox/home" CFFIXED_USER_HOME="$sandbox/home" TMPDIR="$sandbox/tmp" ORBIT_BENCH_DIR="$sandbox"
machine="$(uname -m)"
optimization=-O
if [[ "${ORBIT_BENCH_DEBUG:-0}" == 1 ]]; then optimization=-Onone; fi
common=(-swift-version 5 -target "$machine-apple-macosx15.0" -module-cache-path "$out/Modules" -D ORBIT_BENCH -j 4 "$optimization")
xcrun swiftc "${common[@]}" -emit-library -static -emit-module -module-name Engine \
  -emit-module-path "$out/Engine.swiftmodule" Sources/Engine/*.swift -o "$out/libEngine.a"
xcrun swiftc "${common[@]}" -whole-module-optimization -num-threads 4 -I "$out" -L "$out" -lEngine \
  "${desk_library[@]}" Scripts/QA/OrbitBench.swift -o "$out/OrbitBench"
"$out/OrbitBench" | tee "$out/results.tsv"
