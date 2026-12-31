#!/bin/bash
# Build the Java 17 edition from existing local tools. No package manager required.
set -euo pipefail
umask 077
[[ $# == 0 ]] || { echo 'Kullanım: bash Windows/portable.sh' >&2; exit 2; }
unset CLASSPATH JDK_JAVA_OPTIONS JAVA_TOOL_OPTIONS _JAVA_OPTIONS JDK_JAVAC_OPTIONS
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
start=$SECONDS
bin=''
find_compiler(){
    local candidate="$1" version
    [[ -x "$candidate/javac" && -x "$candidate/java" && -x "$candidate/jar" ]] || return 1
    version="$("$candidate/javac" -version 2>&1)" || return 1
    [[ $version =~ javac[[:space:]]+([0-9]+) && ${BASH_REMATCH[1]} -ge 17 ]] || return 1
    bin="$(cd "$candidate" && pwd -P)"
    printf '%s\n' "$version"
}
if [[ -n ${JAVA_HOME:-} ]] && find_compiler "$JAVA_HOME/bin"; then :
elif find_compiler '/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin'; then :
elif [[ -x /usr/libexec/java_home ]] && home="$(/usr/libexec/java_home -v '17+' 2>/dev/null)" && find_compiler "$home/bin"; then :
elif compiler="$(command -v javac)" && [[ "$OSTYPE" != darwin* || "$compiler" != /usr/bin/javac ]] && find_compiler "$(dirname "$compiler")"; then :
else
    echo 'JDK 17+ bulunamadı. JAVA_HOME ile kurulu JDK klasörünü belirt.' >&2
    exit 1
fi

for dir in .build .build/Review dist; do
    [[ ! -L "$dir" ]] || { echo "Sembolik bağlantı olan çıktı klasörü korunuyor: $dir" >&2; exit 1; }
    mkdir -p "$dir"
done
out="$root/dist/Orbit-Windows-Portable.zip"
preview="$root/.build/Review/Windows.png"
for file in "$out" "$preview"; do
    [[ ! -L "$file" && ( ! -e "$file" || -f "$file" ) ]] || { echo "Hedef korunuyor: $file" >&2; exit 1; }
done
work="$(mktemp -d "$root/.build/portable.XXXXXXXX")"
cleanup(){
    if [[ "$work" == "$root"/.build/portable.???????? && -d "$work" && ! -L "$work" ]]; then
        rm -r -- "$work"
    fi
}
trap cleanup EXIT
classes="$work/main"
test_classes="$work/tests"
stage="$work/Orbit"
unpacked="$work/extracted image"
mkdir "$classes" "$test_classes" "$stage" "$unpacked" "$work/user" "$work/tmp"
export HOME="$work/user" TMPDIR="$work/tmp" USERPROFILE="$work/user" APPDATA="$work/user" LOCALAPPDATA="$work/user"
flags=(-encoding UTF-8 --release 17 -proc:none)
java=("$bin/java" -Djava.awt.headless=true -Dfile.encoding=UTF-8 "-Duser.home=$HOME" "-Djava.io.tmpdir=$TMPDIR")
sources=(Windows/src/orbit/*.java)
tests=(Windows/tests/orbit/*.java)
"$bin/javac" "${flags[@]}" -d "$classes" "${sources[@]}"
"$bin/javac" "${flags[@]}" -cp "$classes" -d "$test_classes" "${tests[@]}"
version="$(sed -n 's/.*<key>CFBundleShortVersionString<\/key><string>\([^<]*\)<\/string>.*/\1/p' Resources/Info.plist)"
[[ -z "${ORBIT_BUILD_NUMBER:-}" ]] || version="${version%.*}.$ORBIT_BUILD_NUMBER"
"${java[@]}" -cp "$classes:$test_classes" orbit.UpdateStamp "$classes" "$version"
compile=$SECONDS
count=0
for file in "${tests[@]}"; do
    [[ "$file" == *Test.java ]] || continue
    grep -Eq 'public[[:space:]]+static[[:space:]]+void[[:space:]]+main[[:space:]]*\(' "$file" || continue
    name="${file##*/}"
    printf '• %s\n' "${name%.java}"
    "${java[@]}" -ea -cp "$classes:$test_classes" "orbit.${name%.java}"
    count=$((count+1))
done
[[ $count -gt 0 ]] || { echo 'Test programı bulunamadı.' >&2; exit 1; }
if [[ "${ORBIT_GUI_TEST:-0}" == 1 ]]; then
    "$bin/java" -ea -Dfile.encoding=UTF-8 "-Duser.home=$HOME" "-Djava.io.tmpdir=$TMPDIR" -cp "$classes:$test_classes" orbit.DesktopSmoke
fi
tested=$SECONDS
"$bin/jar" --create --file "$stage/Orbit.jar" --main-class orbit.Orbit -C "$classes" .
cp Windows/Orbit.cmd Windows/README.md "$stage/"
# jar can emit an ordinary ZIP without the JAR manifest. Package only these three files.
archive="$work/portable.zip"
(cd "$stage"; "$bin/jar" --create --file "$archive" --no-manifest Orbit.jar Orbit.cmd README.md)
(cd "$unpacked"; "$bin/jar" --extract --file "$archive")
for name in Orbit.jar Orbit.cmd README.md; do cmp "$stage/$name" "$unpacked/$name"; done
"${java[@]}" -jar "$unpacked/Orbit.jar" --self-test "$work/launch.ok"
[[ "$(cat "$work/launch.ok")" == OK ]]
"${java[@]}" -jar "$unpacked/Orbit.jar" --preview "$work/catalog.png"
[[ -s "$work/catalog.png" ]]
# Keep the previous artifacts intact until the freshly extracted JAR passes.
cp "$work/catalog.png" "$work/Windows.png"
chmod 644 "$archive" "$work/Windows.png"
mv "$work/Windows.png" "$preview"
mv "$archive" "$out"
printf 'OK · %d test programı, paket içi --self-test ve --preview\n' "$count"
printf 'Derleme %d sn · Test %d sn · Paket ve önizleme %d sn · Toplam %d sn\n' \
    "$((compile-start))" "$((tested-compile))" "$((SECONDS-tested))" "$((SECONDS-start))"
printf '%s\n' "$out" "$preview"
