#!/bin/bash
# Cards.sh SECONDS FILTER: runs one card test with a limit. Expects built tests.
# A shared Mac can be slow. A test that writes cards.log only counts as stalled
# when no card has moved for 90 seconds, up to twice the given limit.
set -uo pipefail
cd "$(dirname "$0")/.."
[[ $# == 2 && "$1" =~ ^[1-9][0-9]{1,3}$ ]] || { echo ".github/cards.sh seconds filter" >&2; exit 2; }
[[ -z ${ORBIT_CARD_SHEETS:-} ]] || mkdir -p "$ORBIT_CARD_SHEETS"
swift test --build-system native --skip-build --filter "$2" &
job=$!
[[ -z ${ORBIT_CARD_SHEETS:-} ]] || rm -f -- "$ORBIT_CARD_SHEETS/cards.log"
log="${ORBIT_CARD_SHEETS:-/nonexistent}/cards.log"
for ((i=0;i<2*$1;i++)); do
    kill -0 "$job" 2>/dev/null || { wait "$job"; exit; }
    if [[ -f "$log" ]]; then
        (( $(date +%s) - $(stat -f %m "$log") < 90 )) || break
    elif (( i >= $1 )); then break; fi
    sleep 1
done
echo "Stalled after $i seconds."
tail -3 "${ORBIT_CARD_SHEETS:-/nonexistent}/cards.log" 2>/dev/null
for id in $(pgrep xctest); do
    stack="${ORBIT_CARD_SHEETS:-$(mktemp -d)}/stack.txt"
    sample "$id" 2 -mayDie -file "$stack" >/dev/null 2>&1
    # The indentation grows with every frame. Keep the names, drop the test runner.
    awk '/com.apple.main-thread/{on=1} /Thread_/&&!/main-thread/{on=0} on' "$stack" |
        sed -E 's/^[ +!:|0-9]*//' | grep -v 'XCTestCore' | head -160
    kill -9 "$id"
done
kill -9 "$job" 2>/dev/null
exit 1
