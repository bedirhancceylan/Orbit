#!/bin/bash
# Publish only Orbit's three files. Roll back a partial rename or a failed check.
set -euo pipefail
umask 022
cd "$(dirname "$0")/../.."
[[ $# == 3 && ( "$3" == "$PWD/dist" || "$3" == "$PWD/.build/Staged" ) ]]
dest="$3"
[[ ! -L "$dest" && -d "$dest" && ! -L "$1" && ! -L "$2" ]]
if ps -ax -o comm= | grep -Fqx "$dest/Orbit.app/Contents/MacOS/Orbit"; then
    echo "Önce çıktı klasöründeki Orbit’i kapat." >&2; exit 1
fi
names=(Orbit.app Orbit.dmg SHA256SUMS)
for name in "${names[@]}";do [[ ! -L "$dest/$name" ]]; done
if [[ -e "$dest/Orbit.app" ]]; then
    [[ "$(plutil -extract CFBundleIdentifier raw "$dest/Orbit.app/Contents/Info.plist")" == local.kiyi.desktop ]]
    codesign --verify --deep --strict "$dest/Orbit.app"
fi
area="$(mktemp -d "$dest/.publish.XXXXXXXX")"
committed=0
restore(){
    if [[ $committed == 0 && -e "$area/publishing" ]]; then
        for name in "${names[@]}";do
            if [[ ! -e "$area/new/$name" && -e "$dest/$name" ]];then mv "$dest/$name" "$area/new/" || return 1;fi
            if [[ -e "$area/old/$name" ]];then mv "$area/old/$name" "$dest/" || return 1;fi
        done
    fi
    rm -rf -- "$area"
}
trap restore EXIT
mkdir "$area/new" "$area/old"
ditto --norsrc --noextattr "$1" "$area/new/Orbit.app"
cp -p "$2" "$area/new/Orbit.dmg"
codesign --verify --deep --strict "$area/new/Orbit.app"
hdiutil verify -quiet "$area/new/Orbit.dmg"
(cd "$area/new"; shasum -a 256 Orbit.dmg Orbit.app/Contents/MacOS/Orbit > SHA256SUMS)
touch "$area/publishing"
for name in "${names[@]}";do
    if [[ -e "$dest/$name" ]];then mv "$dest/$name" "$area/old/";fi
    mv "$area/new/$name" "$dest/"
done
(cd "$dest"; shasum -a 256 -c SHA256SUMS)
codesign --verify --deep --strict --verbose=2 "$dest/Orbit.app"
committed=1
echo "OK  $dest/Orbit.app   $dest/Orbit.dmg"
if [[ "$dest" == "$PWD/dist" && -f "$HOME/Library/Application Support/Orbit Developer Update/worktree.json" ]]; then
    /usr/bin/python3 -IB Scripts/DeveloperUpdate/local.py publish
fi
