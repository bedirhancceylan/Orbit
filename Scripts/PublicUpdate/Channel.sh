#!/bin/bash
# Only a complete release of a commit that is part of main may become latest.
set -euo pipefail
umask 077
digest_only=0
if [[ ${1:-} == --digest ]]; then digest_only=1; shift; fi
[[ $# == 1 && "$1" == /* && -d "$1" && ! -L "$1" ]] || exit 2
[[ "$GITHUB_REPOSITORY" == bedirhancceylan/Orbit && "$GITHUB_REF" == refs/heads/main &&
   "$GITHUB_SHA" =~ ^[0-9a-f]{40}$ && "$ORBIT_BUILD_NUMBER" =~ ^[1-9][0-9]{0,8}$ ]] || exit 2
assets=()
for asset in Orbit.dmg Orbit-macOS.json Orbit-macOS.zip Orbit-Windows.json Orbit-Windows.zip; do
    [[ -f "$1/$asset" && -s "$1/$asset" && ! -L "$1/$asset" ]] || exit 3
    assets+=("$1/$asset")
done
tag="orbit-mac-$ORBIT_BUILD_NUMBER"
# The signing job sends this digest through a separate job output. Bind the
# two feeds, their archives and the initial installer to this exact run.
digest="$(python3 -IB - "$GITHUB_SHA" "$tag" "${assets[@]}" <<'PYTHON'
from hashlib import sha256
from pathlib import Path
import sys

result = sha256((sys.argv[1] + "/" + sys.argv[2]).encode("ascii"))
for path in map(Path, sys.argv[3:]):
    file_hash = sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            file_hash.update(chunk)
    result.update(path.name.encode("ascii") + file_hash.digest())
print(result.hexdigest())
PYTHON
)"
if [[ $digest_only == 1 ]]; then printf '%s\n' "$digest"; exit 0; fi
[[ "$digest" == "${ORBIT_RELEASE_DIGEST:-}" ]] || { echo "Release asset mismatch." >&2; exit 3; }

# One lost answer of GitHub must not throw away a finished release.
ask() {
    local answer try
    for try in 1 2 3; do
        if answer="$(gh api "$@" </dev/null)"; then printf '%s\n' "$answer"; return 0; fi
        (( try == 3 )) || sleep $((try * 5))
    done
    return 1
}
site="repos/$GITHUB_REPOSITORY"
since=0
current() {
    local head tags prior status
    # The number decides the order. An older build never follows a newer one,
    # whichever run ends first and whichever is started again.
    tags="$(ask --paginate "$site/releases?per_page=100" \
        --jq '.[] | select(.draft == false and .prerelease == false) | .tag_name')" || return 1
    while IFS= read -r prior; do
        if [[ "$prior" =~ ^orbit-mac-([1-9][0-9]{0,9})$ ]]; then
            (( ORBIT_BUILD_NUMBER > BASH_REMATCH[1] )) || return 1
            if (( BASH_REMATCH[1] > since )); then since="${BASH_REMATCH[1]}"; fi
        fi
    done <<< "$tags"
    head="$(ask "$site/commits/main" --jq .sha)" || return 1
    [[ "$head" =~ ^[0-9a-f]{40}$ ]] || return 1
    [[ "$head" != "$GITHUB_SHA" ]] || return 0
    # Main moves on while a release is built, often by a commit that starts no
    # release of its own. This commit may go out as long as main contains it.
    status="$(ask "$site/compare/$GITHUB_SHA...$head?per_page=1" --jq .status)" || return 1
    [[ "$status" == ahead ]]
}
# Releases with exactly this name, unpublished or published, by their numbers.
named() {
    ask --paginate "$site/releases?per_page=100" --jq ".[] | select(.draft == $1 and .tag_name == \"$tag\") | .id"
}
# An upload that broke off leaves a draft with some of the files. A second draft
# of the same name would stand beside it, and GitHub could publish either.
discard() {
    local left id try
    for try in 1 2 3; do
        left="$(named true)" || return 1
        [[ -n "$left" ]] || return 0
        while IFS= read -r id; do
            [[ ! "$id" =~ ^[0-9]+$ ]] || gh api --method DELETE "$site/releases/$id" </dev/null || true
        done <<< "$left"
        sleep $((try * 5))
    done
    [[ -z "$(named true)" ]]
}
# The five files, each of them whole and nothing else.
complete() {
    local want have asset
    [[ "$1" =~ ^[0-9]+$ ]] || return 1
    want="$(for asset in "${assets[@]}"; do echo "${asset##*/} uploaded $(($(wc -c < "$asset")))"; done | LC_ALL=C sort)"
    have="$(ask "$site/releases/$1/assets?per_page=100" --jq '.[] | "\(.name) \(.state) \(.size)"' | LC_ALL=C sort)" || return 1
    [[ "$have" == "$want" ]]
}
# What the links of the README and the installed applications get from now on.
served() {
    local asset copy try
    copy="$(mktemp -d)"
    for asset in "${assets[@]}"; do
        for try in 1 2 3 4 5 6; do
            if curl -fsSL --max-time 180 -o "$copy/file" \
                "https://github.com/$GITHUB_REPOSITORY/releases/latest/download/${asset##*/}" && cmp -s "$copy/file" "$asset"; then continue 2; fi
            sleep $((try * 5))
        done
        rm -rf -- "$copy"
        echo "The latest release does not deliver ${asset##*/} of $tag." >&2
        return 1
    done
    rm -rf -- "$copy"
}

# An attempt can end after it has published. Another one only looks at the result.
if out="$(named false)" && [[ -n "$out" ]]; then
    complete "$out" || { echo "$tag is already published with other files." >&2; exit 4; }
    [[ "$(ask "$site/releases/latest" --jq .tag_name)" != "$tag" ]] || served || exit 5
    echo "$tag is already published."
    exit 0
fi
current || { echo "Superseded or unable to verify main." >&2; exit 4; }
# gh creates a draft and uploads all files. An interrupted upload must never
# change the feed consumed by installed applications.
notes=(--generate-notes)
# Other releases of this repository, like the count of installations, never
# become the beginning of the list of changes.
if (( since > 0 )); then notes+=(--notes-start-tag "orbit-mac-$since"); fi
# The empty line keeps the link of GitHub out of the last line of the list.
news="$(bash "$(dirname "$0")/News.sh")" && notes+=(--notes "$news"$'\n') || echo "Published without the list of changes." >&2
draft=
for try in 1 2 3; do
    discard || break
    if gh release create "$tag" "${assets[@]}" --draft --repo "$GITHUB_REPOSITORY" \
        --target "$GITHUB_SHA" --title "Orbit · $ORBIT_BUILD_NUMBER" "${notes[@]}"; then
        # A new draft can take a moment to appear in the list.
        for look in 1 2 3; do
            draft="$(named true)" || draft=
            if complete "$draft"; then break 2; fi
            sleep $((look * 5))
        done
    fi
    draft=
done
[[ -n "$draft" ]] || { discard || true; echo "The files did not arrive whole. Nothing was published." >&2; exit 4; }
current || { discard || true; echo "Superseded. Nothing was published." >&2; exit 4; }
ask --method PATCH "$site/releases/$draft" -F draft=false -f make_latest=true --jq .html_url
served || exit 5
