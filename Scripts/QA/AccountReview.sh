#!/bin/bash
# Run with --matrix to include both scales and name lengths in each language and appearance.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
source Scripts/sources.sh
mkdir -p .build/Review
work="$(mktemp -d "$PWD/.build/AccountReview.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
proof="$(mktemp -d "$PWD/.build/Review/AccountReview.XXXXXXXX")"
printf 'Output %s\n' "$proof"
mkdir -p "$work/home" "$work/Modules"
export HOME="$work/home" CFFIXED_USER_HOME="$work/home" TMPDIR="$work" ORBIT_TEST_ROOT="$work"
export SWIFT_MODULECACHE_PATH="$work/Modules" CLANG_MODULE_CACHE_PATH="$work/Modules"
common=(-swift-version 5 -target "$(uname -m)-apple-macosx15.0" -module-cache-path "$work/Modules" -j 2 -I "$work" -L "$work")
xcrun swiftc "${common[@]}" -emit-library -static -emit-module -module-name Engine \
    -emit-module-path "$work/Engine.swiftmodule" Sources/Engine/*.swift -o "$work/libEngine.a"
xcrun swiftc "${common[@]}" -enable-testing -parse-as-library -emit-library -static -emit-module -module-name Desk \
    -emit-module-path "$work/Desk.swiftmodule" "${desk_library[@]}" -o "$work/libDesk.a"
if [[ ! -e Sources/Desk/Accounts/LocalAdmission.swift ]]; then common+=(-DACCOUNT_REVIEW_BASELINE); fi
fixtures=(Scripts/QA/AccountReview.swift)
case "${1:-}" in
    --shelf)
        common+=(-DORBIT_COMPONENT_REVIEW)
        if ! grep -q 'struct Review {' Sources/Desk/Ink/ShelfPacket.swift; then common+=(-DSHELF_REVIEW_BASELINE); fi
        if grep -q 'struct LensReview:' Sources/Desk/Ink/InkLens.swift; then common+=(-DSHELF_REVIEW_LENS); fi
        if grep -q 'struct ShelfPaletteChoice' Sources/Desk/Ink/ShelfPalette.swift; then common+=(-DSHELF_REVIEW_PALETTE); fi
        fixtures+=(Scripts/QA/ShelfReview.swift)
        ;;
    --limits) common+=(-DORBIT_COMPONENT_REVIEW); fixtures+=(Scripts/QA/LimitReview.swift);;
    --peers) common+=(-DORBIT_COMPONENT_REVIEW); fixtures+=(Tests/Accounts/SyntheticPeers.swift Scripts/QA/PeerReview.swift);;
esac
xcrun swiftc "${common[@]}" -parse-as-library "${fixtures[@]}" -lDesk -lEngine -o "$work/review"
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' "$work/review" "$proof" "$@"
