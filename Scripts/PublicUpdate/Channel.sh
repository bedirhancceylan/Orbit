#!/bin/bash
# Only a complete release from this repository's current main may become latest.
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

since=0
current() {
    local head tags prior
    # A rerun can have the same main SHA as a newer successful dispatch.
    tags="$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" \
        --jq '.[] | select(.draft == false and .prerelease == false) | .tag_name')" || return 1
    while IFS= read -r prior; do
        if [[ "$prior" =~ ^orbit-mac-([1-9][0-9]{0,9})$ ]]; then
            (( ORBIT_BUILD_NUMBER > BASH_REMATCH[1] )) || return 1
            if (( BASH_REMATCH[1] > since )); then since="${BASH_REMATCH[1]}"; fi
        fi
    done <<< "$tags"
    head="$(gh api "repos/$GITHUB_REPOSITORY/commits/main" --jq .sha)" || return 1
    [[ "$head" == "$GITHUB_SHA" ]]
}
current || { echo "Superseded or unable to verify main." >&2; exit 4; }
# gh creates a draft, uploads all files, then publishes. An interrupted
# upload must never change the feed consumed by installed applications.
notes=(--generate-notes)
# Other releases of this repository, like the count of installations, never
# become the beginning of the list of changes.
if (( since > 0 )); then notes+=(--notes-start-tag "orbit-mac-$since"); fi
# The empty line keeps the link of GitHub out of the last line of the list.
news="$(bash "$(dirname "$0")/News.sh")" && notes+=(--notes "$news"$'\n') || echo "Published without the list of changes." >&2
gh release create "$tag" "${assets[@]}" --draft --repo "$GITHUB_REPOSITORY" \
    --target "$GITHUB_SHA" --title "Orbit · $ORBIT_BUILD_NUMBER" "${notes[@]}"
current || { echo "Superseded. Draft left unpublished." >&2; exit 4; }
gh release edit "$tag" --repo "$GITHUB_REPOSITORY" --draft=false --latest
