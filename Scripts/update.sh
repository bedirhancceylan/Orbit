#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $# -lt 2 ]] || exit 2
case "${1:-}" in
    --build) bash Scripts/build.sh ;;
    ''|--check) ;;
    *) echo 'Scripts/update.sh [--build|--check]' >&2; exit 2 ;;
esac
bash Scripts/verify.sh
xcrun swift Scripts/Packaging/Update.swift "${1:-}"
