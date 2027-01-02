#!/bin/bash
# Exercise the publishing gate with an invented GitHub, never a GitHub token.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
command -v jq >/dev/null || { echo "jq is needed for the invented GitHub." >&2; exit 2; }
root="$(mktemp -d)"
trap 'rm -rf -- "$root"' EXIT
mkdir "$root/out" "$root/bin"
export GITHUB_REPOSITORY=bedirhancceylan/Orbit GITHUB_REF=refs/heads/main
export ORBIT_BUILD_NUMBER=107 GITHUB_SHA=1111111111111111111111111111111111111111
export LOG="$root/log" HUB="$root/hub" PATH="$root/bin:$PATH"
unset GH_TOKEN GITHUB_TOKEN
files=(Orbit.dmg Orbit-macOS.json Orbit-macOS.zip Orbit-Windows.json Orbit-Windows.zip)
for f in "${files[@]}"; do echo "test $f" > "$root/out/$f"; done
# Every release is a folder with its number: name, state and files. MODE says what goes wrong.
cat > "$root/bin/gh" <<'GH'
#!/bin/bash
set -eu
echo "$*" >> "$LOG"
count(){ grep -c -- "$1" "$LOG"; }
if [[ $1 == api ]]; then
    shift
    path='' method=GET expr=.
    while (( $# )); do case "$1" in
        --paginate) shift ;;
        --method) method="$2"; shift 2 ;;
        --jq) expr="$2"; shift 2 ;;
        -F|-f) shift 2 ;;
        *) path="$1"; shift ;;
    esac; done
    if [[ $MODE == offline ]]; then exit 13; fi
    # Every question is lost twice. A page of an error is no answer.
    if [[ $MODE == hiccup && $method == GET ]] && (( $(grep -cF -- "$path" "$LOG") % 3 )); then echo '{"message":"502"}'; exit 1; fi
    path="${path#repos/bedirhancceylan/Orbit/}"
    if [[ $path == commits/main ]]; then
        sha="$GITHUB_SHA"
        case "$MODE" in
            stale|moved) sha=2222222222222222222222222222222222222222 ;;
            replaced) (( $(count '/commits/main') < 2 )) || sha=3333333333333333333333333333333333333333 ;;
        esac
        printf '{"sha":"%s"}' "$sha"
    elif [[ $path == compare/* ]]; then
        [[ $path == "compare/$GITHUB_SHA...2222222222222222222222222222222222222222?per_page=1" && $MODE == moved ]] && echo '{"status":"ahead"}' || echo '{"status":"diverged"}'
    elif [[ $path == releases/latest ]]; then
        printf '{"tag_name":"%s"}' "$(cat "$HUB/$(cat "$HUB/latest")/tag")"
    elif [[ $method == PATCH ]]; then
        rm "$HUB/${path##*/}/draft"; echo "${path##*/}" > "$HUB/latest"; echo '{"html_url":"page"}'
    elif [[ $method == DELETE ]]; then
        [[ -e $HUB/${path##*/}/draft ]] || { echo "a published release was deleted" >> "$LOG.fault"; exit 1; }
        rm -r "${HUB:?}/${path##*/}"; expr=empty
    elif [[ $path == releases/*/assets* ]]; then
        id="${path#releases/}"; id="${id%%/*}"
        for f in "$HUB/$id/files/"*; do
            [[ -e $f ]] || continue
            printf '{"name":"%s","state":"uploaded","size":%d}' "${f##*/}" "$(($(wc -c < "$f")))"
        done | jq -s .
    else
        if [[ $MODE == advanced && $(count '^release create') -gt 0 ]]; then mkdir -p "$HUB/90"; echo orbit-mac-108 > "$HUB/90/tag"; fi
        for d in "$HUB"/[0-9]*; do
            printf '{"id":%d,"tag_name":"%s","draft":%s,"prerelease":%s}' "${d##*/}" "$(cat "$d/tag")" \
                "$([[ -e $d/draft ]] && echo true || echo false)" "$([[ -e $d/prerelease ]] && echo true || echo false)"
        done | jq -s .
    fi | jq -r "$expr"
elif [[ $2 == create ]]; then
    tries=$(count '^release create')
    if [[ $MODE == failed ]]; then exit 17; fi
    d="$HUB/$((50 + tries))"; mkdir -p "$d/files"; echo "$3" > "$d/tag"; touch "$d/draft"
    shift 3
    while [[ $1 != --draft ]]; do
        if [[ $1 == *Windows.json && ( $MODE == cut || $MODE == broken && $tries == 1 ) ]]; then echo "upload broke off" >&2; exit 1; fi
        if [[ $1 == *Windows.json && $MODE == short && $tries == 1 ]]; then : > "$d/files/${1##*/}"; else cp "$1" "$d/files/"; fi
        shift
    done
fi
GH
cat > "$root/bin/curl" <<'CURL'
#!/bin/bash
set -eu
echo "curl $*" >> "$LOG"
url="${*: -1}"
[[ $url == https://github.com/bedirhancceylan/Orbit/releases/latest/download/* ]] || exit 3
while [[ $1 != -o ]]; do shift; done
if [[ $MODE == unserved ]]; then echo old > "$2"; else cp "$HUB/$(cat "$HUB/latest")/files/${url##*/}" "$2"; fi
CURL
printf '#!/bin/bash\n' > "$root/bin/sleep"
chmod +x "$root/bin/"*
release(){ # NUMBER NAME [draft|prerelease]
    mkdir -p "$HUB/$1/files"; echo "$2" > "$HUB/$1/tag"
    if [[ -n ${3:-} ]]; then touch "$HUB/$1/$3"; fi
}
attempt(){
    : > "$LOG"
    rm -rf "$HUB"; mkdir "$HUB"
    if [[ $1 != initial ]]; then
        release 1 orbit-mac-99; release 2 orbit-mac-106; release 3 orbit-active-2026 prerelease; release 4 orbit-mac-104
        echo 2 > "$HUB/latest"
    else release 3 orbit-active-2026 prerelease; fi
    case "$1" in
        newer) release 5 orbit-mac-108 ;;
        duplicate) release 5 orbit-mac-107 ;;
        # An attempt before this one broke off, after two files or after everything was published.
        leftover) release 5 orbit-mac-107 draft; cp "$root/out/Orbit.dmg" "$root/out/Orbit-macOS.json" "$HUB/5/files/"
                  release 6 orbit-mac-1070 draft; release 7 orbit-mac-103 draft ;;
        again) release 5 orbit-mac-107; cp "$root/out/"* "$HUB/5/files/"; echo 5 > "$HUB/latest" ;;
    esac
    MODE="$1" bash Scripts/PublicUpdate/Channel.sh "$root/out" >"$root/said" 2>&1
}
# The five files are the latest release, and no draft of this name stays behind.
published(){
    [[ "$(cat "$HUB/$(cat "$HUB/latest")/tag")" == orbit-mac-107 && "$(grep -lx orbit-mac-107 "$HUB"/*/tag | wc -l | tr -d ' ')" == 1 ]] &&
        diff -r "$root/out" "$HUB/$(cat "$HUB/latest")/files"
}
untouched(){ [[ ! -e "$HUB/latest" || "$(cat "$HUB/latest")" == 2 ]] && ! grep -q -- '--method PATCH' "$LOG"; }
fail(){ cat "$root/said"; echo "FAIL $1" >&2; exit 1; }
ORBIT_RELEASE_DIGEST="$(bash Scripts/PublicUpdate/Channel.sh --digest "$root/out")"
export ORBIT_RELEASE_DIGEST
[[ "$ORBIT_RELEASE_DIGEST" =~ ^[0-9a-f]{64}$ ]]
if ORBIT_RELEASE_DIGEST="" attempt missingDigest; then exit 1; fi
if ORBIT_BUILD_NUMBER=108 attempt changedBuild; then exit 1; fi
for file in "$root/out"/*; do
    cp "$file" "$root/backup"
    echo changed > "$file"
    if attempt changedFile || [[ -s "$LOG" ]]; then exit 1; fi
    cp "$root/backup" "$file"
done
for test in stale offline replaced failed newer duplicate advanced cut; do
    if attempt "$test"; then fail "$test was published"; fi
    untouched || fail "$test reached the latest release"
    if grep -lx orbit-mac-107 "$HUB"/*/tag >/dev/null 2>&1 && [[ $test != duplicate ]]; then fail "$test left a draft"; fi
done
if GITHUB_REF=refs/heads/feature attempt other; then exit 1; fi
if GITHUB_REPOSITORY=example/Orbit attempt fork; then exit 1; fi
if ORBIT_BUILD_NUMBER=0 attempt zero; then exit 1; fi
mv "$root/out/Orbit.dmg" "$root/backup"
if attempt missing; then exit 1; fi
ln -s "$root/backup" "$root/out/Orbit.dmg"
if attempt link; then exit 1; fi
mv -f "$root/backup" "$root/out/Orbit.dmg"
attempt initial && published || fail initial
if grep -q -- '--notes-start-tag' "$LOG"; then exit 1; fi
# Main that went on, lost answers and broken uploads of this or an earlier attempt end well.
for test in normal moved hiccup broken short leftover; do
    attempt "$test" && published || fail "$test"
    [[ ! -e "$LOG.fault" ]] || fail "$test deleted a published release"
done
[[ -e "$HUB/6/draft" && -e "$HUB/7/draft" ]] || fail "a draft of another name is gone"
# A second attempt after the release went out looks at it and changes nothing.
attempt again && published || fail again
if grep -qE -- '--method|^release create' "$LOG"; then fail "the published release was touched"; fi
if attempt unserved; then fail "nobody gets the new files"; fi
attempt normal
grep -q '^release create orbit-mac-107 .*--generate-notes --notes-start-tag orbit-mac-106 ' "$LOG"
grep -q "^release create orbit-mac-107 .*--draft .*--target $GITHUB_SHA" "$LOG"
grep -q '^api --method PATCH repos/bedirhancceylan/Orbit/releases/51 -F draft=false -f make_latest=true' "$LOG"
grep -q '^### Yenilikler' <<< "$(sed 's/.*--notes //' "$LOG")"
test "$(grep -c '/commits/main' "$LOG")" = 2
test "$(grep -c '^curl ' "$LOG")" = 5
echo "PASS stable channel, incomplete or superseded builds never reach latest"
