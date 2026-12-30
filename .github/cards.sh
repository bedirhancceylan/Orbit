#!/bin/bash
# Cards.sh SECONDS FILTER: runs one card test with a limit. Expects built tests.
set -uo pipefail
cd "$(dirname "$0")/.."
[[ $# == 2 && "$1" =~ ^[1-9][0-9]{1,3}$ ]] || { echo ".github/cards.sh seconds filter" >&2; exit 2; }
[[ -z ${ORBIT_CARD_SHEETS:-} ]] || mkdir -p "$ORBIT_CARD_SHEETS"
swift test --build-system native --skip-build --filter "$2" &
job=$!
for ((i=0;i<$1;i++)); do
    kill -0 "$job" 2>/dev/null || { wait "$job"; exit; }
    sleep 1
done
echo "Stalled after $1 seconds."
for id in $(pgrep xctest); do
    stack="$(mktemp)"
    sample "$id" 2 -mayDie -file "$stack" >/dev/null 2>&1
    grep -A70 'Thread_.*Main\|com.apple.main-thread' "$stack" | head -90
    rm -f -- "$stack"
    kill -9 "$id"
done
kill -9 "$job" 2>/dev/null
exit 1
