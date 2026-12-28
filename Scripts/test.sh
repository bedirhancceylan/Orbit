#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d -t OrbitTests)"
trap 'rm -rf -- "$scratch"' EXIT
swift test --scratch-path "$scratch" -j 5
