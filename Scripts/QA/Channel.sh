#!/bin/bash
# Exercise the publishing gate with a local recorder, never a GitHub token.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
root="$(mktemp -d)"
trap 'rm -rf -- "$root"' EXIT
mkdir "$root/out" "$root/bin"
export GITHUB_REPOSITORY=bedirhancceylan/Orbit GITHUB_REF=refs/heads/main
export ORBIT_BUILD_NUMBER=107 GITHUB_SHA=1111111111111111111111111111111111111111
export LOG="$root/log" PATH="$root/bin:$PATH"
unset GH_TOKEN GITHUB_TOKEN
for f in Orbit.dmg Orbit-macOS.json Orbit-macOS.zip Orbit-Windows.json Orbit-Windows.zip; do echo test > "$root/out/$f"; done
cat > "$root/bin/gh" <<'GH'
#!/bin/bash
set -eu
echo "$*" >> "$LOG"
if [[ $1 == api ]]; then
    if [[ $MODE == offline ]]; then exit 13; fi
    if [[ $2 == --paginate ]]; then
        case "$MODE" in
            initial) : ;;
            newer) echo orbit-mac-108 ;;
            duplicate) echo orbit-mac-107 ;;
            advanced) if [[ $(grep -c '^api --paginate' "$LOG") == 2 ]]; then echo orbit-mac-108; fi ;;
            *) printf '%s\n' orbit-mac-99 orbit-mac-106 orbit-active-2026 orbit-mac-104 ;;
        esac
        exit 0
    fi
    if [[ $MODE == stale || ( $MODE == replaced && $(grep -c '/commits/main' "$LOG") == 2 ) ]]; then
        echo "2222222222222222222222222222222222222222"
    else echo "$GITHUB_SHA"; fi
elif [[ $2 == create && $MODE == failed ]]; then exit 17; fi
GH
chmod +x "$root/bin/gh"
attempt(){
    : > "$LOG"
    MODE="$1" bash Scripts/PublicUpdate/Channel.sh "$root/out" 2>/dev/null
}
ORBIT_RELEASE_DIGEST="$(bash Scripts/PublicUpdate/Channel.sh --digest "$root/out")"
export ORBIT_RELEASE_DIGEST
[[ "$ORBIT_RELEASE_DIGEST" =~ ^[0-9a-f]{64}$ ]]
if ORBIT_RELEASE_DIGEST="" attempt missingDigest; then exit 1; fi
if ORBIT_BUILD_NUMBER=108 attempt changedBuild; then exit 1; fi
for file in "$root/out"/*; do
    echo changed > "$file"
    if attempt changedFile || [[ -s "$LOG" ]]; then exit 1; fi
    echo test > "$file"
done
for test in stale offline replaced failed newer duplicate advanced; do
    if attempt "$test"; then exit 1; fi
    if grep -q '^release edit ' "$LOG"; then exit 1; fi
done
if GITHUB_REF=refs/heads/feature attempt other; then exit 1; fi
if GITHUB_REPOSITORY=example/Orbit attempt fork; then exit 1; fi
if ORBIT_BUILD_NUMBER=0 attempt zero; then exit 1; fi
mv "$root/out/Orbit.dmg" "$root/backup"
if attempt missing; then exit 1; fi
ln -s "$root/backup" "$root/out/Orbit.dmg"
if attempt link; then exit 1; fi
mv -f "$root/backup" "$root/out/Orbit.dmg"
attempt initial
if grep -q -- '--notes-start-tag' "$LOG"; then exit 1; fi
attempt normal
grep -q '^release create orbit-mac-107 .*--generate-notes --notes-start-tag orbit-mac-106 ' "$LOG"
grep -q "^release create orbit-mac-107 .*--draft .*--target $GITHUB_SHA" "$LOG"
grep -q '^release edit orbit-mac-107 .*--draft=false --latest' "$LOG"
grep -q '^### Yenilikler' <<< "$(sed 's/.*--notes //' "$LOG")"
test "$(grep -c '/commits/main' "$LOG")" = 2
test "$(grep -c '^api --paginate' "$LOG")" = 2
echo "PASS stable channel, incomplete or superseded builds never reach latest"
